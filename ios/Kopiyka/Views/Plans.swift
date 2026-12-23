import SwiftUI

// Депозит і кредит: сума й строк пальцем, а результат видно одразу.

struct OpenDepositView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: () async -> Void
    @State private var amount: Double? = 10_000
    @State private var months = 12
    @State private var renew = false
    @State private var note = ""
    @State private var balance: Double?
    @State private var screen = Screen()
    @State private var slip: Slip?

    static let rates = [1: 8.0, 3: 10.0, 6: 12.0, 12: 14.0]

    private var sum: Double { amount ?? 0 }
    /// Банк рахує календарні дні до дня закриття, а не місяці по тридцять.
    private var days: Double {
        let cal = Calendar.current, now = cal.startOfDay(for: .now)
        return Double(cal.date(byAdding: .month, value: months, to: now).flatMap { cal.dateComponents([.day], from: now, to: $0).day } ?? months * 30)
    }
    private var income: Double { sum * (Self.rates[months] ?? 0) / 100 * days / 365 }
    private var stops: [Double] { PlanSlider.round(500, max(500, min(((balance ?? 100_000) / 100).rounded(.down) * 100, 500_000))) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PlanAmount(amount: $amount, stops: stops, label: L("Сума, TAX").s)
                    TermPicker(months: $months, rates: Self.rates)
                    result
                    VStack(spacing: 0) {
                        Toggle(L("Продовжувати автоматично").s, isOn: $renew).tint(Theme.accentText).padding(.horizontal, 16).frame(minHeight: 56)
                        Rule()
                        TextField(L("Назва (необов'язково)").s, text: $note).padding(.horizontal, 16).frame(minHeight: 56)
                    }
                    .font(Theme.ui(style: .body, .semibold)).glass(12)
                }
                .padding(Theme.gutter)
            }
            .scrollDismissesKeyboard(.immediately)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .keyboardDone()
            .safeAreaInset(edge: .bottom) {
                PlanFoot(title: L("Відкрити депозит").s, error: sum > (balance ?? .infinity) ? L("Доступно \(Format.money(balance ?? 0))").s : screen.error,
                         off: sum < 500 || sum > (balance ?? .infinity) || screen.busy) {
                    if await screen.run({ try await model.api.openDeposit(amount: sum, months: months, autoRenew: renew, note: note) }) {
                        withAnimation(.smooth(duration: 0.3)) { slip = opened }
                        await done()
                    }
                }
            }
            .navigationTitle(L("Новий депозит").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
            .task {
                balance = try? await model.api.account().balance
                if let b = balance, sum > b { amount = stops.last { $0 <= b / 2 } ?? 500 }
            }
        }
        .lupoReceipt(slip) { dismiss() }
    }

    /// Скільки прийде: дохід росте місяць за місяцем.
    private var result: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Tx("Отримаєте", "You get back", "Получите")).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(.white.opacity(0.72))
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Digits.tight(Format.amount((sum + income).rounded()), size: 40, tracking: -1.6)).font(Theme.mono(40)).foregroundStyle(.white).contentTransition(.numericText(value: sum + income))
                Spacer(minLength: 0)
                Text("+" + Format.amount(income.rounded())).font(Theme.mono(22, .bold)).tracking(-0.8).foregroundStyle(Theme.accent).contentTransition(.numericText(value: income))
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            HStack(alignment: .bottom, spacing: months > 6 ? 5 : 8) {
                ForEach(1...months, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(i == months ? Theme.accent : Theme.accent.opacity(0.42))
                        .frame(height: 86 * CGFloat(i) / CGFloat(months))
                        .transition(.scale(scale: 0.2, anchor: .bottom).combined(with: .opacity))
                }
            }
            .frame(height: 86, alignment: .bottom).padding(.top, 16)
            HStack {
                Text(Tx("Сьогодні", "Today", "Сегодня")); Spacer()
                Text((Calendar.current.date(byAdding: .month, value: months, to: .now) ?? .now).formatted(.dateTime.day().month(.wide).year().locale(Lang.current.locale)))
            }
            .font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(.white.opacity(0.72)).padding(.top, 8)
        }
        .padding(18).background(Theme.bar, in: .rect(cornerRadius: 12, style: .continuous))
        .animation(.snappy(duration: 0.25), value: sum)
        .accessibilityElement(children: .combine)
    }

    private var opened: Slip {
        Slip(title: note.isEmpty ? Tx("Депозит", "Deposit", "Депозит") : note, sub: note.isEmpty ? "" : Tx("Депозит", "Deposit", "Депозит"), symbol: "lock.fill",
             amount: sum, status: Tx("Відкрито", "Opened", "Открыт"),
             lines: [Slip.when(.now), .init(title: L("Строк").s, value: L("\(months) міс. · \((Self.rates[months] ?? 0).formatted())%").s),
                     .init(title: Tx("Дохід", "Income", "Доход"), value: "≈ " + Format.short(income))])
    }
}

