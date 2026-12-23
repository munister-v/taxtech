import SwiftUI

/// Стан екрана банку: помилка й «зайнято» для дій, що ходять на сервер.
@MainActor @Observable
final class Screen {
    var error: String?
    var busy = false

    /// Виконує дію, показує помилку сервера, якщо вона є. Повертає, чи вдалося.
    @discardableResult
    func run(_ work: () async throws -> Void) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            try await work()
            error = nil
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

/// Помилка сервера під формою.
struct ErrorSection: View {
    let error: String?

    var body: some View {
        if let error {
            Section { Text(error).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary) }
        }
    }
}

/// Головна дія форми: чорна плитка на всю ширину.
struct FormAction: View {
    let title: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Section {
            Button(title, action: action)
                .buttonStyle(InkButton())
                .disabled(disabled)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }
}

/// Плоска смуга прогресу.
struct Meter: View {
    let value: Double
    var tint: Color = Theme.accent

    var body: some View {
        GeometryReader { g in
            Capsule().fill(Theme.line)
                .overlay(alignment: .leading) {
                    Capsule().fill(tint).frame(width: max(6, g.size.width * max(0, min(value, 1))))
                }
        }
        .frame(height: 6)
    }
}

/// Два підписи в рядок: ліворуч назва, праворуч значення.
struct Line: View {
    let title: String
    let value: String

    init(_ title: String, _ value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        LabeledContent(title, value: value).monospacedDigit()
    }
}

/// Одна сума й одна кнопка: поповнити рахунок, картку, ціль, внести платіж. Далі той самий аркуш показує чек.
struct AmountSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let action: String
    var hint: String?
    var quick = [100.0, 500, 1000, 5000]
    @State var amount: Double?
    /// Виконує операцію й віддає чек.
    let submit: (Double) async throws -> Slip
    @State private var screen = Screen()
    @State private var slip: Slip?

    var body: some View {
        NavigationStack {
            // велика сума посередині, готові суми під нею, одна кнопка внизу
            VStack(spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("0", value: $amount, format: .number.locale(Lang.current.locale))
                        .keyboardType(.decimalPad)
                        .font(Theme.mono(48))
                        .multilineTextAlignment(.center)
                        .monospacedDigit()
                        .fixedSize()
                    Text("TAX").font(Theme.ui(17, .bold)).tracking(1.5).foregroundStyle(Theme.accentText)
                }
                .padding(.top, 20)
                HStack(spacing: 8) {
                    ForEach(quick, id: \.self) { v in
                        let on = amount == v
                        Button { amount = v } label: {
                            Text(Format.amount(v)).font(Theme.ui(style: .subheadline, .semibold)).monospacedDigit()
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .foregroundStyle(on ? Theme.onInk : Theme.ink)
                                .background(on ? AnyShapeStyle(Theme.ink) : AnyShapeStyle(Theme.frost), in: .rect(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if let hint { Text(hint).font(Theme.ui(style: .subheadline)).foregroundStyle(Theme.muted).multilineTextAlignment(.center) }
                if let e = screen.error { Text(e).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.alert).multilineTextAlignment(.center) }
                Spacer(minLength: 0)
                Button(action) {
                    let a = amount ?? 0
                    Task {
                        var made: Slip?
                        if await screen.run({ made = try await submit(a) }) { withAnimation(.smooth(duration: 0.3)) { slip = made } }
                    }
                }
                .buttonStyle(InkButton())
                .disabled((amount ?? 0) <= 0 || screen.busy)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .screenBackground()
            .keyboardDone()
            .sensoryFeedback(.selection, trigger: amount)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
        }
        .lupoReceipt(slip) { dismiss() }
        .presentationDetents(slip == nil ? [.medium] : [.large])
    }
}

enum BankText {
    static var types: [String: String] { ["topup": L("Поповнення").s, "transfer": L("Перекази").s, "payment": L("Покупки").s, "payout": L("Виплати").s,
                        "donation": L("Донати").s, "credit": L("Кредити").s, "deposit": L("Депозити").s, "savings": L("Накопичення").s,
                        "marketplace": L("Магазин").s, "exchange": L("Обмін валют").s, "credit_repay": L("Погашення кредиту").s, "card_topup": L("Поповнення картки").s] }

    static func type(_ t: String) -> String { types[t] ?? t.capitalized }

    /// Службові рахунки продавців навчального банку - людською мовою.
    static var merchants: [String: String] { ["MRC-UTILITIES-01": L("Комунальні послуги").s, "MRC-ONLINE-01": L("Онлайн-покупки").s,
                            "MRC-FUEL-01": "Пальне", "MRC-GROCERY-01": "Продукти", "MRC-CAFE-01": "Кафе",
                            "MRC-GROCERY-02": "Продукти", "MRC-TRANSPORT-01": "Транспорт", "MRC-PHARMA-01": "Аптека",
                            "MRC-CINEMA-01": L("Кіно").s, "MRC-TELECOM-01": L("Зв'язок").s] }

    static func recipient(_ account: String) -> String { merchants[account] ?? account }

    static var frequencies: [(String, String)] { [("weekly", L("Щотижня").s), ("monthly", L("Щомісяця").s)] }

    static func frequency(_ f: String) -> String { frequencies.first { $0.0 == f }?.1 ?? f }

    /// «2026-11-27» чи «2026-11-27 10:38:31» → «27 листопада 2026».
    static func date(_ s: String?) -> String {
        guard let s, s.count >= 10 else { return "-" }
        guard let d = ServerDate.day(s) else { return s }
        // без «р.»: «27 жовтня 2026»
        return d.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale)) + " "
            + String(Calendar.current.component(.year, from: d))
    }

    /// «2026-10-27» → дата; nil, якщо рядок не схожий на день.
    static func day(_ s: String) -> Date? { ServerDate.day(s) }

    /// «Травень 2027» - без «р.» і без розділювача тисяч у році.
    static func monthYear(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Lang.current.locale
        f.dateFormat = "LLLL"
        return f.string(from: d).capitalized + " " + String(Calendar.current.component(.year, from: d))
    }

    /// «Сьогодні», «Учора» або «27 жовтня».
    static func dayTitle(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return L("Сьогодні").s }
        if cal.isDateInYesterday(day) { return L("Учора").s }
        return day.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale))
    }

    static func isoDay(_ d: Date) -> String { ServerDate.isoDay(d) }
}
