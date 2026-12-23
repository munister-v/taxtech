import SwiftUI

// «Мій місяць»: гроші місяця історіями. Рахується на телефоні з історії операцій.

@MainActor struct MonthDigest {
    nonisolated struct Shop: Identifiable { let name: String; let sum: Double; let times: Int; var id: String { name } }
    nonisolated struct Kind: Identifiable { let type: String; let sum: Double; var id: String { type } }

    let start: Date
    let days: [Double]
    let out: Double, income: Double, before: Double, saved: Double
    let count: Int
    let shops: [Shop]
    let kinds: [Kind]
    let biggest: API.Transaction?

    var empty: Bool { count == 0 }

    /// Гроші, що лишилися своїми: відкладене на цілі й депозити.
    private static let own: Set<String> = ["savings", "deposit", "exchange", "card_topup"]

    init(_ all: [API.Transaction], month: Date) {
        let cal = Calendar.current
        let from = cal.date(from: cal.dateComponents([.year, .month], from: month)) ?? month
        let to = cal.date(byAdding: .month, value: 1, to: from) ?? month
        let past = cal.date(byAdding: .month, value: -1, to: from) ?? month
        let mine = all.filter { $0.date >= from && $0.date < to }
        let spent = mine.filter { !$0.isIncome && !Self.own.contains($0.txType) }
        start = from
        count = mine.count
        out = spent.reduce(0) { $0 + $1.amount }
        income = mine.filter(\.isIncome).reduce(0) { $0 + $1.amount }
        saved = mine.filter { !$0.isIncome && ["savings", "deposit"].contains($0.txType) }.reduce(0) { $0 + $1.amount }
        before = all.filter { $0.date >= past && $0.date < from && !$0.isIncome && !Self.own.contains($0.txType) }.reduce(0) { $0 + $1.amount }
        var d = Array(repeating: 0.0, count: cal.range(of: .day, in: .month, for: from)?.count ?? 30)
        for t in spent { d[cal.component(.day, from: t.date) - 1] += t.amount }
        days = d
        shops = Dictionary(grouping: spent.filter { $0.txType == "payment" }) { TransactionRow(tx: $0).title }
            .map { Shop(name: $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }, times: $0.value.count) }
            .sorted { ($0.times, $0.sum) > ($1.times, $1.sum) }
        kinds = Dictionary(grouping: spent, by: \.txType).map { Kind(type: $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }) }.sorted { $0.sum > $1.sum }
        biggest = spent.max { $0.amount < $1.amount }
    }

    var name: String { Self.name(start) }

    static func name(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Lang.current.locale
        f.dateFormat = "LLLL"
        return f.string(from: d).prefix(1).uppercased() + f.string(from: d).dropFirst()
    }

    var slip: Slip {
        var lines: [Slip.Line] = [.init(title: L("Операцій").s, value: "\(count)")]
        if let s = shops.first { lines.append(.init(title: Tx("Улюблене місце", "Favourite place", "Любимое место"), value: s.name)) }
        if let b = biggest { lines.append(.init(title: Tx("Найбільша витрата", "Biggest expense", "Самая большая трата"), value: Format.amount(b.amount))) }
        if income > 0 { lines.append(.init(title: Tx("Надійшло", "Came in", "Поступило"), value: Format.amount(income))) }
        if saved > 0 { lines.append(.init(title: L("Відкладено").s, value: Format.amount(saved))) }
        return Slip(title: name, sub: String(Calendar.current.component(.year, from: start)), symbol: "calendar", sign: "−", amount: out,
                    status: Tx("Підсумок", "Summary", "Итог"), lines: lines)
    }
}

