import SwiftUI

// Баланс у часі: лінія над нічним Римом. Ліворуч - що було, праворуч пунктиром - що буде.

/// Прогноз рахується на телефоні: заплановані платежі, те, що повторюється щомісяця (зарплата, оренда), і звичайні витрати за день.
@Observable @MainActor final class BalanceTrack {
    struct Point: Identifiable, Equatable { let day: Date; let sum: Double; let ahead: Bool; var id: Date { day } }
    struct Next: Identifiable {
        let day: Date, title: String, sum: Double, symbol: String
        /// Не заплановано, а помічено за минулими місяцями.
        let guess: Bool
        var id: String { "\(title)\(day.timeIntervalSince1970)" }
    }

    private(set) var past: [Point] = []
    private(set) var ahead: [Point] = []
    private(set) var next: [Next] = []
    private(set) var daily = 0.0
    private(set) var history: [API.Transaction] = []
    private(set) var ready = false
    private let cal = Calendar.current
    private static let own: Set<String> = ["savings", "deposit", "exchange", "card_topup", "credit"]

    func load(_ api: API) async {
        async let h = api.history()
        async let d = Due.load(api, days: 46)
        async let b = api.account()
        async let line = api.balanceHistory(days: 90)
        history = (try? await h) ?? []
        let today = cal.startOfDay(for: .now), from = cal.date(byAdding: .day, value: -89, to: today) ?? today
        if let now = try? await b.balance, history.count < 500 || (history.last?.date ?? .now) < from {
            // за днями телефона: сервер ріже добу за Гринвічем, і вечірня кава потрапляла в чужий день
            var by: [Date: Double] = [:]
            for t in history { by[cal.startOfDay(for: t.date), default: 0] += t.isIncome ? t.amount : -t.amount }
            var run = now, out: [Point] = []
            for i in 0..<90 {
                guard let at = cal.date(byAdding: .day, value: -i, to: today) else { continue }
                out.append(Point(day: at, sum: run, ahead: false)); run -= by[at] ?? 0
            }
            past = out.reversed()
        } else {
            past = ((try? await line) ?? []).compactMap { p in ServerDate.day(p.day).map { Point(day: cal.startOfDay(for: $0), sum: p.balance, ahead: false) } }
        }
        forecast(await d, today)
        ready = true
    }

    private func forecast(_ dues: [Due], _ today: Date) {
        guard let last = past.last else { return }
        let end = cal.date(byAdding: .day, value: 45, to: today) ?? today
        var out = dues.compactMap { d in d.amount.map { Next(day: cal.startOfDay(for: d.date), title: d.title, sum: $0, symbol: d.symbol, guess: false) } }
        let known = Set(dues.map(\.title)), recent = history.filter { $0.date > (cal.date(byAdding: .day, value: -110, to: today) ?? today) && !Self.own.contains($0.txType) }
        var habits: Set<String> = []
        for (key, list) in Dictionary(grouping: recent, by: { $0.direction + TransactionRow(tx: $0).title }) where list.count >= 2 && list.count <= 4 {
            let by = list.sorted { $0.date < $1.date }, sums = by.map(\.amount), title = TransactionRow(tx: by[0]).title
            let monthly = zip(by, by.dropFirst()).allSatisfy { a, b in (26...35).contains(cal.dateComponents([.day], from: cal.startOfDay(for: a.date), to: cal.startOfDay(for: b.date)).day ?? 0) }
            guard monthly, let hi = sums.max(), let lo = sums.min(), hi <= lo * 1.6, let t = by.last, !known.contains(title) else { continue }
            habits.insert(key)
            for k in 1...3 {
                guard let at = cal.date(byAdding: .month, value: k, to: cal.startOfDay(for: t.date)), at > today, at <= end else { continue }
                out.append(Next(day: at, title: title, sum: t.isIncome ? t.amount : -t.amount, symbol: t.isIncome ? "arrow.down" : "arrow.up", guess: true))
            }
        }
        // звичайний день: два місяці без повторів і без трьох найдорожчих днів
        let start = cal.date(byAdding: .day, value: -60, to: today) ?? today
        var by: [Date: Double] = [:]
        for t in recent where !t.isIncome && t.date >= start && !habits.contains(t.direction + TransactionRow(tx: t).title) { by[cal.startOfDay(for: t.date), default: 0] += t.amount }
        let age = cal.dateComponents([.day], from: history.last.map { max(cal.startOfDay(for: $0.date), start) } ?? today, to: today).day ?? 0
        daily = age >= 14 ? (by.values.sorted().dropLast(3).reduce(0, +) / Double(max(age - 3, 1))).rounded() : 0
        next = out.sorted { ($0.day, $0.title) < ($1.day, $1.title) }
        var run = last.sum
        ahead = (1...45).compactMap { i in
            guard let at = cal.date(byAdding: .day, value: i, to: today) else { return nil }
            run += planned(at).reduce(0) { $0 + $1.sum } - daily
            return Point(day: at, sum: run, ahead: true)
        }
    }

