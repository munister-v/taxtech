import AppIntents
import SwiftUI
import UIKit

/// Двері ззовні: Siri, Команди, швидкі дії значка. Екран чекає, доки застосунок запуститься й банк відімкнуть.
@MainActor
enum Door {
    static weak var model: AppModel? { didSet { if let r = waiting, let model { model.route = r; waiting = nil } } }
    private static var waiting: AppRoute?

    static func open(_ r: AppRoute) { if let model { model.route = r } else { waiting = r } }

    /// Довгий дотик до значка на робочому столі.
    static func shortcuts() {
        UIApplication.shared.shortcutItems = [
            item(.scan, Tx("Сканувати QR", "Scan QR", "Сканировать QR"), "qrcode.viewfinder"),
            item(.transfer, L("Переказ").s, "arrow.right"),
            item(.receive, Tx("Отримати", "Get paid", "Получить"), "qrcode"),
            item(.roma, Tx("Рим", "Rome", "Рим"), "map"),
        ]
    }

    private static func item(_ r: AppRoute, _ title: String, _ symbol: String) -> UIApplicationShortcutItem {
        .init(type: r.rawValue, localizedTitle: title, localizedSubtitle: nil, icon: .init(systemImageName: symbol))
    }
}

/// Швидка дія приходить у сцену, а не в застосунок.
final class SceneDoor: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let r = options.shortcutItem.flatMap({ AppRoute(rawValue: $0.type) }) { Door.open(r) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor item: UIApplicationShortcutItem) async -> Bool {
        guard let r = AppRoute(rawValue: item.type) else { return false }
        Door.open(r)
        return true
    }
}

// MARK: Siri й Команди

struct ScanIntent: AppIntent {
    static let title: LocalizedStringResource = "Scan QR"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Door.open(.scan); return .result() }
}

struct ReceiveIntent: AppIntent {
    static let title: LocalizedStringResource = "Get paid"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Door.open(.receive); return .result() }
}

struct TransferIntent: AppIntent {
    static let title: LocalizedStringResource = "Send money"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Door.open(.transfer); return .result() }
}

struct GiftIntent: AppIntent {
    static let title: LocalizedStringResource = "Send a gift"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Door.open(.gift); return .result() }
}

struct RomaIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Rome"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Door.open(.roma); return .result() }
}

struct MonthIntent: AppIntent {
    static let title: LocalizedStringResource = "My month"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Door.open(.month); return .result() }
}

struct PriceIntent: AppIntent {
    static let title: LocalizedStringResource = "Convert a price"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Door.open(.converter); return .result() }
}

struct TaxTechShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .lime
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ScanIntent(), phrases: ["Scan with \(.applicationName)", "Pay with \(.applicationName)"], shortTitle: "Scan QR", systemImageName: "qrcode.viewfinder")
        AppShortcut(intent: ReceiveIntent(), phrases: ["Get paid with \(.applicationName)", "Show my \(.applicationName) QR"], shortTitle: "Get paid", systemImageName: "qrcode")
        AppShortcut(intent: TransferIntent(), phrases: ["Send money with \(.applicationName)"], shortTitle: "Send money", systemImageName: "arrow.right")
        AppShortcut(intent: GiftIntent(), phrases: ["Send a gift with \(.applicationName)"], shortTitle: "Send a gift", systemImageName: "gift")
        AppShortcut(intent: RomaIntent(), phrases: ["Open Rome in \(.applicationName)"], shortTitle: "Rome", systemImageName: "map")
        AppShortcut(intent: MonthIntent(), phrases: ["My month in \(.applicationName)"], shortTitle: "My month", systemImageName: "calendar")
        AppShortcut(intent: PriceIntent(), phrases: ["Convert a price with \(.applicationName)"], shortTitle: "Convert a price", systemImageName: "camera.viewfinder")
    }
}