struct MonthStory: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voice

    enum Page: Hashable { case cover, total, place, kinds, biggest, end }
    @State private var all: [API.Transaction]?
    @State private var month = Date.now
    @State private var at = 0
    @State private var fill = 0.0
    @State private var held = false
    @State private var pressed = Date.now

    private var digest: MonthDigest? { all.map { MonthDigest($0, month: month) } }
    private var months: [Date] {
        (0..<4).compactMap { Calendar.current.date(byAdding: .month, value: -$0, to: .now) }
            .filter { m in !(all.map { MonthDigest($0, month: m).empty } ?? true) }
    }

    private func pages(_ d: MonthDigest) -> [Page] {
        guard !d.empty else { return [.cover] }
        return [.cover, .total] + (d.shops.isEmpty ? [] : [.place]) + (d.kinds.count > 1 ? [.kinds] : []) + (d.biggest == nil ? [] : [.biggest]) + [.end]
    }

    var body: some View {
        ZStack {
            Theme.sky.ignoresSafeArea()
            if let d = digest {
                let list = pages(d), p = list[min(at, list.count - 1)]
                page(p, d).id("\(month.timeIntervalSince1970)\(p)")
                    .transition(reduce ? .opacity : .asymmetric(insertion: .move(edge: .trailing), removal: .opacity))
                    .zIndex(Double(at))
                if p != .end { touch(list.count) }
                VStack { top(list, on: p == .total || p == .end || p == .place ? Theme.ink : .white); Spacer() }.zIndex(100)
            } else { ProgressView().tint(.white) }
        }
        .statusBarHidden()
        .task { await load() }
        .task(id: "\(at)-\(held)-\(month.timeIntervalSince1970)-\(all == nil)") { await run() }
        .sensoryFeedback(.selection, trigger: at)
    }

    private func load() async {
        all = model.api.cached("transactions/history")
        if let v = try? await model.api.history() { all = v } else if all == nil { all = [] }
        // на початку місяця розповідати ще нема чого: показуємо минулий
        if let all, MonthDigest(all, month: .now).count < 3, let m = months.first(where: { MonthDigest(all, month: $0).count >= 3 }) { month = m }
        #if DEBUG
        if let n = ProcessInfo.processInfo.environment["KOPIYKA_STORY"].flatMap(Int.init) { at = n; held = true }
        #endif
    }

    /// Смужка заповнюється, далі наступна сторінка. Палець на екрані зупиняє.
    private func run() async {
        guard let d = digest, !held, !voice, !reduce else { return }
        let n = pages(d).count
        guard at < n - 1 else { fill = 1; return }
        let step = 0.05, whole = 5.5
        while fill < 1 {
            try? await Task.sleep(for: .seconds(step))
            if Task.isCancelled { return }
            fill += step / whole
        }
        go(1, n)
    }

    private func go(_ by: Int, _ n: Int) {
        let next = at + by
        guard next >= 0 else { fill = 0; return }
        guard next < n else { return }
        fill = 0
        withAnimation(reduce ? .easeOut(duration: 0.15) : .smooth(duration: 0.4)) { at = next }
    }

    private func touch(_ n: Int) -> some View {
        GeometryReader { g in
            Color.clear.contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !held { held = true; pressed = .now } }
                    .onEnded { v in
                        held = false
                        if v.translation.height > 90 { dismiss(); return }
                        if v.translation.width < -50 { go(1, n) } else if v.translation.width > 50 { go(-1, n) }
                        else if Date.now.timeIntervalSince(pressed) < 0.3 { go(v.location.x < g.size.width * 0.32 ? -1 : 1, n) }
                    })
        }
        .ignoresSafeArea()
        .zIndex(90)
        .accessibilityElement()
        .accessibilityLabel(Tx("Далі", "Next", "Дальше"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { go(1, n) }
    }

    private func top(_ list: [Page], on ink: Color) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(list.indices, id: \.self) { i in
                    Capsule().fill(ink.opacity(0.25)).frame(height: 3)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in Capsule().fill(ink).frame(width: g.size.width * (i < at ? 1 : i == at ? (reduce || voice ? 1 : fill) : 0)) }
                        }
                }
            }
            HStack {
                Menu {
                    ForEach(months, id: \.self) { m in Button(MonthDigest.name(m)) { fill = 0; at = 0; month = m } }
                } label: {
                    HStack(spacing: 5) {
                        Text(digest?.name ?? "").font(Theme.ui(17, .bold))
                        if months.count > 1 { Image(systemName: "chevron.down").font(Theme.ui(12, .bold)) }
                    }
                    .frame(minHeight: 44).contentShape(.rect)
                }
                .disabled(months.count < 2)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").font(Theme.ui(18, .bold)).frame(width: 44, height: 44).contentShape(.rect) }
                    .accessibilityLabel(L("Закрити").s)
            }
            .foregroundStyle(ink)
        }
        .padding(.horizontal, 16).padding(.top, 10)
    }

    @ViewBuilder private func page(_ p: Page, _ d: MonthDigest) -> some View {
        switch p {
        case .cover: StoryCover(d: d)
        case .total: StoryTotal(d: d)
        case .place: StoryPlace(d: d)
        case .kinds: StoryKinds(d: d)
        case .biggest: StoryBiggest(d: d)
        case .end:
            LupoReceipt(slip: d.slip) { dismiss() }
                .padding(.top, 60)
                .background { Theme.accent.ignoresSafeArea() }
        }
    }
}

