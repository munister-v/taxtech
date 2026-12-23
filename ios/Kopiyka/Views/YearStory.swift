import SwiftUI

// «Мій рік»: те саме, що місяць, але з висоти. Рахується на телефоні з історії операцій.

@MainActor struct YearDigest {
    let year: Int
    let months: [Double]
    let week: [Double]
    let total: Double, income: Double, saved: Double
    let count: Int
    let kinds: [(name: String, sum: Double)]
    let shops: [MonthDigest.Shop]
    let biggest: API.Transaction?
    let friend: (name: String, sum: Double, times: Int)?
    /// Історичні райони Рима, де платили.
    let rioni: [String]

    /// У січні новий рік ще порожній: розповідаємо про минулий.
    static var at: Date {
        let cal = Calendar.current
        return cal.component(.month, from: .now) == 1 ? cal.date(byAdding: .month, value: -1, to: .now) ?? .now : .now
    }
    static var title: String { String(Calendar.current.component(.year, from: at)) }
    /// Грудень і січень: на головній з'являється картка.
    static var season: Bool { [12, 1].contains(Calendar.current.component(.month, from: .now)) }

    init(_ all: [API.Transaction], people: [Person], places: [Rome.Place], account: String) {
        let cal = Calendar.current
        let y = cal.component(.year, from: Self.at)
        year = y
        let mine = all.filter { cal.component(.year, from: $0.date) == y }
        let spend = SpendMonth(all, .year, Self.at), spent = spend.parts.flatMap(\.list)
        var m = Array(repeating: 0.0, count: 12), w = Array(repeating: 0.0, count: 7)
        for t in spent {
            m[cal.component(.month, from: t.date) - 1] += t.amount
            w[(cal.component(.weekday, from: t.date) + 5) % 7] += t.amount
        }
        months = m; week = w
        total = spend.total
        count = mine.count
        income = mine.filter(\.isIncome).reduce(0) { $0 + $1.amount }
        saved = mine.filter { !$0.isIncome && ["savings", "deposit"].contains($0.txType) }.reduce(0) { $0 + $1.amount }
        kinds = spend.parts.prefix(5).map { ($0.kind.title, $0.sum) }
        shops = Dictionary(grouping: spent.filter { ["payment", "card_payment", "purchase"].contains($0.txType) }) { TransactionRow(tx: $0).title }
            .map { .init(name: $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }, times: $0.value.count) }
            .sorted { ($0.times, $0.sum) > ($1.times, $1.sum) }
        biggest = spent.max { $0.amount < $1.amount }
        let names = Dictionary(people.map { ($0.account, $0.name) }, uniquingKeysWith: { a, _ in a })
        friend = Dictionary(grouping: mine.filter { !$0.isIncome && $0.txType == "transfer" && names[$0.relatedAccount ?? ""] != nil }) { $0.relatedAccount ?? "" }
            .map { (name: names[$0.key] ?? $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }, times: $0.value.count) }
            .max { ($0.times, $0.sum) < ($1.times, $1.sum) }
        let paid = Rioni.paid(places, mine, account)
        let seen = Set(paid.keys.compactMap { places.indices.contains($0) ? places[$0].rione : nil })
        rioni = Rioni.all.map(\.name).filter(seen.contains)
    }

    var slip: Slip {
        var lines: [Slip.Line] = [.init(title: L("Операцій").s, value: "\(count)")]
        if let s = shops.first { lines.append(.init(title: Tx("Улюблене місце", "Favourite place", "Любимое место"), value: s.name)) }
        if !rioni.isEmpty { lines.append(.init(title: Tx("Районів Рима", "Districts of Rome", "Районов Рима"), value: "\(rioni.count) / \(Rioni.all.count)")) }
        if income > 0 { lines.append(.init(title: Tx("Надійшло", "Came in", "Поступило"), value: Format.amount(income))) }
        if saved > 0 { lines.append(.init(title: L("Відкладено").s, value: Format.amount(saved))) }
        return Slip(title: String(year), sub: Tx("Мій рік", "My year", "Мой год"), symbol: "sparkles", sign: "−", amount: total, status: Tx("Підсумок", "Summary", "Итог"), lines: lines)
    }
}

