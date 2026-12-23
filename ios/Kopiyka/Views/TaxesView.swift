import Charts
import SwiftUI

/// Податки: огляд року за даними банку, зарплата, ФОП, податкова знижка, календар строків і ставки.
struct TaxesView: View {
    @Environment(AppModel.self) private var model
    @State private var tax = TaxStore()
    @State private var part = Part.overview
    @State private var income: [API.Transaction] = []
    @State private var deposits: [API.Deposit] = []
    @State private var editingRates = false

    enum Part: String { case overview, salary, fop, deduction, calendar }

    /// Податкова знижка, а не знижка в магазині: у словнику той самий український ключ уже зайнятий розпродажем.
    private static var deductionTab: String {
        switch Lang.current {
        case .uk: "Знижка"
        case .en: "Deduction"
        case .it: "Detrazione"
        case .de: "Abzug"
        case .ru: "Вычет"
        }
    }

    private var r: TaxRates { tax.rates }
    private var year: Int { Calendar.current.component(.year, from: .now) }
    private var yearIncome: [API.Transaction] {
        income.filter { $0.isIncome && Calendar.current.component(.year, from: $0.date) == year && $0.txType != "topup" }
    }
    private var incomeTotal: Double { yearIncome.reduce(0) { $0 + $1.amount } }
    private var interest: Double { deposits.reduce(0) { $0 + $1.interestEarned } }
    private var next: TaxDeadline? { TaxDeadline.upcoming(group: tax.group).first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    hero.padding(.top, 8)
                    SegmentBar(items: [(Part.overview, L("Огляд").s), (.salary, L("Зарплата").s), (.fop, L("ФОП").s),
                                       (.deduction, Self.deductionTab), (.calendar, L("Календар").s)], selection: $part)
                    switch part {
                    case .overview: OverviewPart(rates: r, income: yearIncome, interest: interest, deposits: deposits)
                    case .salary: SalaryPart(rates: r)
                    case .fop: FopPart(tax: tax)
                    case .deduction: DeductionPart(tax: tax)
                    case .calendar: CalendarPart(group: tax.group)
                    }
                    Text(L("Ставки \(String(r.year)) року, 1 TAX = 1 гривня. Розрахунок орієнтовний.").s)
                        .font(Theme.ui(style: .footnote))
                        .foregroundStyle(.secondary).expertOnly()
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollsToTopOnRetap(.taxes)
            .scrimOnScroll()
            .auroraBackground(warm: Theme.auraGold, cool: Theme.teal)
            .toolbar(.hidden, for: .navigationBar)
            .task {
                async let h = model.api.history(API.HistoryFilter())
                async let d = model.api.deposits()
                if let v = try? await h { income = v }
                if let v = try? await d { deposits = v }
            }
            .refreshable {
                if let v = try? await model.api.history(API.HistoryFilter()) { income = v }
                if let v = try? await model.api.deposits() { deposits = v }
            }
            .onChange(of: model.syncTick) { _, _ in
                Task { if let v = try? await model.api.history(API.HistoryFilter()) { income = v } }
            }
            .sheet(isPresented: $editingRates) { RatesView(tax: tax) }
        }
    }

    private var hero: some View {
        HeroPanel(olive: true) {
            HStack {
                HeroCaption(L("Доходи \(String(year))").s)
                Spacer()
                // ставки правлять тут-таки: окремий рядок угорі лишав порожню смугу
                Button { editingRates = true } label: {
                    Image(systemName: "slider.horizontal.3").font(Theme.ui(16, .medium))
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.1), in: .rect(cornerRadius: 10, style: .continuous))
                        .contentShape(.rect)
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(L("Ставки").s)
            }
            BigAmount(value: incomeTotal, size: 44)
            HStack(alignment: .top, spacing: 16) {
                Stat(value: Format.money(incomeTotal * (r.pdfo + r.military)), label: L("податки, якщо це зарплата").s, inverted: true)
                Stat(value: Format.money(TaxMath.depositTax(interest: interest, r)), label: L("податок з депозитів").s, inverted: true)
            }
            .padding(.top, 16)
            if let next {
                HStack(alignment: .center, spacing: 12) {
                    GuillocheBadge(symbol: "calendar.badge.clock", tint: Theme.accent, size: 40, onDark: true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("Найближчий строк").s).font(Theme.ui(style: .caption1, .medium)).foregroundStyle(.white.opacity(0.76))
                        Text(next.title).font(Theme.ui(style: .subheadline, .semibold)).lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(next.date.formatted(.dateTime.day().month(.abbreviated).locale(Lang.current.locale)))
                            .font(Theme.ui(style: .subheadline, .semibold))
                        Text(CalendarPart.left(next.date)).font(Theme.ui(style: .caption1, .semibold)).foregroundStyle(Theme.accent)
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 12, style: .continuous))
                .padding(.top, 18)
            }
        }
    }
}

