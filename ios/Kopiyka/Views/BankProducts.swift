import SwiftUI

// MARK: Картки

struct IssueCardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: () async -> Void
    @State private var design = CardDesign.dark
    @State private var screen = Screen()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    VirtualCardView(number: "•••• •••• •••• ••••", expiry: nil, holder: nil, design: design)
                        .padding(.horizontal, 24)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 14)], spacing: 18) {
                        ForEach(CardDesign.allCases) { d in
                            Button { design = d } label: {
                                VStack(spacing: 8) {
                                    VirtualCardView(number: "", expiry: nil, holder: nil, design: d, compact: true)
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .strokeBorder(Theme.ink, lineWidth: design == d ? 2 : 0)
                                                .padding(-5)
                                        }
                                    Text(d.title).font(Theme.ui(style: .footnote, design == d ? .semibold : .regular))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                    if let e = screen.error { Text(e).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary) }
                    Button(L("Випустити віртуальну картку").s) {
                        Task {
                            if await screen.run({ try await model.api.issueCard(design: design.rawValue) }) {
                                await done()
                                dismiss()
                            }
                        }
                    }
                    .buttonStyle(InkButton())
                    .disabled(screen.busy)
                    .padding(.horizontal, 24)
                }
                .padding(.vertical, 20)
            }
            .screenBackground()
            .navigationTitle(L("Нова картка").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
        }
    }
}

// MARK: Депозити

struct DepositsView: View {
    @Environment(AppModel.self) private var model
    @State private var items: [API.Deposit] = []
    @State private var opening = false
    @State private var closing: API.Deposit?
    @State private var screen = Screen()
    @State private var loaded = false

    private var active: [API.Deposit] { items.filter(\.isActive) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if loaded && items.isEmpty {
                    BrandEmpty(title: L("Депозитів ще немає").s, action: L("Відкрити депозит").s) { opening = true }
                } else if !items.isEmpty {
                    HeroPanel(olive: true) {
                        HeroCaption(L("На депозитах").s)
                        BigAmount(value: active.reduce(0) { $0 + $1.amount }, size: 40).padding(.top, 6)
                        HStack(alignment: .top, spacing: 16) {
                            Stat(value: "+" + Format.money(active.reduce(0) { $0 + $1.interestEarned }), label: L("дохід за строк").s, inverted: true)
                            Stat(value: "\(active.count)", label: L("активних").s, inverted: true)
                        }
                        .padding(.top, 14)
                    }
                    ForEach(items) { d in card(d) }
                    Button(L("Відкрити депозит").s) { opening = true }.buttonStyle(InkButton())
                }
                if let e = screen.error { Text(e).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary) }
            }
            .padding(Theme.gutter)
        }
        .screenBackground()
        .navigationTitle(L("Депозити").s)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await load()
            #if DEBUG
            if ProcessInfo.processInfo.environment["KOPIYKA_NEW"] != nil { opening = true }
            #endif
        }
        .refreshable { await load() }
        .sheet(isPresented: $opening) { OpenDepositView { await load() } }
        .confirmationDialog(L("Закрити депозит?").s, isPresented: .init(get: { closing != nil }, set: { if !$0 { closing = nil } }),
                            titleVisibility: .visible, presenting: closing) { d in
            Button(d.matured == true ? L("Закрити й забрати відсотки").s : L("Закрити достроково, можливий штраф").s,
                   role: .destructive) {
                Task {
                    await screen.run { try await model.api.closeDeposit(d.id, early: d.matured != true) }
                    await load()
                }
            }
        }
    }

    private func card(_ d: API.Deposit) -> some View {
        Surface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(d.description?.isEmpty == false ? d.description! : L("Депозит на \(d.termMonths) міс.").s).font(Theme.ui(style: .headline))
                        Text(L("\(d.interestRate.formatted())% річних").s).font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Format.money(d.amount)).font(Theme.mono(style: .title3, .bold)).monospacedDigit()
                }
                if d.isActive {
                    Meter(value: d.progress ?? 0)
                    HStack {
                        Text("+\(Format.money(d.interestEarned))").font(Theme.ui(style: .subheadline, .semibold)).monospacedDigit()
                        Spacer()
                        Text(L("до \(BankText.date(d.maturityDate))").s).font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary)
                    }
                    Button(d.matured == true ? L("Забрати з відсотками").s : L("Закрити достроково").s) { closing = d }
                        .font(Theme.ui(style: .subheadline, .semibold))
                        .foregroundStyle(Theme.ink)
                } else {
                    Text(L("Закрито").s).font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
        .opacity(d.isActive ? 1 : 0.6)
    }

    private func load() async {
        items = (try? await model.api.deposits()) ?? []
        loaded = true
    }
}

