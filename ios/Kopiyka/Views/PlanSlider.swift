import SwiftUI

/// Повзунок із круглими сумами: палець ведуть будь-де по смузі, кожен крок відчутний.
struct PlanSlider: View {
    @Binding var value: Double
    let stops: [Double]
    let label: String
    var dark = false

    private var at: Int { stops.enumerated().min { abs($0.element - value) < abs($1.element - value) }?.offset ?? 0 }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 16, x = stops.count > 1 ? w * CGFloat(at) / CGFloat(stops.count - 1) : w
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(dark ? .white.opacity(0.16) : Theme.ink.opacity(0.09)).frame(height: 12)
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.accent).frame(width: x + 8, height: 12)
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(dark ? .white : Theme.ink).frame(width: 16, height: 36).offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                guard stops.count > 1 else { return }
                let i = Int((min(max((v.location.x - 8) / w, 0), 1) * CGFloat(stops.count - 1)).rounded())
                if stops[i] != value { withAnimation(.snappy(duration: 0.16)) { value = stops[i] } }
            })
        }
        .frame(height: 44)
        .sensoryFeedback(.selection, trigger: at)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(Format.short(value))
        .accessibilityAdjustableAction { d in
            guard !stops.isEmpty else { return }
            value = stops[min(max(at + (d == .increment ? 1 : -1), 0), stops.count - 1)]
        }
    }

    /// Круглі суми від і до: 500, 1 000, 1 500, 2 000, 3 000 …
    static func round(_ from: Double, _ to: Double) -> [Double] {
        var out: [Double] = []
        for p in [1.0, 10, 100, 1000, 10_000, 100_000] {
            for m in [1.0, 1.5, 2, 2.5, 3, 4, 5, 6, 7, 8, 9] where m * p >= from && m * p <= to && (m * p) == (m * p).rounded() { out.append(m * p) }
        }
        if out.first != from { out.insert(from, at: 0) }
        if let l = out.last, l < to { out.append(to) }
        return out
    }
}

/// Сума, яку можна і ввести, і протягнути.
struct PlanAmount: View {
    @Binding var amount: Double?
    let stops: [Double]
    let label: String
    var size: CGFloat = 52

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("0", value: $amount, format: .number.precision(.fractionLength(0...2)).locale(Lang.current.locale))
                    .keyboardType(.decimalPad).font(Theme.mono(size)).tracking(-size * 0.04).fixedSize().accessibilityLabel(label)
                Text("TAX").font(Theme.ui(17, .bold)).tracking(1.5).foregroundStyle(Theme.accentText)
                Spacer(minLength: 0)
            }
            PlanSlider(value: Binding(get: { amount ?? 0 }, set: { amount = $0 }), stops: stops, label: label)
        }
    }
}

/// Вибір строку: ставка велика, місяці під нею.
struct TermPicker: View {
    @Binding var months: Int
    let rates: [Int: Double]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(rates.keys.sorted(), id: \.self) { m in
                let on = months == m
                Button { withAnimation(.snappy(duration: 0.25)) { months = m } } label: {
                    VStack(spacing: 3) {
                        Text("\((rates[m] ?? 0).formatted())%").font(Theme.mono(19, .bold)).tracking(-0.8)
                        Text(L("\(m) міс.").s).font(Theme.ui(13, .semibold)).opacity(0.7)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(on ? Theme.onInk : Theme.ink)
                    .frame(maxWidth: .infinity).frame(height: 62)
                    .background(on ? Theme.ink : Theme.surface, in: .rect(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? .clear : Theme.line, lineWidth: 1))
                    .contentShape(.rect)
                }
                .buttonStyle(PressScale()).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: months)
    }
}