/// Появи на сторінці: знизу вгору, одна за одною.
private struct Step: ViewModifier {
    let i: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false
    func body(content: Content) -> some View {
        content.opacity(on ? 1 : 0).offset(y: on || reduce ? 0 : 34)
            .onAppear { withAnimation(.smooth(duration: 0.6).delay(0.18 + Double(i) * 0.14)) { on = true } }
    }
}

private extension View {
    func step(_ i: Int) -> some View { modifier(Step(i: i)) }
}

/// Число, що набігає від нуля.
private struct RollingAmount: View, @preconcurrency Animatable {
    var value: Double
    var size: CGFloat
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View {
        Text(Digits.tight(Format.amount(value.rounded()), size: size, tracking: -size * 0.04)).font(Theme.mono(size)).lineLimit(1).minimumScaleFactor(0.4)
    }
}

private struct StoryCover: View {
    let d: MonthDigest
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                Theme.sky
                RomeNight().frame(width: g.size.height * 0.72, height: g.size.height * 0.72).frame(width: g.size.width).clipped()
                LinearGradient(colors: [Theme.sky, Theme.sky.opacity(0)], startPoint: .top, endPoint: .center).frame(height: g.size.height * 0.72)
                LinearGradient(colors: [Theme.night.opacity(0), Theme.night], startPoint: .top, endPoint: .bottom).frame(height: 180)
                LupoView(pose: .coin, dusk: true).frame(width: g.size.width * 0.98, height: g.size.width * 0.98).offset(y: g.size.width * 0.14).step(2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(d.name).font(Theme.ui(72, .bold)).tracking(-3).lineLimit(1).minimumScaleFactor(0.4).step(0)
                    Text(d.empty ? L("Операцій ще немає").s : L("\(d.count) операцій").s).font(Theme.ui(22, .semibold)).foregroundStyle(Theme.accent).step(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 24).padding(.top, 150)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .ignoresSafeArea()
    }
}

private struct StoryTotal: View {
    let d: MonthDigest
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false

    var body: some View {
        let top = max(d.days.max() ?? 1, 1), best = d.days.firstIndex(of: d.days.max() ?? 0) ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text(Tx("Витрачено", "Spent", "Потрачено")).font(Theme.ui(28, .bold)).step(0)
            RollingAmount(value: on ? d.out : 0, size: 84).step(1)
            Text("TAX").font(Theme.ui(24, .bold)).tracking(2).step(1)
            if d.before > 0 {
                let k = (d.out - d.before) / d.before * 100
                Text(L("\(k >= 0 ? "+" : "−")\(Int(abs(k).rounded()))% до минулого").s).font(Theme.ui(20, .semibold)).padding(.top, 14).step(2)
            }
            Spacer(minLength: 20)
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(d.days.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3).fill(i == best ? Theme.ink : Theme.ink.opacity(d.days[i] > 0 ? 0.45 : 0.14))
                        .frame(height: max(5, 230 * (on ? d.days[i] / top : 0))).frame(maxWidth: .infinity)
                        .animation(reduce ? nil : .spring(response: 0.6, dampingFraction: 0.75).delay(0.3 + Double(i) * 0.02), value: on)
                }
            }
            .frame(height: 230, alignment: .bottom)
            HStack {
                Text("\(best + 1) \(Self.month(d.start))").font(Theme.ui(18, .bold))
                Spacer()
                Text(Format.short(d.days.max() ?? 0)).font(Theme.mono(18, .bold))
            }
            .padding(.top, 14).step(3)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 24).padding(.top, 118).padding(.bottom, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.accent.ignoresSafeArea())
        .onAppear { withAnimation(reduce ? nil : .easeOut(duration: 1.4).delay(0.3)) { on = true } }
    }

    static func month(_ d: Date) -> String {
        // «17 грудня»: родовий відмінок дає повна дата
        let s = d.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale))
        return s.filter { !$0.isNumber }.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
    }
}

