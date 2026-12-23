import SwiftUI
import UIKit
import UserNotifications

// MARK: API

extension API {
    struct TdsState: Decodable, Sendable {
        let status: String
        let sessionToken: String?
    }

    private struct TdsApproved: Decodable { let sessionToken: String }

    func registerPush(token: String, sandbox: Bool) async throws {
        // мова застосунку, а не системи: нею сервер і напише пуш
        try await pushWrite("POST", "push/devices", ["token": token, "env": sandbox ? "sandbox" : "production",
                                                     "lang": Lang.current.rawValue])
    }

    /// Які події приходять пушем і чи видно в них суми. Спільне для всіх телефонів акаунта.
    struct PushSettings: Decodable, Sendable, Equatable {
        var groups: [String: Bool]
        var details: Bool
    }

    private struct PushTest: Decodable { let sent: Int }

    func pushSettings() async throws -> PushSettings {
        let w: Wrapped<PushSettings> = try await send(request("push/settings", method: "GET"))
        return w.data
    }

    func setPush(group: String, on: Bool) async throws { try await pushWrite("PATCH", "push/settings", ["groups": [group: on]]) }
    func setPushDetails(_ on: Bool) async throws { try await pushWrite("PATCH", "push/settings", ["details": on]) }

    /// Пробний пуш на цей телефон; false - сервер ще не знає його.
    func testPush(token: String) async throws -> Bool {
        let w: Wrapped<PushTest> = try await post("push/test", json: ["token": token])
        return w.data.sent > 0
    }

    func unregisterPush(token: String) async throws {
        try await pushWrite("DELETE", "push/devices", ["token": token])
    }

    func tdsState(_ id: String) async throws -> TdsState {
        let w: Wrapped<TdsState> = try await send(request("3ds/challenge/\(id)", method: "GET"))
        return w.data
    }

    /// Підтвердити платіж без коду: викликається лише після Face ID на цьому телефоні.
    func tdsApprove(_ id: String) async throws -> String {
        let w: Wrapped<TdsApproved> = try await post("3ds/challenge/\(id)/approve", json: [:])
        return w.data.sessionToken
    }

    func tdsDecline(_ id: String) async throws {
        try await pushWrite("POST", "3ds/challenge/\(id)/decline", [:])
    }

    private func pushWrite(_ method: String, _ path: String, _ json: [String: Any]) async throws {
        var r = request(path, method: method)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: json)
        let _: Ignored = try await send(r)
    }
}

// MARK: Сповіщення

/// Запит із пуша: підтвердити платіж, що чекає на 3-D Secure.
struct PushApproval: Identifiable, Equatable {
    let challengeId: String
    let amount: Double
    let recipient: String
    var id: String { challengeId }
}

/// Куди веде сповіщення.
enum PushPage: String, Identifiable {
    case operations, cards, limits, security, settings
    var id: String { rawValue }

    /// Вид події з сервера: той самий у пуші й у списку сповіщень.
    init?(kind: String) {
        switch kind {
        case "transfer_received": self = .operations
        case _ where kind.hasPrefix("card_"): self = .cards
        case _ where kind.hasPrefix("recurring_") || kind.hasPrefix("budget_"): self = .limits
        default: return nil
        }
    }
}

