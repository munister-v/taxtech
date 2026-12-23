import Foundation

/// На що пішли гроші. Категорію телефон визначає сам за назвою місця; виправлене людиною запам'ятовує.
enum Spend: String, CaseIterable, Identifiable, Codable, Sendable {
    case food, cafe, shop, fun, move, health, home, people, give, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .food: Tx("Продукти", "Groceries", "Продукты")
        case .cafe: Tx("Кафе й ресторани", "Cafés & restaurants", "Кафе и рестораны")
        case .shop: Tx("Крамниці", "Shopping", "Магазины")
        case .fun: Tx("Культура", "Culture", "Культура")
        case .move: Tx("Дорога", "Getting around", "Дорога")
        case .health: Tx("Здоров'я", "Health", "Здоровье")
        case .home: Tx("Дім", "Home", "Дом")
        case .people: Tx("Людям", "To people", "Людям")
        case .give: L("Донати").s
        case .other: Tx("Інше", "Other", "Другое")
        }
    }

    var symbol: String {
        switch self {
        case .food: "basket.fill"
        case .cafe: "fork.knife"
        case .shop: "bag.fill"
        case .fun: "building.columns.fill"
        case .move: "tram.fill"
        case .health: "cross.fill"
        case .home: "house.fill"
        case .people: "person.2.fill"
        case .give: "heart.fill"
        case .other: "circle.grid.2x2.fill"
        }
    }

    /// Рух власних грошей і повернення кредиту - не витрати на щось.
    /// Гроші, що лишилися своїми: на цілях, депозиті, в іншій валюті чи на своїй картці.
    nonisolated static let own: Set<String> = ["savings", "deposit", "exchange", "card_topup"]

    /// Витрачено за місяць. `upTo` - до якого числа: неповний місяць порівнюємо з такою ж частиною минулого.
    static func total(_ all: [API.Transaction], month: Date, upTo day: Int = 31) -> Double {
        let cal = Calendar.current
        guard let m = cal.dateInterval(of: .month, for: month) else { return 0 }
        return all.reduce(0) { s, t in
            guard t.isSpent, t.date >= m.start, t.date < m.end, day >= 31 || cal.component(.day, from: t.date) <= day else { return s }
            return s + t.amount
        }
    }

    /// Те саме за минулий місяць: для поточного - стільки ж днів, скільки вже минуло.
    static func before(_ all: [API.Transaction], month: Date) -> Double {
        let cal = Calendar.current
        let now = cal.isDate(month, equalTo: .now, toGranularity: .month)
        let first = cal.dateInterval(of: .month, for: month)?.start ?? month
        return total(all, month: cal.date(byAdding: .month, value: -1, to: first) ?? month, upTo: now ? cal.component(.day, from: .now) : 31)
    }

    /// Порядок важливий: «Caffè del Cinema» - це кава, «Farmacia» раніше за все.
    private static let words: [(Spend, [String])] = [
        (.health, ["farmacia", "pharma", "аптек", "apothek", "clinic", "клінік", "dent", "ottic", "medic"]),
        (.food, ["esselunga", "conad", "coop", "carrefour", "pam ", "todis", "lidl", "aldi", "despar", "supermerc", "supermarket", "супермаркет", "продукт", "alimentari", "mercato ", "market ", "сільпо", "атб", "grocer"]),
        (.cafe, ["caffè", "caffe", "café", "cafe", "coffee", "кав'яр", "кафе", "bar ", "trattoria", "osteria", "ristorante", "restaurant", "ресторан", "pizz", "gelat", "fatamorgana", "pastic", "forno", "enoteca", "antico moro", "bistro", "sushi", "burger"]),
        (.fun, ["cinema", "кіно", "teatro", "театр", "museo", "museum", "музе", "galleria", "opera", "concert", "bigliett", "netflix", "spotify", "palestra", "gym", "libreria", "книг", "feltrinelli"]),
        (.move, ["metro", "atac", "taxi", "uber", "bolt", "tram ", "bus ", "treno", "italo", "транспорт", "азс", "пальне", "benzin", "eni ", "q8", "parking", "parcheggio", "vespa", "wog", "okko"]),
        (.home, ["rent", "affitto", "оренд", "electric", "enel", "acea", "комунал", "зв'язок", "mobil", "телефон", "internet provider", "wifi", "tim ", "vodafone", "ikea", "gas "]),
        (.shop, ["shop", "store", "магазин", "крамниц", "zara", "h&m", "nike", "amazon", "boutique", "moda", "scarpe", "taxtech"]),
    ]

    /// Рим із карти: 7 384 справжніх місця за назвою.
    @MainActor private static var rome: [String: Spend] = [:]

    @MainActor static func warm() async {
        guard rome.isEmpty else { return }
        let map: [String: Spend] = ["cafe": .cafe, "food": .cafe, "bar": .cafe, "shop": .shop, "stay": .fun, "culture": .fun, "health": .health, "money": .other]
        let list = await Rome.book.value.places
        rome = Dictionary(list.compactMap { p in map[p.cat].map { (p.name.lowercased(), $0) } }, uniquingKeysWith: { a, _ in a })
    }

    private static let key = "spend.mine"
    @MainActor private static var mine: [String: String] = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]

    /// Перенести місце в іншу категорію: діє й на старі, й на нові операції.
    @MainActor static func move(_ place: String, to s: Spend) {
        mine[place.lowercased()] = s.rawValue
        UserDefaults.standard.set(mine, forKey: key)
    }

    /// nil - це не витрата.
    @MainActor static func of(_ t: API.Transaction) -> Spend? {
        guard !t.isIncome, !own.contains(t.txType) else { return nil }
        let name = TransactionRow(tx: t).title.lowercased()
        if let m = mine[name].flatMap(Spend.init) { return m }
        switch t.txType {
        case "transfer": return .people
        case "donation": return .give
        case "payment", "card_payment", "purchase": break
        default: return .other
        }
        // опис із сервера уже мовою застосунку, тож слова шукаємо й у вихідному тексті; лише з початку слова
        let text = " " + name + " " + (t.description ?? "").lowercased() + " "
        if text.contains(" licenza ") { return .other }
        return words.first { $0.1.contains { text.contains(" " + $0) } }?.0 ?? rome[name] ?? .other
    }
}

