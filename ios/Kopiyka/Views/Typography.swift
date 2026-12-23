import SwiftUI
import UIKit

/// Шрифти EPRIS: Nunito для тексту й інтерфейсу, Cousine для заголовків, чисел і коду.
extension Theme {
    private static func wght(_ w: Font.Weight) -> CGFloat {
        switch w {
        case .ultraLight, .thin: 200
        case .light: 300
        case .medium: 500
        case .semibold: 600
        case .bold: 700
        case .heavy: 800
        case .black: 900
        default: 400
        }
    }

    private static func nunito(_ size: CGFloat, _ weight: Font.Weight) -> UIFont {
        guard let base = UIFont(name: "Nunito-Regular", size: size) else { return .systemFont(ofSize: size) }
        let d = base.fontDescriptor.addingAttributes([UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [0x77676874: wght(weight)]])
        return UIFont(descriptor: d, size: size)
    }

    private static func cousine(_ size: CGFloat, _ weight: Font.Weight) -> UIFont {
        let bold = wght(weight) >= 600
        return UIFont(name: bold ? "Cousine-Bold" : "Cousine-Regular", size: size) ?? .monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    /// Текст інтерфейсу фіксованого розміру.
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        FontCache.shared.font("u", size, wght(weight)) { Font(nunito(size, weight)) }
    }

    /// Текстовий стиль, що слухає Dynamic Type.
    /// Розмір стилю за звичайного тексту. Розмір із налаштувань телефона додає UIFontMetrics, інакше він помножився б двічі.
    private static func plainSize(_ style: UIFont.TextStyle) -> CGFloat {
        UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize
    }

    static func ui(style: UIFont.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        let base = plainSize(style)
        return FontCache.shared.font("U" + style.rawValue + "\(UIFontMetrics(forTextStyle: style).scaledValue(for: 100))", base, wght(weight)) {
            Font(UIFontMetrics(forTextStyle: style).scaledFont(for: nunito(base, weight), maximumPointSize: base * 1.8))
        }
    }

    /// Cousine: хеші, суми, заголовки.
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        FontCache.shared.font("m", size, wght(weight)) { Font(cousine(size, weight)) }
    }

    static func mono(style: UIFont.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        let base = plainSize(style)
        return FontCache.shared.font("M" + style.rawValue + "\(UIFontMetrics(forTextStyle: style).scaledValue(for: 100))", base, wght(weight)) {
            Font(UIFontMetrics(forTextStyle: style).scaledFont(for: cousine(base, weight), maximumPointSize: base * 1.8))
        }
    }
}

/// Готові шрифти за ключем. Кожен екран просить їх сотні разів за один прохід body, а збирати UIFont
/// із дескриптора щоразу - зайва робота.
final class FontCache: @unchecked Sendable {
    static let shared = FontCache()
    private var store: [String: Font] = [:]
    private let lock = NSLock()

    func font(_ kind: String, _ size: CGFloat, _ weight: CGFloat, make: () -> Font) -> Font {
        let key = "\(kind)|\(size)|\(weight)"
        lock.lock(); defer { lock.unlock() }
        if let f = store[key] { return f }
        let f = make()
        store[key] = f
        return f
    }
}
