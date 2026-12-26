import EdgeRouter
import Foundation
import Observation
import Security

/// Спільний стан застосунку: маршрутизатор, адреса навчального сервера, сесія, журнал для «Лабораторії».
@MainActor @Observable
final class AppModel {
    let router: EdgeRouter
    private let contextProvider = LiveContextProvider()

    var serverURL: URL {
        didSet { UserDefaults.standard.set(serverURL.absoluteString, forKey: "serverURL") }
    }
    private(set) var token: String? = Keychain.read("sandboxToken")
    private(set) var snapshot = RouterSnapshot()
    private(set) var decisions: [DecisionRecord] = []
    private(set) var feedback: [UUID: Bool] = [:]
    private(set) var context = DeviceContext()

    /// У симуляторі сервер на цьому ж Mac; на телефоні - навчальний банк на VPS.
    static var defaultServer: URL {
        #if targetEnvironment(simulator)
        URL(string: "http://localhost:5050")!
        #else
        URL(string: "https://bank.munister.com")!
        #endif
    }

    var api: API { API(baseURL: serverURL, token: token) }
    /// Банк відкрито кодом у цьому сеансі; скидається, коли застосунок іде у фон.
    var bankUnlocked = false
    /// PIN заданий: банк під замком, доки його не введуть. Екран PIN змінює це одразу, а не з наступного запуску.
    /// Відповідь сервера пам'ятаємо: без зв'язку замок лишається, а не зникає.
    var pinRequired = UserDefaults.standard.bool(forKey: "pinRequired") {
        didSet { UserDefaults.standard.set(pinRequired, forKey: "pinRequired") }
    }
    var signedIn: Bool { token != nil }
    /// Рахунок старий і ще не підтверджений через Google чи Apple: замість банку стоїть екран прив'язки.
    var linkRequired = false
    private(set) var identityOptions = IdentityOptions.saved
    /// Вкладка, на яку просять перейти з іншої (з досліду - до банку); RootView скидає її після переходу.
    var jumpTab: RootView.AppTab?
    /// A QR invoice to pay (scanned, or opened from a /pay/<code> link); RootView presents it once the bank is unlocked.
    var payCode: PayCode?
    /// Екран, який просять відкрити ззовні чи з іншої вкладки; RootView відкриває його, коли банк відімкнено.
    var route: AppRoute?
    /// Заклад, який показати на карті Рима одразу після відкриття (з пошуку).
    var romaPlace: Int?
    /// Переказ за посиланням «Отримати»: рахунок і сума вже заповнені.
    var payRequest: PayRequest?
    /// Головну не прокручено: під годинником нічне небо.
    var nightTop = false
    /// Екран поверх усього сам каже, чи світлий під ним годинник.
    var coverNight: Bool?
    /// Платіж, який просять підтвердити з пуша; RootView показує аркуш.
    var pushApproval: PushApproval?
    /// Екран, на який веде пуш чи рядок зі списку сповіщень; RootView відкриває його, коли банк відімкнено.
    var pushPage: PushPage?
    /// Bumped after a payment made outside the overview (QR), so the screens that show money reload.
    var syncTick = 0
    /// Коротка підказка над панеллю вкладок (див. `showToast`).
    var toast: String?
    var toastSymbol = "checkmark.circle.fill"
    @ObservationIgnored var toastTask: Task<Void, Never>?
    /// Повторне торкання вибраної вкладки.
    var retap: TabRetap?
    /// Є зв'язок (слухає систему) і чи відповів сервер на останнє оновлення.
    var online: Bool { NetworkMonitor.shared.online }
    var serverTrouble = false
    /// Скільки секунд у фоні банк ще лишається відкритим: 0 - зачиняється одразу.
    var lockDelay: Int = UserDefaults.standard.integer(forKey: "lockDelay") {
        didSet { UserDefaults.standard.set(lockDelay, forKey: "lockDelay") }
    }
    @ObservationIgnored var leftAt: Date?

    /// Згода надсилати текст (уже без особистих даних) мовній моделі на сервері.
    /// Правило App Store 5.1.2: передачу даних сторонньому ІІ треба пояснити й отримати дозвіл.
    var cloudAIAllowed: Bool = UserDefaults.standard.bool(forKey: "cloudAIAllowed") {
        didSet { UserDefaults.standard.set(cloudAIAllowed, forKey: "cloudAIAllowed") }
    }
    /// Відмикати банк Face ID / Touch ID замість PIN.
    var biometricsEnabled: Bool = UserDefaults.standard.bool(forKey: "biometricsEnabled") {
        didSet { UserDefaults.standard.set(biometricsEnabled, forKey: "biometricsEnabled") }
    }
    /// Останній телефон чи пошта, з якими входили: підставляємо на екрані входу.
    var lastIdentity: String = UserDefaults.standard.string(forKey: "lastIdentity") ?? "" {
        didSet { UserDefaults.standard.set(lastIdentity, forKey: "lastIdentity") }
    }

    /// Експертний режим: лабораторія, пояснення механізмів і журнал рішень. Вимкнений - чистий банк.
    var expert: Bool = UserDefaults.standard.bool(forKey: "expertMode") {
        didSet { UserDefaults.standard.set(expert, forKey: "expertMode") }
    }

    var consentAsked: Bool = UserDefaults.standard.bool(forKey: "consentAsked") {
        didSet { UserDefaults.standard.set(consentAsked, forKey: "consentAsked") }
    }

    /// Сервер для мовної моделі - лише зі згодою і після входу (ендпоінт захищений сесією банку).
    var cloudAI: API? { cloudAIAllowed && signedIn ? api : nil }

    /// Відскановане або вставлене: рахунок на оплату чи чиєсь «Отримати».
    func accept(_ raw: String) {
        if let r = PayLink.request(from: raw) { payRequest = r } else if let c = PayLink.code(from: raw) { payCode = PayCode(code: c) }
    }