private struct StoryPlace: View {
    let d: MonthDigest
    var body: some View {
        let s = d.shops[0]
        VStack(alignment: .leading, spacing: 0) {
            Text(Tx("Улюблене місце", "Favourite place", "Любимое место")).font(Theme.ui(28, .bold)).step(0)
            Spacer()
            SlipBadge(initials: Slip.initials(s.name), symbol: "bag.fill", size: 168, tint: Theme.accent).step(1)
            Text(s.name).font(Theme.ui(46, .bold)).tracking(-1.4).lineLimit(3).minimumScaleFactor(0.5).padding(.top, 26).step(2)
            HStack(spacing: 24) {
                figure("\(s.times)", Tx("разів", "times", "раз"))
                figure(Format.amount(s.sum), "TAX")
            }
            .padding(.top, 14).step(3)
            Spacer()
            VStack(spacing: 0) {
                ForEach(d.shops.dropFirst().prefix(3)) { x in
                    Rule()
                    HStack { Text(x.name).font(Theme.ui(18, .semibold)).lineLimit(1); Spacer(); Text("× \(x.times)").font(Theme.mono(17)).foregroundStyle(Theme.muted) }.padding(.vertical, 13)
                }
            }
            .step(4)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 24).padding(.top, 118).padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.bg.ignoresSafeArea())
    }

    private func figure(_ v: String, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) { Text(v).font(Theme.mono(30)); Text(t).font(Theme.ui(18, .semibold)).foregroundStyle(Theme.accentText) }
    }
}

private struct StoryKinds: View {
    let d: MonthDigest
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false

    var body: some View {
        let list = Array(d.kinds.prefix(5)), top = max(list.first?.sum ?? 1, 1)
        VStack(alignment: .leading, spacing: 0) {
            Text(Tx("Куди пішло", "Where it went", "Куда ушло")).font(Theme.ui(28, .bold)).step(0)
            Spacer(minLength: 30)
            VStack(alignment: .leading, spacing: 24) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, k in
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(BankText.type(k.type)).font(Theme.ui(i == 0 ? 30 : 21, .bold))
                            Spacer()
                            Text(Format.amount(k.sum)).font(Theme.mono(i == 0 ? 26 : 19))
                        }
                        GeometryReader { g in
                            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(i == 0 ? Theme.accent : .white.opacity(0.32))
                                .frame(width: max(8, g.size.width * (on ? k.sum / top : 0)))
                                .animation(reduce ? nil : .spring(response: 0.7, dampingFraction: 0.85).delay(0.35 + Double(i) * 0.12), value: on)
                        }
                        .frame(height: i == 0 ? 26 : 14)
                    }
                    .step(i + 1)
                }
            }
            Spacer(minLength: 30)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24).padding(.top, 118).padding(.bottom, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.bar.ignoresSafeArea())
        .onAppear { on = true }
    }
}

private struct StoryBiggest: View {
    let d: MonthDigest
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                Theme.sky
                RomeNight().frame(width: g.size.height * 0.62, height: g.size.height * 0.62).frame(width: g.size.width, alignment: .leading).clipped()
                LinearGradient(colors: [Theme.sky, Theme.sky.opacity(0)], startPoint: .top, endPoint: .center).frame(height: g.size.height * 0.62)
                if let b = d.biggest {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Tx("Найбільша витрата", "Biggest expense", "Самая большая трата")).font(Theme.ui(28, .bold)).step(0)
                        RollingAmount(value: on ? b.amount : 0, size: 84).foregroundStyle(Theme.accent).padding(.top, 8).step(1)
                        Text(TransactionRow(tx: b).title).font(Theme.ui(30, .bold)).lineLimit(2).padding(.top, 8).step(2)
                        Text(b.date.formatted(.dateTime.day().month(.wide).weekday(.wide).locale(Lang.current.locale))).font(Theme.ui(19, .semibold)).foregroundStyle(.white.opacity(0.7)).padding(.top, 4).step(3)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24).padding(.top, 170)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(reduce ? nil : .easeOut(duration: 1.2).delay(0.4)) { on = true } }
    }
}