struct YearStory: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Назад до місяців; nil - відкрито окремо.
    var back: (() -> Void)?

    enum Page: Hashable { case cover, months, kinds, place, week, rome, friend, biggest, end }
    @State private var digest: YearDigest?

    private func pages(_ d: YearDigest) -> [Page] {
        guard d.total > 0 else { return [.cover] }
        return [.cover, .months] + (d.kinds.count > 1 ? [.kinds] : []) + (d.shops.isEmpty ? [] : [.place]) + [.week]
            + (d.rioni.isEmpty ? [] : [.rome]) + (d.friend == nil ? [] : [.friend]) + (d.biggest == nil ? [] : [.biggest]) + [.end]
    }

    var body: some View {
        ZStack {
            Theme.sky.ignoresSafeArea()
            if let d = digest {
                StoryStage(pages: pages(d), key: "year", dark: { [.cover, .kinds, .rome, .biggest].contains($0) }, last: .end) { page($0, d) } title: {
                    if let back {
                        Button { back() } label: { HStack(spacing: 5) { Image(systemName: "chevron.left").font(Theme.ui(13, .bold)); Text(String(d.year)).font(Theme.ui(17, .bold)) }.frame(minHeight: 44).contentShape(.rect) }
                    } else { Text(String(d.year)).font(Theme.ui(17, .bold)).frame(minHeight: 44) }
                }
            } else { ProgressView().tint(.white) }
        }
        .task {
            await Spend.warm()
            async let p = Person.load(model.api)
            async let book = Rome.book.value
            var all: [API.Transaction] = model.api.cached("transactions/history") ?? []
            if let v = try? await model.api.history() { all = v }
            digest = YearDigest(all, people: await p, places: await book.places, account: await model.api.number())
        }
    }

    @ViewBuilder private func page(_ p: Page, _ d: YearDigest) -> some View {
        switch p {
        case .cover: StoryCover(title: String(d.year), sub: d.count == 0 ? L("Операцій ще немає").s : L("\(d.count) операцій").s)
        case .months: YearMonths(d: d)
        case .kinds: StoryKinds(rows: d.kinds)
        case .place: StoryPlace(shops: d.shops)
        case .week: YearWeek(week: d.week)
        case .rome: YearRome(rioni: d.rioni)
        case .friend: if let f = d.friend { YearFriend(f: f) }
        case .biggest: StoryBiggest(biggest: d.biggest)
        case .end: LupoReceipt(slip: d.slip) { dismiss() }.padding(.top, 60).background { Theme.accent.ignoresSafeArea() }
        }
    }
}

private struct StoryPage: ViewModifier {
    let fill: Color, ink: Color
    func body(content: Content) -> some View {
        content.foregroundStyle(ink).padding(.horizontal, 24).padding(.top, 118).padding(.bottom, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(fill.ignoresSafeArea())
    }
}

/// Дванадцять стовпчиків, найвищий - темний.
private struct YearMonths: View {
    let d: YearDigest
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false

    var body: some View {
        let top = max(d.months.max() ?? 1, 1), best = d.months.firstIndex(of: d.months.max() ?? 0) ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text(Tx("Витрачено", "Spent", "Потрачено")).font(Theme.ui(28, .bold)).step(0)
            RollingAmount(value: on ? d.total : 0, size: 84).step(1)
            Text("TAX").font(Theme.ui(24, .bold)).tracking(2).step(1)
            Spacer(minLength: 20)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(0..<12, id: \.self) { i in
                    VStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.ink.opacity(i == best ? 1 : d.months[i] > 0 ? 0.42 : 0.12))
                            .frame(height: max(6, 260 * (on ? d.months[i] / top : 0)))
                            .animation(reduce ? nil : .spring(response: 0.6, dampingFraction: 0.72).delay(0.3 + Double(i) * 0.05), value: on)
                        Text(Self.letter(i)).font(Theme.ui(14, i == best ? .bold : .semibold)).opacity(i == best ? 1 : 0.55)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 292, alignment: .bottom)
            HStack {
                Text(Self.name(best)).font(Theme.ui(20, .bold))
                Spacer()
                Text(Digits.tight(Format.amount(d.months[best].rounded()), size: 22, tracking: -0.9)).font(Theme.mono(22, .bold))
            }
            .padding(.top, 18).step(3)
        }
        .modifier(StoryPage(fill: Theme.accent, ink: Theme.ink))
        .onAppear { withAnimation(reduce ? nil : .easeOut(duration: 1.6).delay(0.3)) { on = true } }
    }

    private static func symbols(_ very: Bool) -> [String] {
        var c = Calendar(identifier: .gregorian); c.locale = Lang.current.locale
        return very ? c.veryShortStandaloneMonthSymbols : c.standaloneMonthSymbols
    }
    static func letter(_ i: Int) -> String { symbols(true)[i].uppercased() }
    static func name(_ i: Int) -> String { symbols(false)[i].capitalizedFirst }
}

/// Сім стовпчиків монет: який день тижня найдорожчий.
private struct YearWeek: View {
    let week: [Double]
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false