/// Місячні межі за категоріями. Живуть на телефоні: категорії рахує він.
struct Budget: Codable, Equatable {
    var caps: [String: Double] = [:]

    private static let key = "spend.caps"
    static var saved: Budget { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Budget.self, from: $0) } ?? Budget() }
    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }

    subscript(_ s: Spend) -> Double? {
        get { caps[s.rawValue] }
        set { caps[s.rawValue] = newValue }
    }
}

/// Витрати одного місяця за категоріями.
@MainActor struct SpendMonth {
    struct Part: Identifiable { let kind: Spend; let sum: Double; let list: [API.Transaction]; var id: Spend { kind } }

    let start: Date
    let parts: [Part]
    let total: Double
    /// Частка місяця, що вже минула: 1 для минулих місяців.
    let gone: Double

    init(_ all: [API.Transaction], month: Date) { self.init(all, .month, month) }

    init(_ all: [API.Transaction], _ span: Calendar.Component, _ at: Date) {
        let whole = Calendar.current.dateInterval(of: span, for: at) ?? DateInterval(start: at, duration: 1)
        let from = whole.start, to = whole.end
        var by: [Spend: [API.Transaction]] = [:]
        for t in all where t.date >= from && t.date < to { if let k = Spend.of(t) { by[k, default: []].append(t) } }
        start = from
        parts = by.map { Part(kind: $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }, list: $0.value.sorted { $0.date > $1.date }) }.sorted { $0.sum > $1.sum }
        total = parts.reduce(0) { $0 + $1.sum }
        gone = min(max(Date.now.timeIntervalSince(from) / to.timeIntervalSince(from), 0.03), 1)
    }

    func part(_ k: Spend) -> Part { parts.first { $0.kind == k } ?? Part(kind: k, sum: 0, list: []) }
}

/// Те, що списується щомісяця: одна оплата на місяць, сума майже та сама. Телефон помічає сам.
struct Habit: Identifiable {
    let name: String
    let sum: Double
    let day: Int
    let kind: Spend
    var id: String { name }

    @MainActor static func find(_ all: [API.Transaction]) -> [Habit] {
        let cal = Calendar.current, now = cal.dateComponents([.year, .month], from: .now)
        let index = { (d: Date) -> Int in let c = cal.dateComponents([.year, .month], from: d); return (now.year! - c.year!) * 12 + now.month! - c.month! }
        let recent = all.filter { (0...4).contains(index($0.date)) && !["transfer", "donation"].contains($0.txType) && Spend.of($0) != nil }
        return Dictionary(grouping: recent) { TransactionRow(tx: $0).title }.compactMap { name, list in
            let months = Set(list.map { index($0.date) })
            // був минулого місяця чи цього, щонайменше три місяці, і не частіше разу
            guard months.count >= 3, months.contains(0) || months.contains(1), list.count == months.count else { return nil }
            let sums = list.map(\.amount).sorted(), mid = sums[sums.count / 2]
            guard mid > 0, sums.allSatisfy({ abs($0 - mid) <= mid * 0.2 }), let last = list.max(by: { $0.date < $1.date }) else { return nil }
            return Habit(name: name, sum: last.amount, day: cal.component(.day, from: last.date), kind: Spend.of(last) ?? .other)
        }
        .sorted { ($0.sum, $1.name) > ($1.sum, $0.name) }
    }
}

extension API.Transaction {
    /// Гроші справді пішли з рахунку людини, а не переїхали на її ціль чи депозит.
    var isSpent: Bool { !isIncome && !Spend.own.contains(txType) }
}
