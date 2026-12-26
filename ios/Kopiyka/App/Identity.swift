import AuthenticationServices
import CryptoKit
import SwiftUI

/// Чим людина підтверджує, що рахунок її.
enum IdentityProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case google, apple
    var id: String { rawValue }
    var title: String { self == .google ? "Google" : "Apple" }
}

/// Підписаний токен Google чи Apple. Перевіряє його сервер, телефон лише передає.
struct IdentityProof: Sendable {
    let provider: IdentityProvider
    let token: String
    let nonce: String
    var name: String?
}

/// Що вміє сервер. Останню відповідь пам'ятаємо, щоб кнопки стояли на місцях одразу після запуску.
struct IdentityOptions: Codable, Equatable, Sendable {
    enum Policy: String, Codable, Sendable { case off, register, all }
    var googleClient = ""
    var policy = Policy.register

    static let key = "identityOptions"
    static var saved: IdentityOptions {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? IdentityOptions()
    }
    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }
}

extension Notification.Name {
    /// Сервер закрив рахунок до прив'язки Google чи Apple (відповідь із кодом link_required).
    static let linkRequired = Notification.Name("linkRequired")
    /// Сесію закрито на сервері: вийшли з іншого пристрою або забрали рахунок через Google. В об'єкті - її токен.
    static let sessionEnded = Notification.Name("sessionEnded")
}

// MARK: Сервер

extension API {
    struct IdentityStatus: Decodable, Sendable {
        struct Linked: Decodable, Sendable { let provider: IdentityProvider; let email: String }
        let linked: [Linked]
        let hasPassword: Bool
        let linkRequired: Bool
    }

    func identityOptions() async throws -> IdentityOptions {
        struct Client: Decodable { let ios: String }
        struct Answer: Decodable { let google: Client; let policy: IdentityOptions.Policy }
        let w: Wrapped<Answer> = try await send(request("auth/providers", method: "GET"))
        return IdentityOptions(googleClient: w.data.google.ios, policy: w.data.policy)
    }

    /// Вхід або реєстрація. `claim` - забрати рахунок на ту саму пошту без старого пароля.
    func identityLogin(_ p: IdentityProof, claim: Bool = false) async throws -> Session {
        var body: [String: Any] = ["identity_token": p.token, "nonce": p.nonce, "can_link": true, "claim": claim]
        if let name = p.name, !name.isEmpty { body["full_name"] = name }
        let w: Wrapped<Session> = try await post("auth/\(p.provider.rawValue)", json: body)
        return w.data
    }

    func identities() async throws -> IdentityStatus {
        let w: Wrapped<IdentityStatus> = try await send(request("auth/identities", method: "GET"))
        return w.data
    }

    @discardableResult func link(_ p: IdentityProof) async throws -> IdentityStatus {
        let w: Wrapped<IdentityStatus> = try await post("auth/identities/\(p.provider.rawValue)", json: ["identity_token": p.token, "nonce": p.nonce])
        return w.data
    }

    func unlink(_ p: IdentityProvider) async throws -> IdentityStatus {
        let w: Wrapped<IdentityStatus> = try await send(request("auth/identities/\(p.rawValue)", method: "DELETE"))
        return w.data
    }
}

// MARK: Google і Apple

/// Системні вікна входу. Скасування людиною - це `CancellationError`, його не показуємо як помилку.
@MainActor
enum IdentitySignIn {
    static func apple(_ controller: AuthorizationController) async throws -> IdentityProof {
        let nonce = randomNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        prepare(request, nonce: nonce)
        do { return try proof(try await controller.performRequest(request), nonce: nonce) } catch { throw appleError(error) }
    }

    static func prepare(_ request: ASAuthorizationAppleIDRequest, nonce: String) {
        request.requestedScopes = [.fullName, .email]
        request.nonce = sha256(nonce)
    }

    private static func proof(_ result: ASAuthorizationResult, nonce: String) throws -> IdentityProof {
        guard case .appleID(let c) = result else { throw API.Failure(message: L("Apple не віддала токен входу.").s) }
        return try proof(c, nonce: nonce)
    }