    var body: some View {
        let top = max(week.max() ?? 1, 1), best = week.firstIndex(of: week.max() ?? 0) ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text(Tx("Найдорожчий день", "Your priciest day", "Самый дорогой день")).font(Theme.ui(28, .bold)).step(0)
            Text(names(false)[best].capitalizedFirst).font(Theme.ui(58, .bold)).tracking(-2).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 6).step(1)
            Spacer(minLength: 20)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<7, id: \.self) { i in
                    let n = max(1, Int((week[i] / top * 14).rounded()))
                    VStack(spacing: 12) {
                        VStack(spacing: -16) {
                            ForEach((0..<n).reversed(), id: \.self) { k in
                                coin(i == best)
                                    .offset(y: on || reduce ? 0 : -520).opacity(on || reduce ? 1 : 0)
                                    .animation(reduce ? nil : .spring(response: 0.42, dampingFraction: 0.74).delay(0.35 + Double(k) * 0.05 + Double(i) * 0.04), value: on)
                                    .zIndex(Double(k))
                            }
                        }
                        Text(names(true)[i]).font(Theme.ui(15, i == best ? .bold : .semibold)).foregroundStyle(i == best ? Theme.ink : Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .modifier(StoryPage(fill: Theme.bg, ink: Theme.ink))
        .onAppear { on = true }
    }

    /// Монета, покладена плазом: торець і верх.
    private func coin(_ lime: Bool) -> some View {
        let face = lime ? Theme.accent : Theme.pale
        return ZStack {
            Ellipse().fill(Theme.moss).frame(height: 24).offset(y: 5)
            Ellipse().fill(face).frame(height: 24)
            Ellipse().strokeBorder(Theme.onAccent.opacity(0.25), lineWidth: 1).frame(height: 24)
        }
        .frame(height: 34)
    }

    private func names(_ short: Bool) -> [String] {
        var c = Calendar(identifier: .gregorian); c.locale = Lang.current.locale
        let s = short ? c.shortStandaloneWeekdaySymbols : c.standaloneWeekdaySymbols
        return Array(s[1...]) + [s[0]]
    }
}

/// Паспорт: райони, де заплачено, загоряються один за одним.
private struct YearRome: View {
    let rioni: [String]
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false

    var body: some View {
        GeometryReader { g in page(short: g.size.height < 700).frame(width: g.size.width, height: g.size.height) }
            .onAppear { on = true }
    }

    private func page(short: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Tx("Рим", "Rome", "Рим")).font(Theme.ui(28, .bold)).step(0)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(rioni.count)").font(Theme.mono(short ? 68 : 96)).tracking(short ? -3 : -4).foregroundStyle(Theme.accent)
                Text(L("з \(Rioni.all.count) районів").s).font(Theme.ui(22, .semibold)).foregroundStyle(.white.opacity(0.8))
            }
            .step(1)
            Spacer(minLength: short ? 6 : 16)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 7) {
                ForEach(Array(Rioni.all.enumerated()), id: \.element.name) { i, r in
                    let yes = rioni.contains(r.name)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.no).font(Theme.ui(short ? 15 : 19, .bold))
                        Text(r.name).font(Theme.ui(12, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(yes ? Theme.onAccent : .white.opacity(0.42))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, short ? 3 : 7)
                    .background { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(yes ? Theme.accent : .white.opacity(0.07)) }
                    .scaleEffect(yes && !on && !reduce ? 0.6 : 1).opacity(yes && !on ? 0 : 1)
                    .animation(reduce ? nil : .spring(response: 0.4, dampingFraction: 0.62).delay(0.4 + Double(i) * 0.05), value: on)
                }
            }
        }
        .modifier(StoryPage(fill: Theme.bar, ink: .white))
    }
}

private struct YearFriend: View {
    let f: (name: String, sum: Double, times: Int)
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Tx("Найчастіше надсилали", "You sent most often to", "Чаще всего отправляли")).font(Theme.ui(28, .bold)).step(0)
            Spacer()
            SlipBadge(initials: Slip.initials(f.name), symbol: "person.fill", size: 168, tint: Theme.accent).step(1)
            Text(f.name).font(Theme.ui(46, .bold)).tracking(-1.4).lineLimit(2).minimumScaleFactor(0.5).padding(.top, 26).step(2)
            HStack(spacing: 24) {
                HStack(alignment: .firstTextBaseline, spacing: 6) { Text("\(f.times)").font(Theme.mono(30)); Text(Tx("разів", "times", "раз")).font(Theme.ui(18, .semibold)).foregroundStyle(Theme.accentText) }
                HStack(alignment: .firstTextBaseline, spacing: 6) { Text(Digits.tight(Format.amount(f.sum), size: 30, tracking: -1.2)).font(Theme.mono(30)); Text("TAX").font(Theme.ui(18, .semibold)).foregroundStyle(Theme.accentText) }
            }
            .padding(.top, 14).step(3)
            Spacer()
        }
        .modifier(StoryPage(fill: Theme.bg, ink: Theme.ink))
    }
}
