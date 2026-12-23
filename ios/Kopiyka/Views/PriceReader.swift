import CoreGraphics
import Foundation
import Vision

// Ціни на картинці: Vision читає рядки, далі звичайний розбір чисел. Усе на телефоні.

struct PriceTag: Identifiable, Equatable, Sendable {
    var id: Int
    /// Частки кадру, початок угорі ліворуч.
    var box: CGRect
    let value: Double
    let currency: String
}

enum PriceReader {
    private static let signs: [(String, String)] = [("€", "EUR"), ("EUR", "EUR"), ("$", "USD"), ("USD", "USD"), ("£", "GBP"), ("GBP", "GBP"), ("CHF", "CHF"), ("Fr.", "CHF"), ("zł", "PLN"), ("PLN", "PLN")]
    private static let sign = #"(?:€|EUR|\$|USD|£|GBP|CHF|Fr\.|zł|PLN)"#
    private static let number = #"(?:\d{1,3}(?:[ .,'’\u00A0]\d{3})+(?:[.,]\d{2})?|\d{1,6}(?:[.,]\d{1,2})?)"#
    private static let rx = try! NSRegularExpression(pattern: "(?<![\\d.,:/+-])(\(sign))?[ \\u00A0]?(\(number))(?:[ \\u00A0]?(\(sign)))?(?![\\d:/%]|[.,-]\\d)", options: [.caseInsensitive])

    /// Ціни в одному рядку. Без знака валюти рахуються лише суми з копійками або рядок, у якому, крім числа, нічого немає.
    static func prices(in line: String, fallback: String) -> [(range: Range<String.Index>, value: Double, currency: String)] {
        let whole = NSRange(line.startIndex..., in: line), bare = line.trimmingCharacters(in: .whitespaces)
        return rx.matches(in: line, range: whole).compactMap { m in
            guard let all = Range(m.range, in: line), let num = Range(m.range(at: 2), in: line) else { return nil }
            let mark = [1, 3].compactMap { Range(m.range(at: $0), in: line).map { String(line[$0]) } }.first
            let text = String(line[num])
            guard let v = value(text), v > 0, v < 1_000_000 else { return nil }
            let cents = text.range(of: #"[.,]\d{2}$"#, options: .regularExpression) != nil
            guard mark != nil || cents || (bare == text && v < 1000 && !text.contains(".")) else { return nil }
            let cur = mark.flatMap { s in signs.first { $0.0.caseInsensitiveCompare(s) == .orderedSame }?.1 } ?? fallback
            return (all, v, cur)
        }
    }

    /// «1.234,50», «1,234.50», «12,5», «1 200».
    static func value(_ s: String) -> Double? {
        var t = s.filter { !" '’\u{00A0}".contains($0) }
        if let last = t.lastIndex(where: { $0 == "." || $0 == "," }) {
            let tail = t.distance(from: last, to: t.endIndex) - 1, marks = t.filter { $0 == "." || $0 == "," }.count
            let whole = t[..<last].filter(\.isNumber), rest = t[t.index(after: last)...]
            t = tail == 3 && (marks > 1 || whole.count <= 3) ? whole + rest : whole + "." + rest
        }
        return Double(t)
    }

    /// Читає кадр. Кадр уже стоїть рівно: поворот робить камера.
    static func read(_ handler: VNImageRequestHandler, fallback: String) -> [PriceTag] {
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        r.usesLanguageCorrection = false
        r.minimumTextHeight = 0.011
        guard (try? handler.perform([r])) != nil else { return [] }
        var out: [PriceTag] = []
        for line in r.results ?? [] {
            guard let c = line.topCandidates(1).first else { continue }
            for p in prices(in: c.string, fallback: fallback) {
                guard let b = (try? c.boundingBox(for: p.range))?.boundingBox else { continue }
                out.append(PriceTag(id: out.count, box: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height), value: p.value, currency: p.currency))
            }
        }
        return out
    }

    /// Та сама ціна в наступному кадрі лишається тією самою міткою, тож вона їде за папером, а не блимає.
    static func follow(_ old: [PriceTag], _ new: [PriceTag], next: inout Int) -> [PriceTag] {
        var free = old
        return new.map { n in
            var n = n
            if let i = free.indices.filter({ free[$0].value == n.value && free[$0].currency == n.currency })
                .min(by: { far(free[$0].box, n.box) < far(free[$1].box, n.box) }), far(free[i].box, n.box) < 0.16 {
                n.id = free.remove(at: i).id
            } else {
                next += 1; n.id = next
            }
            return n
        }
    }

    private static func far(_ a: CGRect, _ b: CGRect) -> CGFloat { hypot(a.midX - b.midX, a.midY - b.midY) }
}