/// Пуші застосунку: дозвіл, токен пристрою на сервері, кнопки «Підтвердити» / «Відхилити» прямо в сповіщенні.
@MainActor
final class PushCenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PushCenter()
    weak var model: AppModel?
    /// Запит із пуша, який відкрив закритий застосунок: чекає, доки з'явиться модель.
    private var waiting: PushApproval?
    private var waitingPage: PushPage?
    /// Мова, з якою телефон записано на сервері.
    private var sentLang: Lang?

    static let confirmCategory = "TDS_CONFIRM"
    static let approveAction = "TDS_APPROVE"
    static let declineAction = "TDS_DECLINE"
    private static let signInCategory = "SIGN_IN"
    private static let noticeCategory = "NOTICE"
    private nonisolated static let tokenKey = "pushDeviceToken"
    nonisolated static var savedToken: String? { UserDefaults.standard.string(forKey: tokenKey) }

    private var deviceToken: String? {
        get { UserDefaults.standard.string(forKey: Self.tokenKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.tokenKey) }
    }

    /// Пристрій, з якого просять підтвердження, не має отримати пуш сам собі.
    var currentToken: String? { deviceToken }

    func start(_ model: AppModel) {
        self.model = model
        if let waiting { model.pushApproval = waiting; self.waiting = nil }
        if let waitingPage { model.pushPage = waitingPage; self.waitingPage = nil }
        // мову змінили: далі пуші приходять нею
        if let sentLang, sentLang != Lang.current, let deviceToken { Task { await upload(deviceToken) } }
        #if DEBUG && targetEnvironment(simulator)
        // SIMCTL_CHILD_KOPIYKA_PUSH_APPROVAL=<challenge_id>: як торкання пуша «Підтвердіть платіж»
        // "new" - спершу створити справжній виклик від імені того, хто увійшов
        if let id = ProcessInfo.processInfo.environment["KOPIYKA_PUSH_APPROVAL"] {
            Task {
                var cid = id
                if id == "new" {
                    try? await Task.sleep(for: .seconds(2))
                    guard let c = try? await model.api.challenge(amount: 1500, recipient: "Café Roma") else { return }
                    cid = c.challengeId
                }
                model.pushApproval = PushApproval(challengeId: cid, amount: 1500, recipient: "Café Roma")
            }
        }
        #endif
        listen()
    }

    /// Делегат має стояти ще до кінця запуску: інакше торкання пуша, яке відкрило закритий застосунок, губиться.
    /// Удруге кличе `start`: після зміни мови кнопки підписано наново.
    func listen() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        // «Підтвердити» вимагає розблокованого телефона: Face ID чи код пристрою спитає сама система
        let approve = UNNotificationAction(identifier: Self.approveAction, title: L("Підтвердити").s,
                                           options: [.authenticationRequired], icon: UNNotificationActionIcon(systemImageName: "checkmark"))
        let decline = UNNotificationAction(identifier: Self.declineAction, title: L("Відхилити").s,
                                           options: [.destructive], icon: UNNotificationActionIcon(systemImageName: "xmark"))
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.confirmCategory, actions: [approve, decline], intentIdentifiers: []),
            // суму приховано налаштуванням: підтвердити можна лише в застосунку
            UNNotificationCategory(identifier: "TDS_PRIVATE", actions: [], intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.signInCategory, actions: [], intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.noticeCategory, actions: [], intentIdentifiers: []),
        ])
    }

    /// Після входу: дозвіл на сповіщення й реєстрація в APNs. Питаємо один раз, далі система пам'ятає відповідь.
    func enable() async {
        #if DEBUG && targetEnvironment(simulator)
        // системне вікно дозволу в симуляторі не натиснути з тестів
        if ProcessInfo.processInfo.environment["KOPIYKA_NO_PUSH_PROMPT"] == "1" { return }
        #endif
        let center = UNUserNotificationCenter.current()
        // providesAppNotificationSettings: у налаштуваннях iPhone з'являється перехід на наш екран сповіщень
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge, .providesAppNotificationSettings])) ?? false
        guard granted else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// Число на іконці: скільки подій ще не прочитано. Прочитане зникає і з центру сповіщень.
    func unread(_ count: Int) {
        let center = UNUserNotificationCenter.current()
        center.setBadgeCount(count)
        guard count == 0 else { return }
        Task {
            let seen = await center.deliveredNotifications()
                .filter { $0.request.content.categoryIdentifier == Self.noticeCategory }.map(\.request.identifier)
            center.removeDeliveredNotifications(withIdentifiers: seen)
        }
    }

    func didRegister(_ data: Data) {
        let token = data.map { String(format: "%02x", $0) }.joined()
        deviceToken = token
        Task { await upload(token) }
    }

    private func upload(_ token: String) async {
        guard let model, model.signedIn else { return }
        #if DEBUG
        let sandbox = true
        #else
        let sandbox = false
        #endif
        let lang = Lang.current
        if (try? await model.api.registerPush(token: token, sandbox: sandbox)) != nil { sentLang = lang }
    }

    /// Перед виходом: цей телефон більше не отримує сповіщень цього акаунта.
    func forget(_ api: API) async {
        sentLang = nil
        await Reminders.clear()
        let center = UNUserNotificationCenter.current()
        center.removeAllDeliveredNotifications()
        try? await center.setBadgeCount(0)
        guard let token = deviceToken else { return }
        try? await api.unregisterPush(token: token)
    }

    // MARK: UNUserNotificationCenterDelegate

    // Обидва методи - з completionHandler: async-форма завершується у фоновому потоці, і UIKit закриває застосунок.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // застосунок відкрито: баланс і дзвіночок оновлюються разом із банером
        if notification.request.content.userInfo["kind"] is String {
            Task { @MainActor in self.model?.syncTick += 1 }
        }
        completionHandler([.banner, .sound, .list])
    }

    /// «Налаштування сповіщень TaxTech» у налаштуваннях iPhone.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {
        Task { @MainActor in self.open(.settings) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        let amount = (info["amount"] as? Double) ?? (info["amount"] as? NSNumber)?.doubleValue ?? 0
        let recipient = info["recipient"] as? String ?? ""
        let approval = (info["challenge_id"] as? String).map { PushApproval(challengeId: $0, amount: amount, recipient: recipient) }
        let page = response.notification.request.content.categoryIdentifier == "SIGN_IN" ? PushPage.security
            : (info["kind"] as? String).flatMap(PushPage.init(kind:))
        let notice = (info["notice_id"] as? NSNumber)?.intValue
        let route = (info["route"] as? String).flatMap(AppRoute.init(rawValue:))
        nonisolated(unsafe) let done = completionHandler
        Task { @MainActor in
            if let approval { await self.handle(action: action, approval: approval) }
            if action == UNNotificationDefaultActionIdentifier {
                if let page { self.open(page) }
                if let route { Door.open(route) }
                if let notice { await self.read(notice) }
            }
            done()
        }
    }

    /// Подію відкрили з пуша: у списку вона прочитана, число на іконці менше.
    private func read(_ notice: Int) async {
        let api = model?.api ?? AppModel.savedAPI
        try? await api.readNotice(notice)
        if let left = try? await api.unreadCount() { unread(left) }
    }

    private func open(_ page: PushPage) {
        if let model { model.pushPage = page } else { waitingPage = page }
    }

    private func handle(action: String, approval: PushApproval) async {
        // кнопка в пуші може розбудити застосунок без екрана: моделі ще немає, а відповісти серверу треба
        let api = model?.api ?? AppModel.savedAPI
        switch action {
        case Self.approveAction:
            // система вже перевірила власника (authenticationRequired)
            if (try? await api.tdsApprove(approval.challengeId)) != nil {
                model?.showToast(L("Платіж підтверджено").s, symbol: "checkmark.shield.fill")
            }
        case Self.declineAction:
            try? await api.tdsDecline(approval.challengeId)
        case UNNotificationDefaultActionIdentifier:
            // торкання самого сповіщення: застосунок показує аркуш підтвердження
            if let model { model.pushApproval = approval } else { waiting = approval }
        default:
            break
        }
    }
}

