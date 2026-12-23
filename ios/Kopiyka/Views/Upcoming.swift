import SwiftUI
import UserNotifications

// Календар платежів: регулярні, кредити, депозити, цілі й податкові строки в одному місці, і скільки лишиться.

struct Due: Identifiable, Hashable {
    enum Kind: String { case recurring, credit, deposit, goal, tax }
    let kind: Kind
    let date: Date
    let title: String
    /// Від'ємна - спишуть, додатна - прийде, nil - лише строк.
    let amount: Double?
    var id: String { "\(kind.rawValue)\(title)\(date.timeIntervalSince1970)" }

    var symbol: String {
        switch kind {
        case .recurring: "arrow.triangle.2.circlepath"
        case .credit: "percent"
        case .deposit: "lock.open"
        case .goal: "target"
        case .tax: "building.columns"
        }
    }

    var sub: String {
        switch kind {
        case .recurring: Tx("Регулярний платіж", "Recurring payment", "Регулярный платёж")
        case .credit: Tx("Платіж за кредитом", "Loan payment", "Платёж по кредиту")
        case .deposit: Tx("Депозит закінчується", "Deposit matures", "Депозит заканчивается")
        case .goal: Tx("Строк цілі", "Goal deadline", "Срок цели")
        case .tax: L("Податки").s
        }
    }

    static func load(_ api: API, days: Int = 92) async -> [Due] {
        async let r = api.recurring()
        async let c = api.credits()
        async let d = api.deposits()
        async let g = api.goals()
        let cal = Calendar.current, today = cal.startOfDay(for: .now)
        let end = cal.date(byAdding: .day, value: days, to: today) ?? today
        func ok(_ x: Date) -> Bool { x >= today && x <= end }
        var out: [Due] = []
        for x in (try? await r) ?? [] where x.isActive != 0 {
            guard let first = x.nextRunDate.flatMap(BankText.day) else { continue }
            let step: (Calendar.Component, Int) = switch x.frequency {
            case "daily": (.day, 1)
            case "weekly": (.day, 7)
            case "biweekly": (.day, 14)
            case "quarterly": (.month, 3)
            default: (.month, 1)
            }
            for k in 0..<100 {
                guard let at = cal.date(byAdding: step.0, value: step.1 * k, to: first), at <= end else { break }
                if ok(at) { out.append(Due(kind: .recurring, date: at, title: x.title, amount: -x.amount)) }
            }
        }
        for x in (try? await c) ?? [] where x.isActive {
            guard let first = x.nextPaymentDate.flatMap(BankText.day) else { continue }
            var left = x.balanceRemaining
            for k in 0..<4 where left > 0 {
                guard let at = cal.date(byAdding: .month, value: k, to: first) else { break }
                if ok(at) { out.append(Due(kind: .credit, date: at, title: x.description.flatMap { $0.isEmpty ? nil : $0 } ?? L("Кредит").s, amount: -min(x.monthlyPayment, left))) }
                left -= x.monthlyPayment
            }
        }
        for x in (try? await d) ?? [] where x.isActive {
            if let at = x.maturityDate.flatMap(BankText.day), ok(at) {
                out.append(Due(kind: .deposit, date: at, title: x.description.flatMap { $0.isEmpty ? nil : $0 } ?? L("Депозит").s, amount: x.autoRenew == true ? nil : x.amount + x.interestEarned))
            }
        }
        for x in (try? await g) ?? [] where x.status == "active" {
            if let at = x.deadline.flatMap(BankText.day), ok(at) { out.append(Due(kind: .goal, date: at, title: x.title, amount: nil)) }
        }
        for x in TaxDeadline.upcoming(group: nil) where ok(x.date) { out.append(Due(kind: .tax, date: x.date, title: x.title, amount: nil)) }
        return out.sorted { ($0.date, $0.title) < ($1.date, $1.title) }
    }
}

/// Нагадування за день до платежу. Планує сам телефон, сервер про них не знає.
@MainActor enum Reminders {
    private static let key = "due.remind", prefix = "due."
    static var on: Bool { UserDefaults.standard.bool(forKey: key) }

    /// Повертає, чи вийшло: iPhone міг не дозволити сповіщення.
    static func turn(_ v: Bool, _ list: [Due]) async -> Bool {
        if v, (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) != true { return false }
        UserDefaults.standard.set(v, forKey: key)
        if v { await plan(list) } else { await clear() }
        return true
    }

