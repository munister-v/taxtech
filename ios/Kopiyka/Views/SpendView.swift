import SwiftUI

// Витрати місяця плитками: площа - це гроші. Торкнувся - місця, операції й ліміт категорії.

struct SpendView: View {
    @Environment(AppModel.self) private var model
    @State private var all: [API.Transaction] = []
    @State private var month = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    @State private var budget = Budget.saved
    @State private var ready = false
    /// Після перенесення місця в іншу категорію рахуємо наново.
    @State private var tick = 0
    @State private var path: [Spend] = []

    private var now: SpendMonth { _ = tick; return SpendMonth(all, month: month) }
    private func shift(_ n: Int) -> Date { Calendar.current.date(byAdding: .month, value: n, to: month) ?? month }
    private var first: Date { all.map(\.date).min() ?? .now }
    private var isNow: Bool { Calendar.current.isDate(month, equalTo: .now, toGranularity: .month) }

    var body: some View {
        NavigationStack(path: $path) {
            let m = now
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    head(m)
                    if !ready { ProgressView().frame(maxWidth: .infinity).padding(60) }
                    else if m.parts.isEmpty { BrandEmpty(title: Tx("Без витрат", "No spending", "Без трат")) }
                    else {
                        Treemap(parts: m.parts, budget: budget) { path = [$0] }
                            .frame(height: 400).id(month)
                        places(m)
                        habits
                    }
                }
                .padding(.horizontal, Theme.gutter).padding(.top, 4).padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .navigationTitle(Tx("Витрати", "Spending", "Траты"))
            .navigationBarTitleDisplayMode(.inline)
            .closable()
            .navigationDestination(for: Spend.self) { k in SpendPartView(kind: k, month: month, all: all, budget: $budget) { tick += 1 } }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .task {
            await Spend.warm()
            all = model.api.cached("transactions/history") ?? []
            ready = !all.isEmpty
            if let v = try? await model.api.history() { all = v }
            ready = true
            #if DEBUG
            let env = ProcessInfo.processInfo.environment
            if let n = env["KOPIYKA_MONTH"].flatMap(Int.init) { month = shift(-n) }
            if let k = env["KOPIYKA_SPEND"].flatMap(Spend.init) { path = [k] }
            #endif
        }
        .onChange(of: budget) { _, b in b.save() }
        .sensoryFeedback(.selection, trigger: month)
    }