/// Ануїтет по місяцях: скільки з платежу йде на борг, а скільки - відсотки.
struct LoanPlan {
    struct Month: Identifiable { let id: Int; let date: Date; let body: Double, interest: Double, left: Double }
    let monthly: Double
    let months: [Month]
    var total: Double { monthly * Double(months.count) }

    /// P·r / (1 − (1 + r)^−n), r - місячна ставка.
    init(_ sum: Double, rate: Double, months n: Int, from: Date = .now) {
        let r = rate / 100 / 12, pay = n > 0 && sum > 0 ? sum * r / (1 - pow(1 + r, -Double(n))) : 0
        monthly = (pay * 100).rounded() / 100
        var left = sum, out: [Month] = []
        for i in 1...max(n, 1) where sum > 0 {
            let part = left * r
            left = max(0, left - (pay - part))
            out.append(Month(id: i, date: Calendar.current.date(byAdding: .month, value: i, to: from) ?? from, body: pay - part, interest: part, left: left))
        }
        months = out
    }
}

struct TakeCreditView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: () async -> Void
    @State private var amount: Double? = 10_000
    @State private var months = 12
    @State private var note = ""
    @State private var screen = Screen()
    @State private var slip: Slip?

    static let rates = [3: 18.0, 6: 20.0, 12: 22.0, 24: 24.0, 36: 26.0]

    private var sum: Double { amount ?? 0 }
    private var plan: LoanPlan { LoanPlan(sum, rate: Self.rates[months] ?? 0, months: months) }

    var body: some View {
        NavigationStack {
            let plan = plan
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PlanAmount(amount: $amount, stops: PlanSlider.round(1000, 500_000), label: L("Сума, TAX").s)
                    TermPicker(months: $months, rates: Self.rates)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Tx("Щомісяця", "Every month", "Каждый месяц")).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(.white.opacity(0.72))
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(Digits.tight(Format.amount(plan.monthly.rounded()), size: 40, tracking: -1.6)).font(Theme.mono(40)).foregroundStyle(.white).contentTransition(.numericText(value: plan.monthly))
                            Spacer(minLength: 0)
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(Tx("Відсотки", "Interest", "Проценты")).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(.white.opacity(0.72))
                                Text(Format.amount((plan.total - sum).rounded())).font(Theme.mono(22, .bold)).tracking(-0.8).foregroundStyle(Theme.accent).contentTransition(.numericText(value: plan.total))
                            }
                        }
                        .lineLimit(1).minimumScaleFactor(0.6)
                        LoanBars(plan: plan).padding(.top, 14)
                    }
                    .padding(18).background(Theme.bar, in: .rect(cornerRadius: 12, style: .continuous))
                    .animation(.snappy(duration: 0.25), value: sum)
                    VStack(spacing: 0) {
                        TextField(L("Мета (необов'язково)").s, text: $note).padding(.horizontal, 16).frame(minHeight: 56)
                        Rule()
                        NavigationLink { LoanSchedule(plan: plan) } label: {
                            HStack { Text(Tx("Графік платежів", "Payment schedule", "График платежей")); Spacer(); Image(systemName: "chevron.right").font(Theme.ui(12, .bold)).foregroundStyle(.tertiary) }
                                .padding(.horizontal, 16).frame(minHeight: 56).contentShape(.rect)
                        }
                        .buttonStyle(RowPress())
                    }
                    .font(Theme.ui(style: .body, .semibold)).glass(12)
                }
                .padding(Theme.gutter)
            }
            .scrollDismissesKeyboard(.immediately)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .keyboardDone()
            .safeAreaInset(edge: .bottom) {
                PlanFoot(title: L("Оформити кредит").s, error: screen.error, off: sum < 1000 || sum > 500_000 || screen.busy) {
                    if await screen.run({ try await model.api.takeCredit(amount: sum, months: months, note: note) }) {
                        withAnimation(.smooth(duration: 0.3)) { slip = issued }
                        await done()
                    }
                }
            }
            .navigationTitle(L("Новий кредит").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
        }
        .lupoReceipt(slip) { dismiss() }
    }

    private var issued: Slip {
        Slip(title: note.isEmpty ? Tx("Кредит", "Loan", "Кредит") : note, sub: note.isEmpty ? "" : Tx("Кредит", "Loan", "Кредит"), symbol: "building.columns.fill", sign: "+",
             amount: sum, status: L("Видано").s,
             lines: [Slip.when(.now), .init(title: L("Строк").s, value: L("\(months) міс. · \((Self.rates[months] ?? 0).formatted())%").s),
                     .init(title: L("Щомісяця").s, value: "≈ " + Format.short(plan.monthly))])
    }
}

