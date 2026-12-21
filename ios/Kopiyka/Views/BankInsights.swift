import QuickLook
import Charts
import SwiftUI

struct TransactionDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tx: API.Transaction
    @State private var note = ""
    @State private var screen = Screen()
    @State private var receipt: URL?
    @State private var preview: URL?
    @State private var copied = false
    @State private var document: API.DocumentRecord?
    @State private var again: Double?

    /// Підсумок операції для «Поділитися»: без номерів рахунків і персональних даних.
    private var shareText: String {
        let when = tx.date.formatted(Date.FormatStyle(date: .long, time: .shortened).locale(Lang.current.locale))
        return "\(TransactionRow(tx: tx).title)\n\((tx.isIncome ? "+" : "−") + Format.money(tx.amount))\n\(when)\n№ " + String(format: "%08d", tx.id)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    HeroPanel {
                        VStack(spacing: 10) {
                            TxGlyph(tx: tx, size: 76)
                            Text(TransactionRow(tx: tx).title)
                                .font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            Text((tx.isIncome ? "+" : "−") + Format.money(tx.amount))
                                .font(Theme.mono(38)).monospacedDigit()
                                .minimumScaleFactor(0.5).lineLimit(1)
                                .foregroundStyle(tx.isIncome ? Theme.income : Theme.ink)
                            Label(L("Виконано").s, systemImage: "checkmark.seal.fill")
                                .font(Theme.ui(style: .caption1, .semibold)).foregroundStyle(Theme.income)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Theme.income.opacity(0.14), in: .rect(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.income.opacity(0.4), lineWidth: 0.6))
                        }
                        .frame(maxWidth: .infinity)
                        Rule().padding(.horizontal, -16).padding(.top, 14)
                        VStack(spacing: 0) {
                            LeaderRow(title: L("Вид").s, value: BankText.type(tx.txType))
                            LeaderRow(title: L("Коли").s, value: tx.date.formatted(Date.FormatStyle(date: .long, time: .shortened).locale(Lang.current.locale)))
                            if let r = tx.relatedAccount {
                                LeaderRow(title: tx.isIncome ? L("Від").s : L("Кому").s, value: r)
                                    .contentShape(.rect)
                                    .onTapGesture { model.copy(r) }
                                    .accessibilityHint(Tx("Торкніться, щоб скопіювати", "Tap to copy", "Нажмите, чтобы скопировать"))
                                    .accessibilityAddTraits(.isButton)
                            }
                            LeaderRow(title: L("Номер операції").s, value: "№ " + String(format: "%08d", tx.id))
                        }
                        .padding(.horizontal, -18)
                    }

                    Button {
                        if let receipt { preview = receipt; return }
                        Task {
                            await screen.run {
                                receipt = try await model.api.document("transactions/\(tx.id)/receipt", name: L("Квитанція \(tx.id).pdf").s)
                                preview = receipt
                            }
                        }
                    } label: {
                        Label(receipt == nil ? L("Переглянути квитанцію").s : L("Відкрити квитанцію").s, systemImage: "doc.richtext")
                    }
                    .buttonStyle(InkButton())
                    .disabled(screen.busy)

                    if !tx.isIncome, tx.txType == "transfer", tx.relatedAccount != nil {
                        Button {
                            Task { again = (try? await model.api.account().balance) ?? 0 }
                        } label: {
                            Label(Tx("Надіслати ще раз", "Send again", "Отправить ещё раз"), systemImage: "arrow.triangle.2.circlepath")
                        }
                        .buttonStyle(LineButton())
                    }

                    if let document {
                        Surface { VerifySeal(doc: document).padding(18) }
                    }

                    if let h = tx.hash {
                        Surface {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(L("Хеш запису").s).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                                Text(h.prefix(32) + "\n" + h.suffix(32))
                                    .font(Theme.mono(style: .footnote)).textSelection(.enabled)
                                Button(copied ? L("Скопійовано").s : L("Скопіювати хеш").s) {
                                    UIPasteboard.general.string = h
                                    copied = true
                                }
                                .font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.ink)
                                Group { Rule(); LearnLink(.chain) }.expertOnly()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                        }
                    }

                    Surface {
                        TextField(L("Додайте нотатку").s, text: $note, axis: .vertical)
                            .lineLimit(1...4)
                            .padding(16)
                    }

                    if let e = screen.error { Text(e).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary) }

                    if note != (tx.note ?? "") {
                        Button(L("Зберегти нотатку").s) {
                            Task { if await screen.run({ try await model.api.setNote(tx.id, note) }) { dismiss() } }
                        }
                        .buttonStyle(LineButton())
                        .disabled(screen.busy)
                    }
                }
                .padding(Theme.gutter)
            }
            .screenBackground()
            .navigationTitle(L("Операція").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { ShareLink(item: shareText) }
                ToolbarItem(placement: .confirmationAction) { Button(L("Готово").s) { dismiss() } }
            }
            .onAppear { note = tx.note ?? "" }
            .task { document = try? await model.api.receiptDocument(tx.id) }
        }
        .quickLookPreview($preview)
        .sheet(isPresented: Binding(get: { again != nil }, set: { if !$0 { again = nil } })) {
            TransferView(balance: again ?? 0, startRecipient: tx.relatedAccount ?? "", startAmount: tx.amount) {}
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: Аналітика

struct AnalyticsView: View {
    @Environment(AppModel.self) private var model
    @State private var summary: API.Analytics?
    @State private var balance: [API.BalancePoint] = []
    @State private var insights: [API.Insight] = []
    @State private var velocity: API.Velocity?
    @State private var recipients: [API.Recipient] = []
    @State private var days = 30

    private static var months: [String: String] { ["01": L("січ").s, "02": L("лют").s, "03": L("бер").s, "04": L("кві").s, "05": L("тра").s, "06": L("чер").s,
                                 "07": L("лип").s, "08": L("сер").s, "09": L("вер").s, "10": L("жов").s, "11": L("лис").s, "12": L("гру").s] }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if let s = summary {
                    hero(s)
                    if let velocity { pace(velocity) }
                    monthly(s)
                }
                balanceChart
                if let s = summary { byType(s) }
                if !recipients.isEmpty { recipientList }
                if !insights.isEmpty { insightList }
                NavigationLink { AchievementsView() } label: {
                    HStack {
                        Text(L("Досягнення").s)
                        Spacer()
                        Image(systemName: "chevron.right").font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .background(Theme.surface, in: .rect(cornerRadius: Theme.corner, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(Theme.gutter)
        }
        .screenBackground()
        .navigationTitle(L("Аналітика").s)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .onChange(of: days) { Task { balance = (try? await model.api.balanceHistory(days: days)) ?? [] } }
    }

    private func load() async {
        async let s = model.api.analytics()
        async let b = model.api.balanceHistory(days: days)
        async let i = model.api.insights()
        async let v = model.api.velocity()
        async let r = model.api.topRecipients()
        summary = try? await s
        balance = (try? await b) ?? []
        insights = (try? await i) ?? []
        velocity = try? await v
        recipients = (try? await r) ?? []
    }

    private func hero(_ s: API.Analytics) -> some View {
        let out = s.currentMonth.totalOut, prev = s.prevMonth.totalOut
        let delta = prev > 0 ? (out - prev) / prev * 100 : nil
        return VStack(spacing: 6) {
            Text(L("Витрати цього місяця").s).caption()
            Text(Format.money(out)).font(Theme.balance()).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            if let delta {
                Text(L("\(delta >= 0 ? "+" : "−")\(Int(abs(delta)))% до минулого місяця").s)
                    .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
            }
            Text(L("Надійшло \(Format.money(s.currentMonth.totalIn)), операцій: \(s.currentMonth.txCount)").s)
                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private func monthly(_ s: API.Analytics) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            BlockTitle(L("Місяці").s)
            Surface {
                Chart {
                    ForEach(s.monthly) { m in
                        BarMark(x: .value(L("Місяць").s, Self.months[String(m.month.suffix(2))] ?? m.month),
                                y: .value(L("Сума").s, m.totalIn))
                            .foregroundStyle(by: .value(L("Рух").s, L("Надійшло").s))
                            .position(by: .value(L("Рух").s, L("Надійшло").s))
                        BarMark(x: .value(L("Місяць").s, Self.months[String(m.month.suffix(2))] ?? m.month),
                                y: .value(L("Сума").s, m.totalOut))
                            .foregroundStyle(by: .value(L("Рух").s, L("Витрачено").s))
                            .position(by: .value(L("Рух").s, L("Витрачено").s))
                    }
                }
                .chartForegroundStyleScale([L("Надійшло").s: Theme.ink.opacity(0.3), L("Витрачено").s: Theme.ink])
                .chartLegend(position: .bottom, alignment: .leading)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                        AxisGridLine().foregroundStyle(Theme.line)
                        AxisValueLabel().font(Theme.ui(11, .medium))
                    }
                }
                .frame(height: 190)
                .padding(16)
            }
        }
    }

    private var balanceChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            BlockTitle(L("Баланс").s, trailing: L("\(days) днів").s)
            Surface {
                VStack(spacing: 12) {
                    Chart(balance) { p in
                        LineMark(x: .value(L("День").s, BankText.day(p.day) ?? .now, unit: .day), y: .value(L("Баланс").s, p.balance))
                            .foregroundStyle(Theme.ink)
                            .interpolationMethod(.monotone)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) {
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Lang.current.locale)).font(Theme.ui(11, .medium))
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                            AxisGridLine().foregroundStyle(Theme.line)
                            AxisValueLabel().font(Theme.ui(11, .medium))
                        }
                    }
                    .frame(height: 160)
                    Picker(L("Період").s, selection: $days) {
                        Text(L("14 днів").s).tag(14)
                        Text(L("30 днів").s).tag(30)
                        Text(L("90 днів").s).tag(90)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(16)
            }
        }
    }

    private func byType(_ s: API.Analytics) -> some View {
        let out = s.byType.filter { $0.direction == "out" }.sorted { $0.total > $1.total }
        let total = max(out.reduce(0) { $0 + $1.total }, 1)
        return VStack(alignment: .leading, spacing: 12) {
            BlockTitle(L("На що йдуть гроші").s)
            Surface {
                ForEach(Array(out.enumerated()), id: \.element.id) { i, t in
                    if i > 0 { Rule() }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(BankText.type(t.txType))
                            Spacer()
                            Text(L("\(t.cnt) оп.").s).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                            Text(Format.money(t.total)).font(Theme.ui(style: .body, .semibold)).monospacedDigit()
                        }
                        Meter(value: t.total / total)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                }
            }
        }
    }

    /// Темп витрат: скільки в середньому на день і на скільки днів вистачить рахунку.
    private func pace(_ v: API.Velocity) -> some View {
        HStack(spacing: 0) {
            tile(L("на день").s, Format.money(v.avgDailySpend))
            Rectangle().fill(Theme.line).frame(width: Theme.hairline).padding(.vertical, 14)
            tile(L("вистачить").s, v.daysUntilZero.map { L("\($0) дн.").s } ?? "-")
        }
        .background(Theme.surface, in: .rect(cornerRadius: Theme.corner, style: .continuous))
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(Theme.mono(style: .title3, .semibold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
    }

    private var recipientList: some View {
        VStack(alignment: .leading, spacing: 12) {
            BlockTitle(L("Кому найбільше").s)
            Surface {
                ForEach(Array(recipients.prefix(5).enumerated()), id: \.element.id) { i, r in
                    if i > 0 { Rule() }
                    AmountRow(title: BankText.recipient(r.relatedAccount), subtitle: Translator.fragment("\(r.txCount) операцій"), amount: Format.money(r.totalSent))
                }
            }
        }
    }

    private var insightList: some View {
        VStack(alignment: .leading, spacing: 12) {
            BlockTitle(L("Спостереження").s)
            Surface {
                ForEach(Array(insights.enumerated()), id: \.offset) { i, ins in
                    if i > 0 { Rule() }
                    Text(Translator.server(ins.text)).padding(16)
                }
            }
        }
    }
}

struct AchievementsView: View {
    @Environment(AppModel.self) private var model
    @State private var list: API.AchievementList?

    var body: some View {
        LabForm {
            if let list {
                Section { Line(L("Виконано").s, L("\(list.done) з \(list.total)").s) }
                Section {
                    ForEach(list.achievements) { a in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(Translator.server(a.title)).fontWeight(a.done ? .semibold : .regular)
                                Text(Translator.server(a.desc)).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if a.done { Image(systemName: "checkmark") }
                        }
                        .opacity(a.done ? 1 : 0.55)
                    }
                }
            }
        }
        .labForm()
        .navigationTitle(L("Досягнення").s)
        .navigationBarTitleDisplayMode(.inline)
        .task { list = try? await model.api.achievements() }
    }
}