    static func refresh(_ api: API) async {
        // без мережі старий план кращий за порожній
        guard on, (try? await api.recurring()) != nil else { return }
        await plan(await Due.load(api, days: 45))
    }

    static func clear() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) })
    }

    static func plan(_ list: [Due]) async {
        guard on else { return }
        await clear()
        let cal = Calendar.current, quiet = UserDefaults.standard.bool(forKey: "balanceHidden")
        let days = Dictionary(grouping: list) { cal.startOfDay(for: $0.date) }.sorted { $0.key < $1.key }.prefix(40)
        for (day, items) in days {
            guard let eve = cal.date(byAdding: .day, value: -1, to: day), let at = cal.date(bySettingHour: 10, minute: 0, second: 0, of: eve), at > .now else { continue }
            let c = UNMutableNotificationContent()
            c.title = L("Завтра: \(items.prefix(3).map { Translator.server($0.title) }.joined(separator: ", "))").s
            let sum = items.reduce(0) { $0 + ($1.amount ?? 0) }
            c.body = sum == 0 || quiet ? items[0].sub : (sum > 0 ? "+" : "−") + Format.amount(abs(sum)) + " TAX"
            c.sound = .default
            c.userInfo = ["route": AppRoute.upcoming.rawValue]
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: prefix + BankText.isoDay(day), content: c,
                trigger: UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: at), repeats: false)))
        }
    }
}

struct UpcomingView: View {
    @Environment(AppModel.self) private var model
    @State private var items: [Due]?
    @State private var balance = 0.0
    @State private var month = Date.now
    @State private var day: Date?
    @State private var remind = Reminders.on
    @State private var refused = false