    private func head(_ m: SpendMonth) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(MonthDigest.name(month)).font(Theme.ui(20, .bold)).contentTransition(.numericText())
                Spacer()
                step("chevron.left", -1, off: month <= first)
                step("chevron.right", 1, off: isNow)
            }
            HeroAmount(value: m.total, size: 54).animation(.snappy, value: m.total)
            if let c = versus(m) { Text(c).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.muted) }
        }
    }

    private func step(_ s: String, _ n: Int, off: Bool) -> some View {
        Button { withAnimation(.smooth(duration: 0.35)) { month = shift(n) } } label: {
            Image(systemName: s).font(Theme.ui(16, .bold)).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(PressScale()).disabled(off).opacity(off ? 0.25 : 1)
        .accessibilityLabel(n < 0 ? Tx("Попередній місяць", "Previous month", "Предыдущий месяц") : Tx("Наступний місяць", "Next month", "Следующий месяц"))
    }

    /// Порівняння чесне: з тією самою кількістю днів минулого місяця.
    private func versus(_ m: SpendMonth) -> String? {
        let was = Spend.before(all, month: month)
        guard was > 0, m.total > 0 else { return nil }
        let d = Int(((m.total - was) / was * 100).rounded())
        return L("\(d >= 0 ? "+" : "−")\(abs(d))% до минулого місяця").s
    }

    @ViewBuilder private var habits: some View {
        let list = { _ = tick; return Habit.find(all) }()
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Tx("Щомісяця", "Every month", "Каждый месяц")).font(Theme.ui(20, .bold)).tracking(-0.3)
                    Spacer()
                    Text(Digits.tight(Format.amount(list.reduce(0) { $0 + $1.sum }.rounded()), size: 18, tracking: -0.7)).font(Theme.mono(18, .bold))
                }
                .padding(.top, 8)
                VStack(spacing: 0) {
                    ForEach(Array(list.prefix(8).enumerated()), id: \.element.id) { i, h in
                        if i > 0 { Rule().padding(.leading, 64) }
                        HStack(spacing: 14) {
                            Image(systemName: h.kind.symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.onAccent).frame(width: 36, height: 36).background(Theme.accent.opacity(0.34), in: .circle)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(h.name).font(Theme.ui(style: .body, .medium)).lineLimit(1)
                                Text(next(h)).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted)
                            }
                            Spacer(minLength: 8)
                            Text(Format.amount(h.sum)).font(Theme.ui(18, .semibold)).monospacedDigit()
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .accessibilityElement(children: .combine)
                    }
                }
                .glass(12)
            }
        }
    }

    /// Коли спишеться знову.
    private func next(_ h: Habit) -> String {
        let cal = Calendar.current, d = cal.nextDate(after: .now, matching: DateComponents(day: h.day), matchingPolicy: .previousTimePreservingSmallerComponents) ?? .now
        return d.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale))
    }

    private func places(_ m: SpendMonth) -> some View {
        let list = Dictionary(grouping: m.parts.flatMap(\.list)) { TransactionRow(tx: $0).title }
            .map { (name: $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }, n: $0.value.count) }.sorted { $0.sum > $1.sum }.prefix(6)
        return VStack(alignment: .leading, spacing: 10) {
            Text(L("Кому найбільше").s).font(Theme.ui(20, .bold)).tracking(-0.3).padding(.top, 8)
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.name) { i, p in
                    if i > 0 { Rule().padding(.leading, 64) }
                    HStack(spacing: 14) {
                        SlipBadge(initials: Slip.initials(p.name), symbol: "bag.fill", size: 36)
                        Text(p.name).font(Theme.ui(style: .body, .medium)).lineLimit(1)
                        Spacer(minLength: 8)
                        if p.n > 1 { Text("×\(p.n)").font(Theme.mono(14)).foregroundStyle(Theme.muted) }
                        Text(Format.amount(p.sum)).font(Theme.ui(18, .semibold)).monospacedDigit()
                    }
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .accessibilityElement(children: .combine)
                }
            }
            .glass(12)
        }
    }
}

/// Плитки пропорційно сумам: кожна якнайближча до квадрата.
private struct Treemap: View {
    let parts: [SpendMonth.Part]
    let budget: Budget
    let open: (Spend) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false