    init() {
        let dir = URL.applicationSupportDirectory.appending(path: "EdgeRouter")
        let provider = contextProvider
        router = EdgeRouter(directory: dir) { await provider.snapshot() }
        serverURL = Self.savedServer
        #if DEBUG
        // simctl launch з SIMCTL_CHILD_KOPIYKA_SIGNED_OUT=1: застосунок як без входу (токен у Keychain лишається)
        if ProcessInfo.processInfo.environment["KOPIYKA_SIGNED_OUT"] == "1" { token = nil }
        #endif
    }

    private static var savedServer: URL {
        let saved = UserDefaults.standard.string(forKey: "serverURL").flatMap(URL.init(string:))
        // банк переїхав: збережена стара адреса означає новий дім
        return saved.flatMap { reachable($0) && $0.host() != "bank.munister.com.ua" ? $0 : nil } ?? defaultServer
    }

    /// Банк того, хто увійшов, коли моделі немає: пуш розбудив застосунок без екрана.
    static var savedAPI: API { API(baseURL: savedServer, token: Keychain.read("sandboxToken")) }

    /// Чи має сенс збережена адреса. На телефоні localhost, 127.0.0.1 і Mac у домашній мережі (.local)
    /// лишилися від старих збірок: телефон шукав би сервер сам у собі.
    static func reachable(_ url: URL) -> Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        let host = url.host() ?? ""
        return !(host == "localhost" || host == "127.0.0.1" || host == "::1" || host.hasSuffix(".local"))
        #endif
    }

    /// `proof` - підтвердження, з яким людина прийшла, але на її пошту вже був рахунок із паролем.
    func signIn(email: String, password: String, linking proof: IdentityProof? = nil) async throws {
        let session = try await api.login(email: email, password: password)
        // пароль правильний: невдала прив'язка не має лишати людину за дверима, повторити її можна в «Безпеці»
        let linked = if let proof { try? await API(baseURL: serverURL, token: session.token).link(proof) } else { nil as API.IdentityStatus? }
        adopt(session)
        if let linked { linkRequired = linked.linkRequired }
        lastIdentity = email.trimmingCharacters(in: .whitespaces)
    }

    func loadIdentityOptions() async {
        guard let o = try? await api.identityOptions(), o != identityOptions else { return }
        identityOptions = o
        o.save()
    }

    /// Прив'язка з екрана, що закриває банк; після неї екрани перечитують дані.
    func link(_ proof: IdentityProof) async throws {
        linkRequired = try await api.link(proof).linkRequired
        syncTick += 1
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Лише для налагодження в симуляторі: вхід за аргументами запуску
    /// `-debugLoginEmail <пошта> -debugLoginPassword <пароль>`. Пароль у збірку не потрапляє.
    func debugSignIn() async {
        let d = UserDefaults.standard
        guard let email = d.string(forKey: "debugLoginEmail"), let password = d.string(forKey: "debugLoginPassword") else { return }
        try? await signIn(email: email, password: password)
        bankUnlocked = true
        if let r = ProcessInfo.processInfo.environment["KOPIYKA_ROUTE"].flatMap(AppRoute.init(rawValue:)) { route = r }
    }
    #endif

    func register(name: String, phone: String, email: String, password: String) async throws {
        adopt(try await api.register(name: name, phone: phone, email: email, password: password))
        lastIdentity = email.trimmingCharacters(in: .whitespaces)
    }

    func signIn(_ proof: IdentityProof, claim: Bool = false) async throws {
        adopt(try await api.identityLogin(proof, claim: claim))
    }

    /// Новий пароль за кодом: сервер закриває всі старі сесії й одразу відкриває нову.
    func resetPassword(_ ticket: API.ResetTicket, code: String, newPassword: String) async throws {
        adopt(try await api.resetPassword(ticket, code: code, newPassword: newPassword))
    }

    private func adopt(_ session: API.Session) {
        linkRequired = session.linkRequired ?? false
        token = session.token
        Keychain.write("sandboxToken", session.token)
    }

    func deleteAccount() async throws {
        try await api.deleteAccount()
        signOut()
    }

    func signOut() {
        let api = self.api
        Task { await PushCenter.shared.forget(api) }
        pushApproval = nil
        pushPage = nil
        route = nil
        payRequest = nil
        token = nil
        linkRequired = false
        bankUnlocked = false
        pinRequired = false
        Keychain.write("sandboxToken", nil)
        ResponseCache.shared.clear()
        // чужих нагадувань та імен на телефоні не лишається
        Names.book = [:]
        Task { await Reminders.clear() }
    }

    func run<Input: Sendable, Output: Sendable>(
        _ task: TaskProfile, input: Input, executors: Executors<Input, Output>
    ) async throws -> Routed<Output> {
        defer { Task { await refresh() } }
        return try await router.run(task, input: input, executors: executors)
    }

    func feedback(_ id: UUID, correct: Bool) async {
        await router.feedback(id, correct: correct)
        await refresh()
    }

    func configure(_ change: @escaping @Sendable (inout RouterSnapshot) -> Void) async {
        await router.update(change)
        await refresh()
    }

    func refresh() async {
        snapshot = await router.snapshot
        context = await router.currentContext()
        (decisions, feedback) = await router.telemetry.load()
    }

    func resetLearning() async {
        await router.resetLearning()
        await router.telemetry.clear()
        await refresh()
    }
}

/// Токен навчального банку - у Keychain, як у справжньому застосунку.
enum Keychain {
    static func read(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ key: String, _ value: String?) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
        guard let value else { return }
        var add = q
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}

struct PayCode: Identifiable, Hashable { let code: String; var id: String { code } }