/// Кожен стовпчик - платіж: знизу борг, зверху відсотки.
private struct LoanBars: View {
    let plan: LoanPlan
    private let h: CGFloat = 86

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: plan.months.count > 12 ? 2.5 : 5) {
                ForEach(plan.months) { m in
                    let part = plan.monthly > 0 ? m.interest / plan.monthly : 0
                    VStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Theme.accent).frame(height: max(2, h * part))
                        RoundedRectangle(cornerRadius: 2, style: .continuous).fill(.white.opacity(0.30)).frame(height: h * (1 - part))
                    }
                }
            }
            HStack(spacing: 14) {
                key(.white.opacity(0.30), Tx("Борг", "Principal", "Долг")); key(Theme.accent, Tx("Відсотки", "Interest", "Проценты"))
                Spacer()
                if let l = plan.months.last { Text(l.date.formatted(.dateTime.month(.wide).year().locale(Lang.current.locale))) }
            }
            .font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(.white.opacity(0.72)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityHidden(true)
    }

    private func key(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 11, height: 11); Text(t) }
    }
}

struct LoanSchedule: View {
    let plan: LoanPlan
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                row("", Tx("Борг", "Principal", "Долг"), Tx("Відсотки", "Interest", "Проценты"), Tx("Лишиться", "Left", "Останется"), head: true)
                ForEach(plan.months) { m in
                    Rule()
                    row(m.date.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits).locale(Lang.current.locale)), Format.amount(m.body.rounded()), Format.amount(m.interest.rounded()), Format.amount(m.left.rounded()))
                }
            }
            .glass(12).padding(Theme.gutter)
        }
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .navigationTitle(Tx("Графік платежів", "Payment schedule", "График платежей"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ a: String, _ b: String, _ c: String, _ d: String, head: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(a).font(Theme.ui(style: .footnote, .semibold)).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array([b, c, d].enumerated()), id: \.offset) { i, t in
                Text(t).font(head ? Theme.ui(style: .footnote, .semibold) : Theme.mono(15, i == 0 ? .bold : .regular)).foregroundStyle(head || i == 1 ? Theme.muted : Theme.ink).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 14).frame(minHeight: head ? 40 : 46)
        .accessibilityElement(children: .combine)
    }
}

/// Низ екрана: помилка, якщо є, і одна головна дія.
struct PlanFoot: View {
    let title: String
    var error: String?
    var off = false
    let act: () async -> Void
    var body: some View {
        VStack(spacing: 8) {
            if let error { Text(error).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.alert).multilineTextAlignment(.center) }
            Button(title) { Task { await act() } }.buttonStyle(InkButton()).disabled(off)
        }
        .padding(.horizontal, Theme.gutter).padding(.vertical, 12).background(Theme.bg)
    }
}
