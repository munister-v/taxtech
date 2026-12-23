import QuickLook
import Charts
import SwiftUI

struct TransactionDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tx: API.Transaction
    @State private var note = ""
    @State private var saved = ""
    @State private var screen = Screen()
    @State private var preview: URL?
    @State private var document: API.DocumentRecord?
    @State private var checking = true
    @State private var again: Double?
    @State private var splitting = false
    @State private var talk: Person?
    @State private var kind: Spend?
    @State private var regular: API.Recurring?
    @State private var planning = false

    private var slip: Slip { Slip(tx: tx, doc: document, checking: checking) }

    var body: some View {
        SlipScreen(slip: slip, close: { dismiss() }, copy: { model.copy($0) }) {
            HStack(alignment: .top, spacing: 8) {
                SlipShare(slip: slip)
                Button { Task { await openPDF() } } label: { NightAction(title: "PDF", symbol: "doc.richtext", busy: screen.busy) }
                    .disabled(screen.busy)
                if let url = document?.openUrl {
                    Link(destination: url) { NightAction(title: Tx("Перевірити", "Verify", "Проверить"), symbol: "checkmark.shield") }
                }
                if !tx.isIncome, tx.txType == "payment", tx.amount >= 2 {
                    Button { splitting = true } label: { NightAction(title: Tx("Поділити", "Split", "Разделить"), symbol: "person.2") }
                }
                if tx.txType == "transfer", let a = tx.relatedAccount, a.hasPrefix("KP-") {
                    Button { Task { talk = await Person.load(model.api).first { $0.account == a } ?? Person(account: a, name: a, known: false) } } label: {
                        NightAction(title: Tx("Історія", "History", "История"), symbol: "bubble.left.and.bubble.right")
                    }
                }
                if !tx.isIncome, tx.txType == "transfer", tx.relatedAccount != nil {
                    Button { Task { again = (try? await model.api.account().balance) ?? 0 } } label: {
                        NightAction(title: L("Повторити").s, symbol: "arrow.triangle.2.circlepath")
                    }
                }
            }
            .buttonStyle(PressScale())
            if let e = screen.error { Text(e).font(Theme.ui(style: .footnote)).foregroundStyle(.white.opacity(0.75)) }
            HStack(alignment: .bottom, spacing: 10) {
                TextField("", text: $note, prompt: Text(L("Додайте нотатку").s).foregroundStyle(.white.opacity(0.55)), axis: .vertical)
                    .lineLimit(1...4).foregroundStyle(.white).tint(Theme.accent)
                if note != saved {
                    Button(L("Зберегти").s) { Task { await saveNote() } }
                        .font(Theme.ui(style: .subheadline, .bold)).foregroundStyle(Theme.accent).disabled(screen.busy)
                }
            }
            .padding(16)
            .background(.white.opacity(0.09), in: .rect(cornerRadius: 12, style: .continuous))
            if repeats {
                Button { planning = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: regular == nil ? "calendar.badge.plus" : "calendar").font(Theme.ui(16, .semibold)).foregroundStyle(Theme.accent).frame(width: 24)
                        Text(Tx("Щомісяця", "Every month", "Каждый месяц")).font(Theme.ui(style: .body, .semibold)).foregroundStyle(.white)
                        Spacer()
                        Text(BankText.dayTitle(regular?.nextRunDate.flatMap(BankText.day) ?? NewRecurringView.next(after: ServerDate.time(tx.createdAt))))
                            .font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(.white.opacity(0.6))
                        if regular != nil { Image(systemName: "checkmark").font(Theme.ui(13, .bold)).foregroundStyle(Theme.accent) }
                    }
                    .padding(.horizontal, 16).frame(minHeight: 52)
                    .background(.white.opacity(0.09), in: .rect(cornerRadius: 12, style: .continuous)).contentShape(.rect)
                }
                .buttonStyle(PressScale()).disabled(regular != nil)
            }
            if let k = kind {
                Menu {
                    ForEach(Spend.allCases) { s in
                        Button { Spend.move(TransactionRow(tx: tx).title, to: s); kind = s } label: { Label(s.title, systemImage: s == k ? "checkmark" : s.symbol) }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: k.symbol).font(Theme.ui(16, .semibold)).foregroundStyle(Theme.accent).frame(width: 24)
                        Text(k.title).font(Theme.ui(style: .body, .semibold)).foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").font(Theme.ui(12, .bold)).foregroundStyle(.white.opacity(0.55))
                    }
                    .padding(.horizontal, 16).frame(minHeight: 52)
                    .background(.white.opacity(0.09), in: .rect(cornerRadius: 12, style: .continuous)).contentShape(.rect)
                }
                .accessibilityLabel(Tx("Категорія", "Category", "Категория")).accessibilityValue(k.title)
            }
            if let h = tx.hash { hash(h) }
        }
        .task { await Spend.warm(); kind = Spend.of(tx) }
        .onAppear { note = tx.note ?? ""; saved = note }
        .task {
            document = try? await model.api.receiptDocument(tx.id)
            checking = false
        }
        .task { await findRegular() }
        .sheet(isPresented: $planning) { NewRecurringView(from: tx) { await findRegular() } }
        .quickLookPreview($preview)
        .sheet(item: $talk) { p in NavigationStack { PersonView(person: p, closable: true) {} } }
        .sheet(isPresented: $splitting) { SplitBillView(tx: tx) }
        #if DEBUG
        .task { if ProcessInfo.processInfo.environment["KOPIYKA_SPLIT"] != nil { try? await Task.sleep(for: .seconds(1)); splitting = true } }
        #endif
        .sheet(isPresented: Binding(get: { again != nil }, set: { if !$0 { again = nil } })) {
            TransferView(balance: again ?? 0, startRecipient: tx.relatedAccount ?? "", startAmount: tx.amount) {}
        }
    }

    private var repeats: Bool { !tx.isIncome && tx.txType == "transfer" && tx.relatedAccount?.hasPrefix("KP-") == true }

    /// Такий самий платіж уже повторюється: рядок показує дату замість пропозиції.
    private func findRegular() async {
        guard repeats, let all = try? await model.api.recurring() else { return }
        withAnimation(.smooth) { regular = all.first { $0.isActive == 1 && $0.frequency == "monthly" && $0.recipientAccount == tx.relatedAccount && abs($0.amount - tx.amount) < 0.005 } }
    }

    private func hash(_ h: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { model.copy(h) } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack { Text(L("Хеш запису").s); Spacer(); Image(systemName: "doc.on.doc") }
                        .font(Theme.ui(style: .footnote, .medium)).foregroundStyle(.white.opacity(0.6))
                    Text(h.prefix(32) + "\n" + h.suffix(32)).font(Theme.mono(13)).lineLimit(2).minimumScaleFactor(0.6)
                        .foregroundStyle(.white.opacity(0.85))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Tx("Торкніться, щоб скопіювати", "Tap to copy", "Нажмите, чтобы скопировать"))
            Surface { LearnLink(.chain).padding(.horizontal, 16).padding(.vertical, 6) }.expertOnly()
        }
        .padding(.horizontal, 4)
    }

    private func openPDF() async {
        await screen.run { preview = try await model.api.document("transactions/\(tx.id)/receipt", name: L("Квитанція \(tx.id).pdf").s) }
    }

    private func saveNote() async {
        if await screen.run({ try await model.api.setNote(tx.id, note) }) { withAnimation(.smooth) { saved = note } }
    }
}

// MARK: Аналітика

struct AnalyticsView: View {
    @Environment(AppModel.self) private var model
    @State private var summary: API.Analytics?
    @State private var history: [API.Transaction] = []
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
        async let h = model.api.history()
        history = (try? await h) ?? history
        summary = try? await s
        balance = (try? await b) ?? []
        insights = (try? await i) ?? []
        velocity = try? await v
        recipients = (try? await r) ?? []
    }

    private func hero(_ s: API.Analytics) -> some View {
        let out = history.isEmpty ? s.currentMonth.totalOut : Spend.total(history, month: .now)
        let prev = history.isEmpty ? 0 : Spend.before(history, month: .now)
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