    private let cal: Calendar = { var c = Calendar.current; c.firstWeekday = 2; return c }()
    private var start: Date { cal.date(from: cal.dateComponents([.year, .month], from: month)) ?? month }
    private var inMonth: [Due] { (items ?? []).filter { cal.isDate($0.date, equalTo: month, toGranularity: .month) } }
    private var shown: [Due] { day.map { d in inMonth.filter { cal.isDate($0.date, inSameDayAs: d) } } ?? inMonth }
    private var end: Date { cal.date(byAdding: DateComponents(month: 1, day: -1), to: start) ?? month }
    /// Баланс на кінець вибраного місяця, якщо пройде все заплановане.
    private var after: Double { balance + (items ?? []).filter { $0.date <= end }.reduce(0) { $0 + ($1.amount ?? 0) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HeroPanel(olive: true) {
                    HeroCaption(L("Залишиться на \(end.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale)))").s)
                    BigAmount(value: after, size: 42).padding(.top, 4)
                    Rectangle().fill(.white.opacity(0.16)).frame(height: 1).padding(.vertical, 14)
                    HStack(spacing: 0) {
                        Stat(value: Self.signed(inMonth.reduce(0) { $0 + min($1.amount ?? 0, 0) }), label: Tx("Спишеться", "Going out", "Спишется"))
                        Stat(value: Self.signed(inMonth.reduce(0) { $0 + max($1.amount ?? 0, 0) }), label: Tx("Надійде", "Coming in", "Поступит"))
                    }
                }
                calendar
                if items == nil {
                    ProgressView().padding(30)
                } else if shown.isEmpty {
                    Text(Tx("Нічого не заплановано", "Nothing planned", "Ничего не запланировано")).font(Theme.ui(style: .body, .semibold)).foregroundStyle(Theme.muted).padding(26)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { i, d in
                            if i > 0 { Rule() }
                            row(d)
                        }
                    }
                    .glass(12)
                }
                if items != nil {
                    Toggle(isOn: Binding(get: { remind }, set: { v in
                        remind = v
                        Task { if !(await Reminders.turn(v, items ?? [])) { remind = false; refused = true } }
                    })) { Label(Tx("Нагадувати за день", "Remind me a day before", "Напоминать за день"), systemImage: "bell").font(Theme.ui(style: .body, .semibold)) }
                        .tint(Theme.accentText).padding(.horizontal, 14).padding(.vertical, 12).glass(12)
                }
            }
            .padding(Theme.gutter).padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .navigationTitle(Tx("Календар", "Calendar", "Календарь"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { LimitsView() } label: { Image(systemName: "plus") }.accessibilityLabel(Tx("Регулярний платіж", "Recurring payment", "Регулярный платёж"))
            }
        }
        .sensoryFeedback(.selection, trigger: day)
        .sensoryFeedback(.selection, trigger: month)
        .sensoryFeedback(.selection, trigger: remind)
        .alert(L("Сповіщення вимкнено в iPhone").s, isPresented: $refused) {
            Button(L("Налаштування").s) { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } }
            Button(L("Закрити").s, role: .cancel) {}
        }
        .task {
            balance = model.api.cached("accounts/main", as: API.Account.self)?.balance ?? 0
            async let b = model.api.account()
            items = await Due.load(model.api)
            await Reminders.plan(items ?? [])
            if let v = try? await b { balance = v.balance }
        }
    }

    private static func signed(_ v: Double) -> String { v == 0 ? "0" : (v < 0 ? "−" : "+") + Format.amount(abs(v)) }

    private var calendar: some View {
        let first = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let n = cal.range(of: .day, in: .month, for: start)?.count ?? 30
        let marks = Dictionary(grouping: inMonth) { cal.component(.day, from: $0.date) }
        return VStack(spacing: 8) {
            HStack {
                Text(BankText.monthYear(start)).font(Theme.ui(18, .bold))
                Spacer()
                arrow("chevron.left", -1); arrow("chevron.right", 1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(names, id: \.self) { s in
                    Text(s).font(Theme.ui(12, .semibold)).foregroundStyle(Theme.muted).frame(height: 22)
                }
                // від'ємні й нуль - порожні клітинки перед першим числом
                ForEach((1 - first)...n, id: \.self) { d in
                    if d < 1 { Color.clear.frame(height: 44) } else { cell(d, cal.date(byAdding: .day, value: d - 1, to: start) ?? start, marks[d] ?? []) }
                }
            }
        }
        .padding(14).glass(12)
        .animation(.smooth(duration: 0.25), value: month)
    }

    private var names: [String] {
        var c = cal
        c.locale = Lang.current.locale
        let s = c.shortStandaloneWeekdaySymbols
        return Array(s[1...]) + [s[0]]
    }

    private func arrow(_ symbol: String, _ by: Int) -> some View {
        let next = cal.date(byAdding: .month, value: by, to: start) ?? start
        let k = cal.dateComponents([.month], from: cal.date(from: cal.dateComponents([.year, .month], from: .now)) ?? .now, to: next).month ?? 0
        return Button { day = nil; month = next } label: {
            Image(systemName: symbol).font(Theme.ui(15, .bold)).frame(width: 44, height: 40).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(!(0...2).contains(k)).opacity((0...2).contains(k) ? 1 : 0.25)
        .accessibilityLabel(MonthDigest.name(next))
    }

    private func cell(_ d: Int, _ date: Date, _ list: [Due]) -> some View {
        let on = day.map { cal.isDate($0, inSameDayAs: date) } ?? false, today = cal.isDateInToday(date)
        let past = date < cal.startOfDay(for: .now)
        return Button { if !list.isEmpty { day = on ? nil : date } } label: {
            VStack(spacing: 3) {
                Text("\(d)").font(Theme.ui(16, today || on ? .bold : .medium)).monospacedDigit()
                HStack(spacing: 3) {
                    ForEach(Array(list.prefix(3).enumerated()), id: \.offset) { _, x in
                        Circle().fill(on ? Theme.accent : (x.amount ?? 0) > 0 ? Theme.income : x.amount == nil ? Theme.muted.opacity(0.6) : Theme.ink).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .foregroundStyle(on ? .white : past ? Theme.muted.opacity(0.6) : Theme.ink)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background(on ? AnyShapeStyle(Theme.ink) : today ? AnyShapeStyle(Theme.accent.opacity(0.45)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 10, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale)) + (list.isEmpty ? "" : ", " + list.map(\.title).joined(separator: ", ")))
    }

    private func row(_ d: Due) -> some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(d.date.formatted(.dateTime.day())).font(Theme.ui(20, .bold)).monospacedDigit()
                Text(d.date.formatted(.dateTime.month(.abbreviated).locale(Lang.current.locale)).replacingOccurrences(of: ".", with: "")).font(Theme.ui(12, .semibold)).foregroundStyle(Theme.muted)
            }
            .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(Translator.server(d.title)).font(Theme.ui(style: .body, .semibold)).lineLimit(2)
                Label(d.sub, systemImage: d.symbol).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted).labelStyle(TightLabel())
            }
            Spacer(minLength: 8)
            if let a = d.amount {
                Text((a > 0 ? "+" : "−") + Format.amount(abs(a))).font(Theme.mono(17)).foregroundStyle(a > 0 ? Theme.income : Theme.ink)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) { configuration.icon.imageScale(.small); configuration.title }
    }
}
