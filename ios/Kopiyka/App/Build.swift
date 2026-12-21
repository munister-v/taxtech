import Foundation

/// Що входить у збірку. Магазин - окремий дослідний стенд, у збірку для App Store він не потрапляє.
enum Build {
    #if DEBUG
    /// KOPIYKA_STORE=1 показує застосунок таким, як у App Store: для знімків сторінки.
    static let shop = ProcessInfo.processInfo.environment["KOPIYKA_STORE"] != "1"
    #else
    static let shop = false
    #endif
}