// MARK: Огляд

private struct OverviewPart: View {
    let rates: TaxRates
    let income: [API.Transaction]
    let interest: Double
    let deposits: [API.Deposit]
    @State private var picked: Date?
    @State private var grown = false

    private var byMonth: [(month: Date, sum: Double)] {
        Dictionary(grouping: income) { Calendar.current.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.month < $1.month }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !byMonth.isEmpty {
                let hit = picked.flatMap { p in byMonth.first { Calendar.current.isDate($0.month, equalTo: p, toGranularity: .month) } }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        BlockTitle(L("Доходи по місяцях").s)
                        Spacer(minLength: 8)
                        if let hit { BigAmount(value: hit.sum, size: 20).transition(.opacity) }
                    }
                    .animation(.snappy(duration: 0.2), value: hit?.month)
                    Surface {
                        Chart(byMonth, id: \.month) { m in
                            BarMark(x: .value(L("Місяць").s, m.month, unit: .month), y: .value(L("Сума").s, grown ? m.sum : 0))
                                .opacity(hit == nil || hit?.month == m.month ? 1 : 0.35)
                                .foregroundStyle(m.month == (hit?.month ?? byMonth.last?.month)
                                    ? AnyShapeStyle(Theme.accent)
                                    : AnyShapeStyle(Theme.column))
                                .cornerRadius(5)
                        }
                        .chartXSelection(value: $picked)
                        .sensoryFeedback(.selection, trigger: hit?.month)
                        .onAppear { withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .spring(response: 0.7, dampingFraction: 0.74).delay(0.1)) { grown = true } }
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .month)) {
                                AxisValueLabel(format: .dateTime.month(.abbreviated).locale(Lang.current.locale)).font(Theme.ui(11, .medium))
                            }
                        }
                        .chartYAxis {
                            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                                AxisGridLine().foregroundStyle(Theme.line)
                                AxisValueLabel().font(Theme.ui(11, .medium))
                            }
                        }
                        .frame(height: 160)
                        .padding(16)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                BlockTitle(L("Ставки \(String(rates.year))").s)
                // перелік, а не сітка плиток зі значками: ставки читаються як таблиця
                Surface {
                    rateRow(percent(rates.pdfo), L("ПДФО з зарплати та інших доходів").s)
                    Rule()
                    rateRow(percent(rates.military), L("Військовий збір").s)
                    Rule()
                    rateRow(percent(rates.esv), L("ЄСВ роботодавця чи ФОП").s)
                    Rule()
                    rateRow(percent(rates.pdfo + rates.military), L("Проценти за депозитом").s)
                    Rule()
                    rateRow(Format.amount(rates.minWage), L("Мінімальна зарплата").s)
                    Rule()
                    rateRow(Format.amount(rates.subsistence), L("Прожитковий мінімум").s)
                }
            }
            if !deposits.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    BlockTitle(L("Депозити").s)
                    Surface {
                        ForEach(Array(deposits.enumerated()), id: \.element.id) { i, d in
                            if i > 0 { Rule() }
                            AmountRow(title: L("\(Format.money(d.amount)) під \(String(format: "%.0f", d.interestRate))%").s,
                                      subtitle: L("проценти \(Format.money(d.interestEarned)), податок \(Format.money(TaxMath.depositTax(interest: d.interestEarned, rates)))").s,
                                      amount: Format.money(d.interestEarned - TaxMath.depositTax(interest: d.interestEarned, rates)))
                        }
                    }
                    Text(L("Податок з процентів банк утримує сам.").s)
                        .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func rateRow(_ value: String, _ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary)
                .lineLimit(2).multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Text(value).font(Theme.mono(18)).monospacedDigit().lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