    func line(_ days: Int) -> [Point] { Array(past.suffix(days)) + ahead.prefix(days / 2) }
    func spent(_ day: Date) -> [API.Transaction] { history.filter { cal.isDate($0.date, inSameDayAs: day) } }
    func planned(_ day: Date) -> [Next] { next.filter { $0.day == day } }
}

struct BalanceView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var track = BalanceTrack()
    @State private var span = 90
    @State private var day: Date?
    @State private var opened: API.Transaction?

    private var points: [BalanceTrack.Point] { track.line(span) }
    private var today: BalanceTrack.Point? { track.past.last }
    private var picked: BalanceTrack.Point? { points.first { $0.day == day } ?? today }
    private var isToday: Bool { picked == today }

    var body: some View {
        VStack(spacing: 0) {
            night
            paper
        }
        .background(Theme.bg)
        .background(alignment: .top) { Theme.sky.frame(height: 200).ignoresSafeArea() }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: day)
        .sheet(item: $opened) { TransactionDetailView(tx: $0).preferredColorScheme(Look.sheet) }
        .task {
            await track.load(model.api)
            #if DEBUG
            if let n = ProcessInfo.processInfo.environment["KOPIYKA_DAY"].flatMap(Int.init), let t = today {
                day = Calendar.current.date(byAdding: .day, value: n, to: t.day)
            }
            #endif
        }
    }

    // MARK: Ніч

    private var night: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { dismiss() } label: { Image(systemName: "xmark").font(Theme.ui(17, .semibold)).foregroundStyle(.white).nightGlyph() }
                    .buttonStyle(PressScale()).accessibilityLabel(L("Закрити").s)
                Spacer()
                HStack(spacing: 2) {
                    ForEach([30, 90], id: \.self) { n in
                        Button { withAnimation(.smooth(duration: 0.45)) { span = n; if let d = day, !track.line(n).contains(where: { $0.day == d }) { day = nil } } } label: {
                            Text(n == 30 ? Tx("Місяць", "Month", "Месяц") : Tx("Квартал", "Quarter", "Квартал")).font(Theme.ui(15, .bold))
                                .foregroundStyle(span == n ? Theme.sky : .white.opacity(0.75)).padding(.horizontal, 14).frame(height: 38)
                                .background(span == n ? .white : .clear, in: .rect(cornerRadius: 8, style: .continuous)).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(span == n ? .isSelected : [])
                    }
                }
                .padding(3).background(.white.opacity(0.10), in: .rect(cornerRadius: 10, style: .continuous))
            }
            .padding(.top, 8)

            HStack(spacing: 8) {
                Text(caption).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(.white.opacity(0.72)).contentTransition(.numericText())
                if picked?.ahead == true {
                    Text(Tx("Прогноз", "Forecast", "Прогноз")).font(Theme.ui(13, .bold)).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 8).padding(.vertical, 3).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.accent.opacity(0.6), lineWidth: 1))
                }
            }
            .frame(minHeight: 26).padding(.top, 20)
            let known = picked?.sum ?? model.api.cached("accounts/main", as: API.Account.self)?.balance
            HeroAmount(value: known ?? 0, size: 52, unit: Theme.accent, ink: .white)
                .opacity(known == nil ? 0 : 1)
                .animation(.snappy(duration: 0.18), value: picked?.sum)

            BalanceChart(points: points, today: today, day: $day)
                .frame(maxHeight: .infinity).padding(.horizontal, -Theme.gutter).padding(.top, 10)
        }
        .padding(.horizontal, Theme.gutter)
        .containerRelativeFrame(.vertical) { h, _ in h * 0.56 }
        .background {
            Theme.sky.overlay(alignment: .bottom) {
                RomeNight(still: true).visualEffect { c, g in c.offset(y: g.size.width * 0.54 - 96) }
            }
            .clipped().ignoresSafeArea(edges: .top)
        }
    }

    private var caption: String {
        guard let p = picked, !isToday else { return Tx("Сьогодні", "Today", "Сегодня") }
        return p.day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Lang.current.locale)).capitalizedFirst
    }

    // MARK: Папір

    private var paper: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !track.ready {
                    ProgressView().frame(maxWidth: .infinity).padding(40)
                } else if isToday {
                    HStack(spacing: 10) {
                        if let hi = points.filter({ !$0.ahead }).max(by: { $0.sum < $1.sum }) { peak(Tx("Найбільше", "Highest", "Больше всего"), hi) }
                        if let lo = points.filter({ !$0.ahead }).min(by: { $0.sum < $1.sum }) { peak(Tx("Найменше", "Lowest", "Меньше всего"), lo) }
                    }
                    let list = usual(nil) + track.next.prefix(8)
                    if !list.isEmpty {
                        Text(Tx("Попереду", "Coming up", "Впереди")).font(Theme.ui(20, .bold)).tracking(-0.3).padding(.top, 6)
                        rows(list) { due($0) }
                    }
                } else if let p = picked {
                    HStack(alignment: .firstTextBaseline) {
                        Text(change(p)).font(Theme.mono(26, .bold)).tracking(-1).contentTransition(.numericText())
                        Spacer()
                        Button { withAnimation(.snappy) { day = nil } } label: {
                            Text(Tx("Сьогодні", "Today", "Сегодня")).font(Theme.ui(style: .subheadline, .bold)).foregroundStyle(Theme.accentText).frame(minHeight: 44).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    let txs = track.spent(p.day), plan = track.planned(p.day) + usual(p.day)
                    if p.ahead, !plan.isEmpty { rows(plan) { due($0) } }
                    else if !p.ahead, !txs.isEmpty {
                        rows(txs) { tx in Button { opened = tx } label: { ActivityRow(tx: tx).contentShape(.rect) }.buttonStyle(RowPress()) }
                    } else {
                        Text(p.ahead ? Tx("Нічого не заплановано", "Nothing planned", "Ничего не запланировано") : Tx("Без операцій", "No activity", "Без операций"))
                            .font(Theme.ui(style: .body, .medium)).foregroundStyle(Theme.muted).padding(.vertical, 10)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.gutter).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.ink)
        .background(Theme.bg)
        .environment(\.colorScheme, Look.sheet)
    }

    /// Зміна за день.
    private func change(_ p: BalanceTrack.Point) -> String {
        guard let i = points.firstIndex(of: p) else { return "" }
        let was = i > 0 ? points[i - 1].sum : p.sum, d = p.sum - was
        return (d > 0 ? "+" : d < 0 ? "−" : "") + Format.amount(abs(d))
    }

    private func peak(_ title: String, _ p: BalanceTrack.Point) -> some View {
        Button { withAnimation(.snappy) { day = p.day == today?.day ? nil : p.day } } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.muted)
                Text(Format.amount(p.sum)).font(Theme.mono(22, .bold)).tracking(-0.8).lineLimit(1).minimumScaleFactor(0.6)
                Text(p.day.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale))).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(14).glass(12).contentShape(.rect)
        }
        .buttonStyle(PressScale())
    }

    private func rows<T: Identifiable, R: View>(_ list: [T], @ViewBuilder _ row: @escaping (T) -> R) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, x in
                if i > 0 { Rule().padding(.leading, 68) }
                row(x)
            }
        }
        .glass(12)
    }

    /// Звичайні витрати рядком: щоб було видно, з чого складено прогноз.
    private func usual(_ day: Date?) -> [BalanceTrack.Next] {
        track.daily > 0 ? [.init(day: day ?? .distantPast, title: Tx("Щоденні витрати", "Everyday spending", "Ежедневные траты"), sum: -track.daily, symbol: "bag", guess: true)] : []
    }

    private func due(_ d: BalanceTrack.Next) -> some View {
        HStack(spacing: 14) {
            Image(systemName: d.symbol).font(Theme.ui(17, .semibold)).frame(width: 40, height: 40)
                .background(d.sum > 0 ? Theme.income.opacity(0.2) : Theme.accent.opacity(0.34), in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(d.title).font(Theme.ui(style: .body, .medium)).lineLimit(1)
                Text(d.day == .distantPast ? Tx("Щодня", "Every day", "Каждый день") : d.day.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale)))
                    .font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            Text((d.guess ? "≈ " : "") + (d.sum > 0 ? "+" : "−") + Format.amount(abs(d.sum))).font(Theme.ui(18, .semibold)).monospacedDigit().foregroundStyle(d.sum > 0 ? Theme.income : Theme.ink)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

/// Лінія балансу. Палець веде день, відпустили - день лишається.
private struct BalanceChart: View {
    let points: [BalanceTrack.Point]
    let today: BalanceTrack.Point?
    @Binding var day: Date?
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var drawn: CGFloat = 0

    var body: some View {
        GeometryReader { g in
            let pos = place(g.size), cut = points.lastIndex { !$0.ahead } ?? 0
            let at = points.firstIndex { $0.day == (day ?? today?.day) }
            ZStack(alignment: .topLeading) {
                if pos.count > 1 {
                    let past = Array(pos.prefix(cut + 1)), next = Array(pos.suffix(from: cut))
                    area(past, g.size.height).fill(LinearGradient(colors: [Theme.accent.opacity(0.30), Theme.accent.opacity(0)], startPoint: .top, endPoint: .bottom)).opacity(Double(drawn))
                    line(past).trim(from: 0, to: drawn).stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    line(next).stroke(.white.opacity(0.75), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [1, 7])).opacity(drawn > 0.98 ? 1 : 0)
                    if let at, pos.indices.contains(at) {
                        let p = pos[at], hot = points[at].ahead
                        Path { q in q.move(to: CGPoint(x: p.x, y: 0)); q.addLine(to: CGPoint(x: p.x, y: g.size.height)) }
                            .stroke(.white.opacity(day == nil ? 0 : 0.45), lineWidth: 1)
                        Circle().fill(hot ? .white : Theme.accent).overlay(Circle().strokeBorder(Theme.sky, lineWidth: 3.5)).frame(width: 21, height: 21).position(p).opacity(drawn > 0.98 ? 1 : 0)
                    }
                }
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in pick(v.location.x, g.size.width) })
        }
        .onChange(of: points.isEmpty, initial: true) { _, empty in
            guard !empty else { return }
            if reduce { drawn = 1 } else { withAnimation(.smooth(duration: 1.1)) { drawn = 1 } }
        }
        .accessibilityElement()
        .accessibilityLabel(Tx("Баланс", "Balance", "Баланс"))
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { d in
            guard let i = points.firstIndex(where: { $0.day == (day ?? today?.day) }) else { return }
            let j = min(max(i + (d == .increment ? 1 : -1), 0), points.count - 1)
            day = points[j].day
        }
    }

    private var spoken: String {
        guard let p = points.first(where: { $0.day == (day ?? today?.day) }) else { return "" }
        return p.day.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale)) + ", " + Format.money(p.sum)
    }

    private func pick(_ x: CGFloat, _ w: CGFloat) {
        guard points.count > 1 else { return }
        let i = Int((min(max(x / w, 0), 1) * CGFloat(points.count - 1)).rounded()), d = points[i].day
        let v = d == today?.day ? nil : d
        if v != day { day = v }
    }

    private func place(_ s: CGSize) -> [CGPoint] {
        guard points.count > 1 else { return [] }
        let hi = points.map(\.sum).max() ?? 1, lo = points.map(\.sum).min() ?? 0, range = max(hi - lo, max(abs(hi) * 0.02, 1))
        // місто внизу лишається видним: лінія живе у верхніх трьох чвертях
        let top: CGFloat = 16, low = s.height * 0.74
        return points.enumerated().map { i, p in
            CGPoint(x: s.width * CGFloat(i) / CGFloat(points.count - 1), y: low - (low - top) * CGFloat((p.sum - lo) / range))
        }
    }

    private func line(_ p: [CGPoint]) -> Path { Path { q in q.addLines(p) } }
    private func area(_ p: [CGPoint], _ h: CGFloat) -> Path {
        Path { q in
            guard let a = p.first, let b = p.last else { return }
            q.move(to: CGPoint(x: a.x, y: h * 0.96)); p.forEach { q.addLine(to: $0) }; q.addLine(to: CGPoint(x: b.x, y: h * 0.96)); q.closeSubpath()
        }
    }
}

/// Останні тридцять днів маленькою лінією біля номера рахунку: вхід у «Баланс».
struct BalanceSpark: View {
    let values: [Double]

    var body: some View {
        GeometryReader { g in
            let hi = values.max() ?? 1, lo = values.min() ?? 0, r = max(hi - lo, 1)
            let p = values.enumerated().map { i, v in CGPoint(x: 3 + (g.size.width - 8) * CGFloat(i) / CGFloat(max(values.count - 1, 1)), y: 4 + (g.size.height - 8) * CGFloat(1 - (v - lo) / r)) }
            Path { $0.addLines(p) }.stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            if let e = p.last { Circle().fill(Theme.accent).frame(width: 6, height: 6).position(e) }
        }
        .accessibilityHidden(true)
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