    static func proof(_ c: ASAuthorizationAppleIDCredential, nonce: String) throws -> IdentityProof {
        guard let token = c.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
            throw API.Failure(message: L("Apple не віддала токен входу.").s)
        }
        // ім'я Apple віддає лише при першому вході
        let name = c.fullName.flatMap { PersonNameComponentsFormatter.localizedString(from: $0, style: .default) }
        return IdentityProof(provider: .apple, token: token, nonce: nonce, name: name)
    }

    /// Людське пояснення, чому Apple не пустила.
    static func appleError(_ error: Error) -> Error {
        guard let e = error as? ASAuthorizationError else { return error }
        let text: String
        switch e.code {
        case .canceled: return CancellationError()
        case .unknown:
            text = L("Apple не відповіла (код 1000). Перевірте, що в Параметрах виконано вхід в Apple ID з двоетапною перевіркою, і спробуйте ще раз.").s
        case .notInteractive: text = L("Apple не змогла показати вікно входу. Спробуйте ще раз.").s
        case .failed, .invalidResponse, .notHandled:
            text = L("Apple не завершила вхід (код \(e.code.rawValue)). Спробуйте ще раз або увійдіть поштою.").s
        default: text = L("Apple: код \(e.code.rawValue). \(e.localizedDescription)").s
        }
        return API.Failure(message: text)
    }

    /// Вхід у системному вікні браузера за схемою для застосунків (код + PKCE): секрету в застосунку немає,
    /// а перехоплений код без `verifier` нічого не вартий.
    static func google(client: String, web: WebAuthenticationSession) async throws -> IdentityProof {
        let nonce = randomNonce(), verifier = randomNonce(), state = randomNonce()
        let scheme = "com.googleusercontent.apps." + client.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        let back = scheme + ":/oauth2redirect"
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        let page = authPage.appending(queryItems: [
            .init(name: "client_id", value: client), .init(name: "redirect_uri", value: back), .init(name: "response_type", value: "code"),
            .init(name: "scope", value: "openid email profile"), .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"), .init(name: "state", value: state), .init(name: "nonce", value: sha256(nonce)),
            .init(name: "prompt", value: "select_account"), .init(name: "hl", value: Lang.current.rawValue),
        ])
        let answer: URL
        do { answer = try await web.authenticate(using: page, callback: .customScheme(scheme), additionalHeaderFields: [:]) }
        catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin { throw CancellationError() }
        let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func item(_ n: String) -> String? { items.first { $0.name == n }?.value }
        if item("error") == "access_denied" { throw CancellationError() }
        guard item("state") == state, let code = item("code") else { throw API.Failure(message: L("Google не завершив вхід. Спробуйте ще раз.").s) }

        var r = URLRequest(url: tokenPage)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [.init(name: "client_id", value: client), .init(name: "code", value: code), .init(name: "code_verifier", value: verifier),
                           .init(name: "grant_type", value: "authorization_code"), .init(name: "redirect_uri", value: back)]
        r.httpBody = Data((form.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        struct Answer: Decodable { let id_token: String }
        let (data, _) = try await URLSession.shared.data(for: r)
        guard let token = try? JSONDecoder().decode(Answer.self, from: data).id_token else {
            throw API.Failure(message: L("Google не завершив вхід. Спробуйте ще раз.").s)
        }
        return IdentityProof(provider: .google, token: token, nonce: nonce)
    }

    private static var authPage: URL { debugGoogle?.appending(path: "auth") ?? URL(string: "https://accounts.google.com/o/oauth2/v2/auth")! }
    private static var tokenPage: URL { debugGoogle?.appending(path: "token") ?? URL(string: "https://oauth2.googleapis.com/token")! }
    /// Лише в симуляторі: підставний Google для перевірки всього шляху без справжнього акаунта.
    private static var debugGoogle: URL? {
        #if DEBUG && targetEnvironment(simulator)
        ProcessInfo.processInfo.environment["KOPIYKA_GOOGLE"].flatMap(URL.init(string:))
        #else
        nil
        #endif
    }

    static func randomNonce() -> String {
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
    }

    private static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