    var body: some View {
        GeometryReader { g in
            let boxes = Self.place(parts.map(\.sum), CGRect(origin: .zero, size: g.size))
            ForEach(Array(parts.enumerated()), id: \.element.id) { i, p in
                let r = boxes[i].insetBy(dx: 3, dy: 3)
                Button { open(p.kind) } label: { tile(p, i, r.size) }
                    .buttonStyle(PressScale())
                    .frame(width: max(r.width, 1), height: max(r.height, 1))
                    .scaleEffect(on || reduce ? 1 : 0.7).opacity(on ? 1 : 0)
                    .animation(reduce ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.8).delay(Double(i) * 0.045), value: on)
                    .offset(x: r.minX, y: r.minY)
            }
        }
        .padding(-3)
        .onAppear { on = true }
    }

    private func tile(_ p: SpendMonth.Part, _ i: Int, _ s: CGSize) -> some View {
        let look: (Color, Color) = switch i {
        case 0: (Theme.accent, Theme.onAccent)
        case 1: (Theme.bar, .white)
        case 2: (Theme.pale, Theme.ink)
        case 3: (Theme.moss, .white)
        default: (Theme.surface, Theme.ink)
        }
        let wide = s.width > 86 && s.height > 84, big = s.width > 150 && s.height > 130, cap = budget[p.kind], over = cap.map { p.sum > $0 } ?? false
        let row = s.height <= 50 && s.width > 70   // низька й широка: сума стає поруч зі значком
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(look.0)
            if i > 3 { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1) }
            if row {
                HStack(spacing: 6) {
                    Image(systemName: p.kind.symbol).font(.system(size: 15, weight: .semibold))
                    Spacer(minLength: 0)
                    Text(Digits.tight(Format.amount(p.sum.rounded()), size: 15, tracking: -0.6)).font(Theme.mono(15, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                }
                .foregroundStyle(look.1).padding(.horizontal, 9).frame(maxHeight: .infinity)
            } else {
            VStack(alignment: .leading, spacing: 2) {
                Image(systemName: p.kind.symbol).font(.system(size: big ? 24.0 : 17.0, weight: .semibold)).frame(height: big ? 28.0 : 20.0)
                Spacer(minLength: 0)
                if wide { Text(p.kind.title).font(Theme.ui(big ? 17 : 14, .bold)).lineLimit(big ? 2 : 1).minimumScaleFactor(0.8) }
                if s.width > 58 && s.height > 50 {
                    Text(Digits.tight(Format.amount(p.sum.rounded()), size: big ? 30 : 18, tracking: big ? -1.2 : -0.6)).font(Theme.mono(big ? 30 : 18, big ? .regular : .bold)).lineLimit(1).minimumScaleFactor(0.6)
                }
                if let cap, wide {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(look.1.opacity(0.18))
                            Capsule().fill(look.1).frame(width: g.size.width * min(p.sum / max(cap, 1), 1))
                        }
                    }
                    .frame(height: 5).padding(.top, 5)
                }
            }
            .foregroundStyle(look.1)
            .padding(wide ? 14 : 9)
            }
            if over {
                Image(systemName: "exclamationmark").font(.system(size: 12, weight: .black)).foregroundStyle(.white).frame(width: 22, height: 22)
                    .background(Theme.alert, in: .circle).padding(9).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .contentShape(.rect(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(p.kind.title)
        .accessibilityValue(Format.short(p.sum) + (over ? ", " + Tx("понад ліміт", "over the limit", "сверх лимита") : ""))
    }

    /// Squarified treemap (Bruls, Huizing, van Wijk). Дрібні частини не дрібніші за 3,5%, щоб у них влучав палець.
    static func place(_ raw: [Double], _ rect: CGRect) -> [CGRect] {
        let total = raw.reduce(0, +)
        guard total > 0 else { return raw.map { _ in .zero } }
        var v = raw.map { max($0 / total, 0.035) }
        let sum = v.reduce(0, +), area = rect.width * rect.height
        v = v.map { $0 / sum * area }
        var out: [CGRect] = [], left = rect, row: [Double] = []
        func worst(_ r: [Double], _ side: Double) -> Double {
            let s = r.reduce(0, +)
            guard s > 0, let hi = r.max(), let lo = r.min() else { return .infinity }
            return max(side * side * hi / (s * s), s * s / (side * side * lo))
        }
        func lay(_ r: [Double]) {
            let s = r.reduce(0, +)
            if left.width >= left.height {
                let w = s / left.height; var y = left.minY
                for a in r { let h = a / w; out.append(CGRect(x: left.minX, y: y, width: w, height: h)); y += h }
                left = CGRect(x: left.minX + w, y: left.minY, width: left.width - w, height: left.height)
            } else {
                let h = s / left.width; var x = left.minX
                for a in r { let w = a / h; out.append(CGRect(x: x, y: left.minY, width: w, height: h)); x += w }
                left = CGRect(x: left.minX, y: left.minY + h, width: left.width, height: left.height - h)
            }
        }
        for a in v {
            let side = min(left.width, left.height)
            if row.isEmpty || worst(row + [a], side) <= worst(row, side) { row.append(a) } else { lay(row); row = [a] }
        }
        if !row.isEmpty { lay(row) }
        return out
    }
}

struct SpendPartView: View {
    let kind: Spend
    let month: Date
    let all: [API.Transaction]
    @Binding var budget: Budget
    var changed: () -> Void = {}
    @State private var opened: API.Transaction?
    @State private var tick = 0
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var data: SpendMonth { _ = tick; return SpendMonth(all, month: month) }
    /// Шість місяців до вибраного включно.
    private var past: [(at: Date, sum: Double)] {
        _ = tick
        return (0..<6).reversed().compactMap { n in
            Calendar.current.date(byAdding: .month, value: -n, to: month).map { ($0, SpendMonth(all, month: $0).part(kind).sum) }
        }
    }

    var body: some View {
        let m = data, p = m.part(kind)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(MonthDigest.name(month)).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.muted)
                    HeroAmount(value: p.sum, size: 54)
                }
                bars
                cap(p.sum, m.gone)
                if !p.list.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(p.list.prefix(40).enumerated()), id: \.element.id) { i, t in
                            if i > 0 { Rule().padding(.leading, 68) }
                            Button { opened = t } label: { ActivityRow(tx: t).contentShape(.rect) }.buttonStyle(RowPress())
                        }
                    }
                    .glass(12)
                }
            }
            .padding(.horizontal, Theme.gutter).padding(.top, 4).padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $opened, onDismiss: { tick += 1; changed() }) { TransactionDetailView(tx: $0) }
        .onAppear { withAnimation(reduce ? nil : .spring(response: 0.6, dampingFraction: 0.82)) { grown = true } }
    }

    private var bars: some View {
        let list = past, top = max(list.map(\.sum).max() ?? 1, budget[kind] ?? 0, 1), f = Date.FormatStyle.dateTime.month(.abbreviated).locale(Lang.current.locale)
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, x in
                let last = i == list.count - 1
                VStack(spacing: 6) {
                    Text(x.sum > 0 ? RateBook.brief(x.sum.rounded()) : "").font(Theme.mono(12, .bold)).foregroundStyle(last ? Theme.ink : Theme.muted).lineLimit(1).minimumScaleFactor(0.6)
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(last ? Theme.accent : Theme.ink.opacity(0.13))
                        .frame(height: max(4, 116 * (grown ? x.sum / top : 0)))
                    Text(x.at.formatted(f)).font(Theme.ui(12, last ? .bold : .medium)).foregroundStyle(last ? Theme.ink : Theme.muted).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore).accessibilityLabel(MonthDigest.name(x.at)).accessibilityValue(Format.short(x.sum))
            }
        }
        .frame(height: 160, alignment: .bottom)
    }

    private func cap(_ sum: Double, _ gone: Double) -> some View {
        let v = budget[kind], usual = past.dropLast().map(\.sum).filter { $0 > 0 }
        let mean = usual.isEmpty ? max(sum, 500) : usual.reduce(0, +) / Double(usual.count)
        let stops = PlanSlider.round(100, max(1000, (max(mean, sum) * 3 / 1000).rounded(.up) * 1000))
        let start = stops.min { abs($0 - mean) < abs($1 - mean) } ?? 1000
        let tempo = sum / gone
        return VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { v != nil }, set: { on in withAnimation(.smooth(duration: 0.3)) { budget[kind] = on ? start : nil } })) {
                Text(Tx("Ліміт на місяць", "Monthly limit", "Лимит на месяц")).font(Theme.ui(style: .body, .semibold))
            }
            .tint(Theme.accentText)
            if let v {
                HStack(alignment: .firstTextBaseline) {
                    Text(Digits.tight(Format.amount(v), size: 32, tracking: -1.2)).font(Theme.mono(32)).contentTransition(.numericText(value: v))
                    Spacer()
                    Text(v >= sum ? L("Лишилось \(Format.amount((v - sum).rounded()))").s : L("Понад на \(Format.amount((sum - v).rounded()))").s)
                        .font(Theme.ui(style: .subheadline, .bold)).foregroundStyle(v >= sum ? Theme.accentText : Theme.alert)
                }
                PlanSlider(value: Binding(get: { v }, set: { budget[kind] = $0 }), stops: stops, label: Tx("Ліміт на місяць", "Monthly limit", "Лимит на месяц"))
                if gone < 1, sum > 0 {
                    HStack {
                        Text(Tx("За цим темпом", "At this pace", "С таким темпом")).foregroundStyle(Theme.muted)
                        Spacer()
                        Text("≈ " + Format.amount((tempo / 10).rounded() * 10)).monospacedDigit().foregroundStyle(tempo > v ? Theme.alert : Theme.ink)
                    }
                    .font(Theme.ui(style: .subheadline, .semibold))
                }
            }
        }
        .padding(16).glass(12)
    }
}
