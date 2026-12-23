import CoreLocation
import Foundation

/// Roma Live (server/backend/routes/city_routes.py): the shared city, its places and the client's own place.
extension API {
    struct CityPay: Decodable, Sendable, Identifiable {
        let id: Int
        /// The place, the amount, whether it went through.
        let v: Int
        let a: Double
        let ok: Bool
    }

    struct CityEvent: Decodable, Sendable, Identifiable {
        let id: String, name: String
        let x: Double, y: Double
        let start: Double, end: Double
        let on: Bool
    }

    struct CityLive: Decodable, Sendable {
        struct Weather: Decodable, Sendable { let t: Double?; let rain: Bool?; let code: Int? }
        struct Stats: Decodable, Sendable { let vol: Double; let n: Int }
        let rome: String
        let hour: Double
        let stats: Stats
        let payments: [CityPay]
        let lastId: Int
        let weather: Weather?
        let events: [CityEvent]
    }

    struct CityVenue: Decodable, Sendable {
        let rev: Double
        let n: Int
        let hours: [Double]
        let mix: [String: Int]
        let rank: Int
        let of: Int
    }

    struct CityShop: Decodable, Sendable, Identifiable {
        let id: Int
        let x: Double, y: Double
        let cat: String, name: String, rione: String, price: String
        let tillReal: Double?, tillSim: Double?, payable: Double?, paidTotal: Double?, cap: Double?
        let owner: String?
        var till: Double { (tillReal ?? 0) + (tillSim ?? 0) }
    }

    private struct Revenue: Decodable { let rev: [String: [Double]] }
    private struct Maybe<T: Decodable>: Decodable { let data: T? }
    private struct ShopPayout: Decodable { let paid: Double?; let data: CityShop? }

    func cityLive(since: Int) async throws -> CityLive {
        let w: Wrapped<CityLive> = try await send(request("city/live?since=\(since)", method: "GET"))
        return w.data
    }

    /// Today's turnover of every place that has been paid today.
    func cityRevenue() async throws -> [Int: Double] {
        let w: Wrapped<Revenue> = try await send(request("city/venues", method: "GET"))
        return Dictionary(uniqueKeysWithValues: w.data.rev.compactMap { k, v in Int(k).map { ($0, v.first ?? 0) } })
    }

    func cityVenue(_ id: Int) async throws -> CityVenue {
        let w: Wrapped<CityVenue> = try await send(request("city/venue/\(id)", method: "GET"))
        return w.data
    }

    func cityPay(venue: Int, amount: Double, cardId: Int?, tds: String?) async throws -> PosPayment {
        var j: [String: Any] = ["venue": venue, "amount": amount]
        if let cardId { j["card_id"] = cardId }
        if let tds { j["tds_session"] = tds }
        let w: Wrapped<PosPayment> = try await post("city/pay", json: j)
        return w.data
    }

    func cityShops() async throws -> [CityShop] {
        let w: Wrapped<[CityShop]> = try await send(request("city/shops", method: "GET"))
        return w.data
    }

    /// My own place, or nil when there is none yet.
    func myShop() async throws -> CityShop? {
        let w: Maybe<CityShop> = try await send(request("city/shop", method: "GET"))
        return w.data
    }

    func openShop(site: Rome.Site, name: String, cat: String, price: String) async throws -> CityShop? {
        let w: Maybe<CityShop> = try await post("city/shop", json: ["b": site.id, "x": site.x, "y": site.y, "name": name, "cat": cat,
                                                                   "price": price, "rione": site.rione])
        return w.data
    }

    func priceShop(_ price: String) async throws -> CityShop? {
        let w: Maybe<CityShop> = try await post("city/shop/price", json: ["price": price])
        return w.data
    }

    func payoutShop() async throws -> (paid: Double, shop: CityShop?) {
        let w: ShopPayout = try await post("city/shop/payout", json: [:])
        return (w.paid ?? 0, w.data)
    }

    func closeShop() async throws -> Double {
        let w: ShopPayout = try await post("city/shop/close", json: [:])
        return w.paid ?? 0
    }
}

/// The 7 384 places of central Rome, bundled with the app (web/scripts/build-city-ios.py). Metres from the map's origin
/// become coordinates here.
enum Rome {
    struct Place: Identifiable, Hashable, Sendable {
        let id: Int
        let x: Double, y: Double
        let cat: String, rione: String, name: String
        var at: CLLocationCoordinate2D { Rome.point(x, y) }
    }

