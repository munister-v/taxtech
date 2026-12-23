import SwiftUI

// Конвертер: одна сума одразу в усіх валютах. Торкнувся рядка - вводиш у ньому. Ціну можна взяти камерою.

/// Курси банку: з мережі, а без неї останні збережені.
struct RateBook: Codable, Equatable, Sendable {
    var mid: [String: Double] = [:]
    var at = ""

    static let all = ["TAX", "EUR", "USD", "GBP", "CHF", "PLN"]
    private static let key = "fx.book"

    static var saved: RateBook { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(RateBook.self, from: $0) } ?? RateBook() }

    static func load(_ api: API) async -> RateBook {
        guard let r = try? await api.fxRates(), !r.rates.isEmpty else { return saved }
        let b = RateBook(mid: Dictionary(r.rates.map { ($0.currency, $0.mid) }, uniquingKeysWith: { a, _ in a }), at: r.updatedAt)
        if let d = try? JSONEncoder().encode(b) { UserDefaults.standard.set(d, forKey: key) }
        return b
    }

    func turn(_ v: Double, _ from: String, _ to: String) -> Double? {
        guard let a = from == "TAX" ? 1 : mid[from], let b = to == "TAX" ? 1 : mid[to], b > 0 else { return nil }
        return v * a / b
    }

    /// Коротко, як на ціннику: від сотні без копійок.
    static func brief(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(v >= 100 ? 0...0 : v == v.rounded() ? 0...0 : 2...2)).locale(Lang.current.locale))
    }
}

struct ConverterView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("fx.active") private var active = "EUR"
    @State private var digits = "10"
    @State private var book = RateBook.saved
    /// Щойно вибраний рядок: перша цифра починає число спочатку.
    @State private var clean = true
    @State private var lens = false
    /// Телефон із кнопкою «Додому»: рядки й клавіші нижчі, щоб усе стало без прокрутки.
    @State private var short = false

    private var typed: Double { Double(digits) ?? 0 }

    var body: some View {
        NavigationStack {
            GeometryReader { g in
            VStack(spacing: short ? 9 : 14) {
                VStack(spacing: 0) {
                    ForEach(Array(RateBook.all.enumerated()), id: \.element) { i, c in
                        if i > 0 { Rule() }
                        row(c)
                    }
                }
                .background(Theme.surface, in: .rect(cornerRadius: 12, style: .continuous))
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
                Spacer(minLength: 0)
                Button { lens = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "camera.viewfinder").font(Theme.ui(20, .bold)).foregroundStyle(Theme.accent)
                        Text(Tx("Навести на ціну", "Point at a price", "Навести на цену")).font(Theme.ui(17, .bold))
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: short ? 46 : 54)
                    .background(Theme.bar, in: .rect(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(PressScale())
                keypad
            }
            .padding(.horizontal, Theme.gutter).padding(.vertical, short ? 8 : Theme.gutter)
            .frame(width: g.size.width, height: g.size.height)
            .onChange(of: g.size.height < 640, initial: true) { _, s in short = s }
            }
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .navigationTitle(Tx("Конвертер", "Converter", "Конвертер"))
            .navigationBarTitleDisplayMode(.inline)
            .closable()
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: digits)
        .sensoryFeedback(.selection, trigger: active)
        .fullScreenCover(isPresented: $lens) {
            PriceLens(book: book) { v, c in active = c; digits = Self.plain(v); clean = true }
        }
        .task {
            book = await RateBook.load(model.api)
            #if DEBUG
            if ProcessInfo.processInfo.environment["KOPIYKA_LENS"] != nil { lens = true }
            #endif
        }
    }

    private func row(_ c: String) -> some View {
        let on = c == active, v = on ? typed : book.turn(typed, active, c)
        return Button {
            guard !on else { return }
            // сума рядка стає тією, яку вводять далі
            if let v { digits = Self.plain(v) }
            clean = true
            withAnimation(reduce ? nil : .smooth(duration: 0.2)) { active = c }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(c).font(Theme.ui(17, .bold)).frame(width: 46, alignment: .leading)
                Text(name(c)).font(Theme.ui(style: .footnote, .medium)).foregroundStyle(on ? Theme.onAccent.opacity(0.7) : Theme.muted).lineLimit(1)
                Spacer(minLength: 8)
                Text(on ? shown : v.map { Format.amount($0) } ?? "-")
                    .font(Theme.mono(on ? 28 : 22, on ? .bold : .regular)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
            .foregroundStyle(on ? Theme.onAccent : Theme.ink)
            .padding(.horizontal, 16).frame(minHeight: short ? (on ? 54 : 47) : on ? 64 : 54)
            .background(on ? Theme.accent : .clear)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(reduce ? nil : .smooth(duration: 0.2), value: digits)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func name(_ c: String) -> String {
        c == "TAX" ? "TaxTech" : (Lang.current.locale.localizedString(forCurrencyCode: c) ?? c)
    }

    /// Набране з розділювачами мови; кома лишається, поки її не дописали.
    private var shown: String {
        let p = digits.split(separator: ".", omittingEmptySubsequences: false), whole = Double(p[0]) ?? 0
        let w = whole.formatted(.number.precision(.fractionLength(0)).grouping(.automatic).locale(Lang.current.locale))
        return p.count > 1 ? w + (Lang.current.locale.decimalSeparator ?? ",") + p[1] : w
    }

    private static func plain(_ v: Double) -> String {
        let s = String(format: "%.2f", v)
        return s.hasSuffix(".00") ? String(s.dropLast(3)) : s
    }

    // MARK: Клавіші

    private var keypad: some View {
        let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"]
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: short ? 6 : 8) {
            ForEach(keys, id: \.self) { k in
                Button { tap(k) } label: {
                    Group {
                        if k == "⌫" { Image(systemName: "delete.left").font(Theme.ui(21, .semibold)) } else { Text(k == "." ? (Lang.current.locale.decimalSeparator ?? ",") : k) }
                    }
                    .font(Theme.ui(short ? 23 : 26, .bold)).frame(maxWidth: .infinity).frame(height: short ? 44 : 54)
                    .background(Theme.frost, in: .rect(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(k == "⌫" ? L("Видалити").s : k == "." ? Tx("Кома", "Decimal point", "Запятая") : k)
            }
        }
    }

    private func tap(_ k: String) {
        defer { clean = false }
        if k == "⌫" { digits = clean || digits.count < 2 ? "0" : String(digits.dropLast()); return }
        if clean { digits = k == "." ? "0." : k; return }
        if k == "." { if !digits.contains(".") { digits += "." }; return }
        if let dot = digits.firstIndex(of: "."), digits.distance(from: dot, to: digits.endIndex) > 2 { return }
        guard digits.count < 9 else { return }
        digits = digits == "0" ? k : digits + k
    }
}