func percent(_ v: Double) -> String {
    let p = v * 100
    return (p == p.rounded() ? String(format: "%.0f", p) : String(format: "%.1f", p).replacingOccurrences(of: ".", with: ",")) + "%"
}

// MARK: Зарплата

private struct SalaryPart: View {
    let rates: TaxRates
    @State private var amount: Double = 30_000
    @State private var fromNet = false

    var body: some View {
        let gross = fromNet ? TaxMath.gross(forNet: amount, rates) : amount
        let s = TaxMath.salary(gross: gross, rates)
        VStack(alignment: .leading, spacing: 18) {
            SegmentBar(items: [(false, L("Нараховано").s), (true, L("На руки").s)], selection: $fromNet)
            MoneyField(title: fromNet ? L("Хочу на руки на місяць").s : L("Зарплата до податків на місяць").s, value: $amount)
            HeroPanel {
                HeroCaption(fromNet ? L("Треба нарахувати").s : L("На руки").s)
                BigAmount(value: fromNet ? s.gross : s.net, size: 32).padding(.top, 6)
                SplitBar(parts: [(L("На руки").s, s.net), (L("ПДФО").s, s.pdfo), (L("ВЗ").s, s.military)], inverted: true)
                    .padding(.top, 16)
            }
            Surface {
                Line2(L("Нараховано").s, Format.money(s.gross))
                Rule()
                Line2(L("ПДФО \(percent(rates.pdfo))").s, "−" + Format.money(s.pdfo))
                Rule()
                Line2(L("Військовий збір \(percent(rates.military))").s, "−" + Format.money(s.military))
                Rule()
                Line2(L("На руки").s, Format.money(s.net))
            }
            Surface { LearnLink(.tax).padding(.horizontal, 16).padding(.vertical, 8) }.expertOnly()
            VStack(alignment: .leading, spacing: 12) {
                BlockTitle(L("Роботодавець платить").s)
                Surface {
                    Line2(L("ЄСВ \(percent(rates.esv)) понад зарплату").s, Format.money(s.employerEsv))
                    Rule()
                    Line2(L("Повна вартість працівника").s, Format.money(s.employerCost))
                    Rule()
                    Line2(L("Частка податків у вартості").s, percent((s.employerCost - s.net) / max(s.employerCost, 1)))
                }
            }
            HStack(spacing: 12) {
                Surface { Stat(value: Format.money(s.net * 12), label: L("на руки за рік").s).padding(16) }
                Surface { Stat(value: Format.money((s.pdfo + s.military) * 12), label: L("податків за рік").s).padding(16) }
            }
            if gross < rates.minWage {
                Text(L("Менше за мінімальну зарплату (\(Format.money(rates.minWage))) за повну ставку платити не можна.").s)
                    .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: ФОП

private struct FopPart: View {
    @Bindable var tax: TaxStore
    @State private var income: Double = 1_200_000
    @State private var selected = FopGroup.third

    var body: some View {
        let r = tax.rates
        let f = TaxMath.fop(selected, income: income, r)
        let salary = TaxMath.salary(gross: income / 12, r)
        VStack(alignment: .leading, spacing: 18) {
            SegmentBar(items: FopGroup.allCases.map { ($0, $0.title) }, selection: $selected)
            Text(selected.who).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
            MoneyField(title: L("Дохід за рік").s, value: $income)
            HeroPanel {
                HeroCaption(L("Податки ФОП за рік").s)
                BigAmount(value: f.total, size: 32).padding(.top, 6)
                HStack(alignment: .top, spacing: 16) {
                    Stat(value: Format.money(f.total / 12), label: L("у середньому на місяць").s, inverted: true)
                    Stat(value: percent(f.effective), label: L("від доходу").s, inverted: true)
                }
                .padding(.top, 14)
                SplitBar(parts: [(L("Єдиний").s, f.single), (L("ЄСВ").s, f.esv), (L("ВЗ").s, f.military)], inverted: true)
                    .padding(.top, 16)
            }
            Surface {
                Line2(L("Єдиний податок").s, Format.money(f.single))
                Rule()
                Line2(L("ЄСВ «за себе»").s, Format.money(f.esv))
                Rule()
                Line2(L("Військовий збір").s, Format.money(f.military))
                Rule()
                Line2(L("Лишається").s, Format.money(income - f.total))
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("Ліміт доходу").s).caption()
                    Spacer()
                    Text(Format.money(f.limit)).font(Theme.ui(style: .footnote)).monospacedDigit().foregroundStyle(.secondary)
                }
                Meter(value: f.limit > 0 ? income / f.limit : 0)
                Text(f.overLimit
                     ? L("Дохід більший за ліміт групи: з наступного кварталу доведеться перейти на іншу групу або загальну систему.").s
                     : L("Використано \(percent(income / max(f.limit, 1))) ліміту.").s)
                    .font(Theme.ui(style: .footnote))
                    .foregroundStyle(f.overLimit ? Theme.ink : .secondary)
                    .fontWeight(f.overLimit ? .semibold : .regular)
            }
            VStack(alignment: .leading, spacing: 12) {
                BlockTitle(L("Порівняння із зарплатою").s)
                Surface {
                    Line2(L("ФОП: лишається за рік").s, Format.money(income - f.total))
                    Rule()
                    Line2(L("Працівник: на руки за рік").s, Format.money(salary.net * 12))
                    Rule()
                    Line2(L("Різниця").s, Format.money(income - f.total - salary.net * 12))
                }
                }
            Button(tax.group == selected ? L("Це моя група - строки в календарі").s : L("Я ФОП цієї групи").s) {
                tax.group = tax.group == selected ? nil : selected
            }
            .buttonStyle(tax.group == selected ? AnyButtonStyle(InkButton()) : AnyButtonStyle(LineButton()))
        }
        .onAppear { if let g = tax.group { selected = g } }
    }
}

/// Обгортка, щоб обирати стиль кнопки за умовою.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: ButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

// MARK: Податкова знижка

private struct DeductionPart: View {
    @Bindable var tax: TaxStore
    @State private var salaryYear: Double = 360_000
    @State private var adding = false

    var body: some View {
        let r = tax.rates
        let eligible = tax.deductions.reduce(0) { $0 + $1.amount }
        let refund = TaxMath.refund(eligible: eligible, salaryYear: salaryYear, r)
        VStack(alignment: .leading, spacing: 18) {
            MoneyField(title: L("Зарплата до податків за рік").s, value: $salaryYear)
            HeroPanel {
                HeroCaption(L("Можна повернути").s)
                BigAmount(value: refund, size: 34).padding(.top, 6)
                HStack(alignment: .top, spacing: 16) {
                    Stat(value: Format.money(eligible), label: L("витрати").s, inverted: true)
                    Stat(value: Format.money(salaryYear * r.pdfo), label: L("ПДФО за рік").s, inverted: true)
                }
                .padding(.top, 14)
            }
            HStack {
                BlockTitle(L("Витрати").s)
                Spacer()
                Button { adding = true } label: { Label(L("Додати").s, systemImage: "plus") }
                    .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.ink)
            }
            if tax.deductions.isEmpty {
                Text(L("Витрат ще немає.").s)
                    .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
            } else {
                Surface {
                    ForEach(Array(tax.deductions.enumerated()), id: \.element.id) { i, d in
                        if i > 0 { Rule() }
                        HStack {
                            AmountRow(title: d.kind.title, subtitle: d.note.isEmpty ? L("18% повернуть: \(Format.money(d.amount * r.pdfo))").s : d.note,
                                      amount: Format.money(d.amount))
                            Button { tax.deductions.removeAll { $0.id == d.id } } label: {
                                Image(systemName: "xmark").font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 14)
                            .accessibilityLabel(L("Прибрати").s)
                        }
                    }
                }
            }
            Text(L("Декларація - до 31 грудня наступного року. Навчання - до \(Format.money(TaxMath.educationLimitPerMonth(r))) на місяць.").s)
                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).expertOnly()
        }
        .sheet(isPresented: $adding) { NewDeductionView { tax.deductions.append($0) } }
    }
}