    /// An empty building where a client may open a place.
    struct Site: Identifiable, Hashable, Sendable {
        let id: Int
        let x: Double, y: Double
        let rione: String
        var at: CLLocationCoordinate2D { Rome.point(x, y) }
    }

    static let cats = ["cafe", "food", "bar", "shop", "stay", "culture", "money", "health"]
    private static let lat0 = 41.8985, lon0 = 12.4765

    static func point(_ x: Double, _ y: Double) -> CLLocationCoordinate2D {
        .init(latitude: lat0 + y / 110_540, longitude: lon0 + x / (111_320 * cos(lat0 * .pi / 180)))
    }

    struct Book: Sendable { let places: [Place]; let sites: [Site] }

    /// Read off the main thread once, then kept.
    static let book = Task.detached(priority: .userInitiated) { () -> Book in
        guard let url = Bundle.main.url(forResource: "rome-places", withExtension: "json"), let data = try? Data(contentsOf: url),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let r = j["r"] as? [String], let v = j["v"] as? [[Any]], let s = j["s"] as? [[Int]] else { return Book(places: [], sites: []) }
        let places = v.enumerated().compactMap { i, row -> Place? in
            guard row.count >= 5, let x = row[0] as? Double, let y = row[1] as? Double, let c = row[2] as? Int, let k = row[3] as? Int, let n = row[4] as? String else { return nil }
            return Place(id: i, x: x, y: y, cat: cats[c], rione: r[k], name: n)
        }
        return Book(places: places, sites: s.map { Site(id: $0[0], x: Double($0[1]), y: Double($0[2]), rione: r[$0[3]]) })
    }

    static func symbol(_ c: String) -> String {
        switch c {
        case "cafe": "cup.and.saucer.fill"
        case "food": "fork.knife"
        case "bar": "wineglass.fill"
        case "shop": "bag.fill"
        case "stay": "bed.double.fill"
        case "culture": "building.columns.fill"
        case "money": "banknote.fill"
        case "health": "cross.fill"
        default: "mappin"
        }
    }

    static func title(_ c: String) -> String {
        switch c {
        case "cafe": Tx("Кава", "Coffee", "Кофе")
        case "food": Tx("Ресторан", "Restaurant", "Ресторан")
        case "bar": Tx("Бар", "Bar", "Бар")
        case "shop": Tx("Крамниця", "Shop", "Магазин")
        case "stay": Tx("Готель", "Hotel", "Отель")
        case "culture": Tx("Культура", "Culture", "Культура")
        case "money": Tx("Банк", "Bank", "Банк")
        case "health": Tx("Аптека", "Pharmacy", "Аптека")
        default: Tx("Місце", "Place", "Место")
        }
    }

    /// What a place of this kind sells. The names stay Italian: it is Rome.
    static func menu(_ c: String) -> [(String, Double)] {
        switch c {
        case "cafe": [("Espresso", 15), ("Cappuccino", 20), ("Cornetto", 18), ("Tiramisù", 45)]
        case "food": [("Cacio e pepe", 160), ("Carbonara", 180), ("Saltimbocca", 260), ("Vino della casa", 90)]
        case "bar": [("Spritz", 110), ("Negroni", 130), ("Birra", 80), ("Olive", 45)]
        case "shop": [("Cartolina", 20), ("Guida di Roma", 140), ("Sciarpa", 320), ("Borsa", 680)]
        case "stay": [("Colazione", 140), ("Una notte", 950), ("Suite", 2400)]
        case "culture": [("Biglietto", 160), ("Ridotto", 80), ("Audioguida", 60)]
        case "money": [("Prelievo 200", 200), ("Prelievo 500", 500)]
        case "health": [("Cerotti", 35), ("Aspirina", 60), ("Vitamine", 120), ("Crema", 150)]
        default: [("Conto", 100)]
        }
    }

    static let landmarks: [(name: String, x: Double, y: Double)] = [
        ("Colosseo", 1303, -910), ("Pantheon", 30, 11), ("Fontana di Trevi", 562, 249), ("Piazza Navona", -280, 60),
        ("San Pietro", -1903, 409), ("Trastevere", -540, -1010), ("Castel Sant’Angelo", -846, 509), ("Trinità dei Monti", 590, 830),
    ]
}