/// Делегат застосунку: токен APNs і торкання пушів від самого запуску.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        PushCenter.shared.listen()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = SceneDoor.self
        return c
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        MainActor.assumeIsolated { PushCenter.shared.didRegister(deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}
}

// MARK: Аркуш підтвердження

/// Підтвердження платежу на телефоні: сума, отримувач, Face ID. Код - запасний шлях.
/// `challenge` - виклик, який створив цей самий екран (оплата тут); тоді аркуш ще й чекає,
/// чи не підтвердили його на іншому телефоні з пуша.
struct PaymentConfirmSheet: View {
    @Environment(AppModel.self) private var model
    let challengeId: String
    let amount: Double
    let recipient: String
    var demoOtp: String?
    /// Токен для оплати; nil - аркуш відкрито з пуша, оплата йде на іншому пристрої.
    var onToken: ((String) async -> Void)?
    var onClose: () -> Void

    @State private var codeMode = false
    @State private var otp = ""
    @State private var error: String?
    @State private var busy = false
    @State private var done = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button(action: decline) {
                    Image(systemName: "xmark").font(Theme.ui(13, .semibold)).foregroundStyle(Theme.ink)
                        .frame(width: 36, height: 36).background(Theme.frost, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Відхилити").s)
            }
            .padding(.top, 14)

            Image(systemName: done ? "checkmark.shield.fill" : "lock.shield")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(done ? Theme.income : Theme.ink.opacity(0.8))
                .contentTransition(.symbolEffect(.replace))
                .padding(.top, 4)
            Text(L("Підтвердіть платіж").s).font(Theme.ui(style: .headline)).foregroundStyle(.secondary).padding(.top, 12)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Format.amount(amount)).font(Theme.mono(44)).monospacedDigit()
                Text("TAX").font(Theme.ui(16, .bold)).tracking(1.5).foregroundStyle(Theme.accentText)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.top, 6)
            if !recipient.isEmpty {
                Text(recipient).font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary).lineLimit(1).padding(.top, 2)
            }

            if let error {
                Text(error).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.alert).multilineTextAlignment(.center).padding(.top, 14)
            }

            Spacer(minLength: 20)

            if codeMode {
                VStack(spacing: 10) {
                    TextField("000000", text: $otp)
                        .keyboardType(.numberPad).textContentType(.oneTimeCode)
                        .font(Theme.mono(28)).multilineTextAlignment(.center).monospacedDigit()
                        .padding(14).background(Theme.frost, in: .rect(cornerRadius: 16, style: .continuous))
                    if let demoOtp, otp != demoOtp {
                        Button { otp = demoOtp } label: {
                            Text(L("Навчальний код: \(demoOtp)").s).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.accentText)
                        }
                        .buttonStyle(.plain)
                    }
                    Button(L("Підтвердити кодом").s) { Task { await byCode() } }
                        .buttonStyle(InkButton()).disabled(otp.count < 6 || busy)
                }
            } else {
                VStack(spacing: 10) {
                    Button { Task { await byBiometrics() } } label: {
                        Label(L("Підтвердити").s, systemImage: Biometrics.kind == .none ? "checkmark" : Biometrics.symbol)
                    }
                    .buttonStyle(InkButton()).disabled(busy || done)
                    if onToken != nil {
                        Button(L("Ввести код").s) { withAnimation(.smooth) { codeMode = true } }
                            .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.ink.opacity(0.75))
                            .frame(minHeight: 40)
                    }
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(busy)
        .sensoryFeedback(.success, trigger: done)
        .task(id: challengeId) { await watch() }
    }

    /// Підтвердили з пуша на іншому телефоні - оплата тут іде далі сама.
    private func watch() async {
        guard onToken != nil else { return }
        while !Task.isCancelled && !done {
            try? await Task.sleep(for: .seconds(2))
            guard !busy, let s = try? await model.api.tdsState(challengeId) else { continue }
            if s.status == "verified", let t = s.sessionToken { await finish(t); return }
            if s.status == "declined" { error = L("Платіж відхилено.").s; return }
            if s.status == "expired" { error = L("Час на підтвердження минув.").s; return }
        }
    }

    private func byBiometrics() async {
        busy = true; defer { busy = false }
        if Biometrics.kind != .none {
            guard await Biometrics.unlock(reason: L("Підтвердити платіж \(Format.amount(amount)) TAX").s) else { return }
        }
        do { await finish(try await model.api.tdsApprove(challengeId)) }
        catch { self.error = error.localizedDescription }
    }

    private func byCode() async {
        busy = true; defer { busy = false }
        do {
            let w: API.Wrapped<TdsCode> = try await model.api.post("3ds/verify", json: ["challenge_id": challengeId, "otp_code": otp])
            await finish(w.data.sessionToken)
        } catch { self.error = error.localizedDescription }
    }

    private struct TdsCode: Decodable { let sessionToken: String }

    private func finish(_ token: String) async {
        withAnimation(.smooth) { done = true }
        if let onToken {
            await onToken(token)
        } else {
            try? await Task.sleep(for: .milliseconds(700))
            onClose()
        }
    }

    private func decline() {
        Task {
            if !done { try? await model.api.tdsDecline(challengeId) }
            onClose()
        }
    }
}