private struct NewDeductionView: View {
    @Environment(\.dismiss) private var dismiss
    let add: (Deduction) -> Void
    @State private var kind = Deduction.Kind.education
    @State private var amount: Double?
    @State private var note = ""

    var body: some View {
        NavigationStack {
            LabForm {
                Section {
                    Picker(L("Витрата").s, selection: $kind) { ForEach(Deduction.Kind.allCases) { Text($0.title).tag($0) } }
                    TextField(L("Сума за рік, TAX").s, value: $amount, format: .number).keyboardType(.decimalPad)
                    TextField(L("Нотатка: заклад, банк, договір").s, text: $note)
                } footer: {
                    Text(kind.hint)
                }
                FormAction(title: L("Додати").s, disabled: (amount ?? 0) <= 0) {
                    add(Deduction(kind: kind, amount: amount ?? 0, note: note))
                    dismiss()
                }
            }
            .labForm()
            .navigationTitle(L("Витрата для знижки").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: Календар

private struct CalendarPart: View {
    let group: FopGroup?

    /// Чим ближчий строк, тим помітніший підпис: тиждень - червоний, місяць - золотий.
    static func urgency(_ date: Date) -> Color {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: date).day ?? 99
        return days <= 7 ? Theme.alert : days <= 30 ? Theme.amber.opacity(1) : Theme.muted
    }

    static func left(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: date).day ?? 0
        return days == 0 ? L("сьогодні").s : days == 1 ? L("завтра").s : L("за \(days) дн.").s
    }

    var body: some View {
        let list = TaxDeadline.upcoming(group: group)
        let byMonth = Dictionary(grouping: list) { Calendar.current.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .sorted { $0.key < $1.key }
        VStack(alignment: .leading, spacing: 18) {
            Text(group.map { L("Строки для фізособи і ФОП, \($0.title.lowercased()).").s } ?? L("Строки для фізособи. Оберіть групу у вкладці ФОП, щоб додати строки підприємця.").s)
                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).expertOnly()
            ForEach(byMonth, id: \.key) { month, items in
                VStack(alignment: .leading, spacing: 10) {
                    BlockTitle(BankText.monthYear(month))
                    Surface {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, d in
                            if i > 0 { Rule() }
                            HStack(alignment: .top, spacing: 14) {
                                VStack(spacing: 0) {
                                    Text(d.date.formatted(.dateTime.day())).font(Theme.mono(style: .title3, .bold)).monospacedDigit()
                                    Text(d.date.formatted(.dateTime.weekday(.abbreviated).locale(Lang.current.locale)))
                                        .font(Theme.ui(style: .caption2)).foregroundStyle(.secondary)
                                }
                                .frame(width: 40)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(d.title).font(Theme.ui(style: .subheadline, .semibold))
                                    Text(d.detail).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Text(Self.left(d.date)).font(Theme.ui(style: .caption1, .semibold)).foregroundStyle(Self.urgency(d.date))
                            }
                            .padding(14)
                        }
                    }
                }
            }
        }
    }
}

// MARK: Ставки

private struct RatesView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var tax: TaxStore

