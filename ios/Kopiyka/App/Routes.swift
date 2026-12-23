import SwiftUI

/// Екрани, які відкриваються з будь-якого місця: з полиці на головній, пошуку, віджета, Siri, швидких дій значка.
enum AppRoute: String, Identifiable, CaseIterable, Sendable {
    case scan, roma, month, receive, change, upcoming, search, transfer, topup, wardrobe, converter, balance, people, spend, rain, year, gift
    var id: String { rawValue }

    /// Нічні сцени на весь екран, решта - аркуші.
    var full: Bool { [.scan, .roma, .month, .balance, .rain, .year].contains(self) }

    /// taxtech://roma, taxtech://scan … (віджети й Siri).
    init?(url: URL) {
        guard url.scheme == "taxtech", let h = url.host(), let r = AppRoute(rawValue: h) else { return nil }
        self = r
    }
}

/// Кому й скільки переказати за посиланням «Отримати».
struct PayRequest: Identifiable, Equatable, Sendable {
    let account: String
    var amount: Double?
    var id: String { "\(account):\(amount ?? 0)" }
}

extension PayLink {
    /// Те саме посилання, що дає кабінет на сайті: https://bank…/#transfer/to:KP-100045:42.5
    static func request(from raw: String) -> PayRequest? {
        guard let hash = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines))?.fragment(percentEncoded: false),
              let m = hash.wholeMatch(of: /transfer\/to:(KP-[A-Za-z0-9-]{1,30})(?::(\d{1,9}(?:\.\d{1,2})?))?/) else { return nil }
        return PayRequest(account: String(m.1).uppercased(), amount: m.2.flatMap { Double($0) })
    }

    static func ask(_ r: PayRequest, base: URL) -> URL {
        var s = base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/#transfer/to:\(r.account)"
        if let a = r.amount, a > 0 { s += ":" + (a == a.rounded() ? String(Int(a)) : String(format: "%.2f", a)) }
        return URL(string: s) ?? base
    }
}