// MARK: Кредити

struct CreditsView: View {
    @Environment(AppModel.self) private var model
    @State private var items: [API.Credit] = []
    @State private var applying = false
    @State private var repaying: API.Credit?
    @State private var screen = Screen()
    @State private var loaded = false

    private var active: [API.Credit] { items.filter(\.isActive) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if loaded && items.isEmpty {
                    BrandEmpty(title: L("Кредитів немає").s, action: L("Оформити кредит").s) { applying = true }
                } else if !items.isEmpty {
                    HeroPanel(olive: true) {
                        HeroCaption(L("Залишок боргу").s)
                        BigAmount(value: active.reduce(0) { $0 + $1.balanceRemaining }, size: 40).padding(.top, 6)
                        HStack(alignment: .top, spacing: 16) {
                            Stat(value: Format.money(active.reduce(0) { $0 + $1.monthlyPayment }), label: L("платіж на місяць").s, inverted: true)
                            Stat(value: active.compactMap(\.nextPaymentDate).min().map { BankText.date($0) } ?? "-",
                                 label: L("наступний платіж").s, inverted: true)
                        }
                        .padding(.top, 14)
                    }
                    ForEach(items) { c in card(c) }
                    Button(L("Оформити кредит").s) { applying = true }.buttonStyle(LineButton())
                }
                if let e = screen.error { Text(e).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary) }
            }
            .padding(Theme.gutter)
        }
        .screenBackground()
        .navigationTitle(L("Кредити").s)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await load()
            #if DEBUG
            if ProcessInfo.processInfo.environment["KOPIYKA_NEW"] != nil { applying = true }
            #endif
        }
        .refreshable { await load() }
        .sheet(isPresented: $applying) { TakeCreditView { await load() } }
        .sheet(item: $repaying) { c in
            AmountSheet(title: L("Платіж за кредитом").s, action: L("Сплатити").s,
                        hint: L("Залишилось \(Format.money(c.balanceRemaining)).").s,
                        amount: min(c.monthlyPayment, c.balanceRemaining)) { a in
                try await model.api.repayCredit(c.id, amount: a)
                Task { await load() }
                return Slip(title: L("Платіж за кредитом").s, sub: c.description ?? "", symbol: "building.columns.fill", sign: "−", amount: a, status: L("Оплачено").s,
                            lines: [Slip.when(.now), .init(title: L("Залишок боргу").s, value: Format.short(max(0, c.balanceRemaining - a)))])
            }
        }
    }

    private func card(_ c: API.Credit) -> some View {
        Surface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.description?.isEmpty == false ? c.description! : L("Кредит на \(c.termMonths) міс.").s).font(Theme.ui(style: .headline))
                        Text(L("\(Format.money(c.principal)) під \(c.interestRate.formatted())%").s).font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Format.money(c.balanceRemaining)).font(Theme.mono(style: .title3, .bold)).monospacedDigit()
                }
                if c.isActive {
                    Meter(value: c.progress ?? 0)
                    HStack {
                        Text(L("сплачено \(Format.money(c.totalPaid))").s).font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary).monospacedDigit()
                        Spacer()
                        Text(BankText.date(c.nextPaymentDate)).font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 10) {
                        NavigationLink { LoanSchedule(plan: LoanPlan(c.principal, rate: c.interestRate, months: c.termMonths, from: start(c))) } label: { Text(Tx("Графік", "Schedule", "График")).lineLimit(1).minimumScaleFactor(0.8) }
                            .buttonStyle(LineButton()).frame(maxWidth: 124)
                        Button(L("Сплатити \(Format.short(min(c.monthlyPayment, c.balanceRemaining)))").s) { repaying = c }.lineLimit(1).minimumScaleFactor(0.8)
                            .buttonStyle(InkButton())
                    }
                } else {
                    Text(L("Погашено").s).font(Theme.ui(style: .subheadline, .semibold))
                }
            }
            .padding(16)
        }
        .opacity(c.isActive ? 1 : 0.6)
    }

    /// День видачі: перший платіж рівно за місяць після нього.
    private func start(_ c: API.Credit) -> Date {
        let cal = Calendar.current, next = c.nextPaymentDate.flatMap(BankText.day) ?? .now
        let paid = c.monthlyPayment > 0 ? Int((c.totalPaid / c.monthlyPayment).rounded()) : 0
        return cal.date(byAdding: .month, value: -(paid + 1), to: next) ?? next
    }

    private func load() async {
        items = (try? await model.api.credits()) ?? []
        loaded = true
    }
}