    var body: some View {
        NavigationStack {
            LabForm {
                Section {
                    field(L("Мінімальна зарплата, TAX").s, \.minWage)
                    field(L("Прожитковий мінімум, TAX").s, \.subsistence)
                } header: {
                    Text(L("На 1 січня").s)
                }
                Section(L("Ставки, частки від 1").s) {
                    field(L("ПДФО").s, \.pdfo)
                    field(L("Військовий збір").s, \.military)
                    field(L("ЄСВ").s, \.esv)
                    field(L("3 група, ставка").s, \.group3Rate)
                    field(L("3 група з ПДВ, ставка").s, \.group3VatRate)
                    field(L("ВЗ 3 групи, від доходу").s, \.militaryFop3Rate)
                }
                Section {
                    Button(L("Повернути ставки \(String(TaxRates.default.year)) року").s) { tax.rates = .default }
                }
            }
            .labForm()
            .navigationTitle(L("Ставки").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Готово").s) { dismiss() } } }
        }
    }

    private func field(_ title: String, _ key: WritableKeyPath<TaxRates, Double>) -> some View {
        LabeledContent(title) {
            TextField(title, value: Binding(get: { tax.rates[keyPath: key] }, set: { tax.rates[keyPath: key] = $0 }),
                      format: .number.precision(.fractionLength(0...3)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
    }
}
