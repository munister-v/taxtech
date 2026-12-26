import AuthenticationServices
import SwiftUI

/// Знак Google чи Apple однакового розміру.
struct ProviderMark: View {
    let provider: IdentityProvider
    var size: CGFloat = 19

    var body: some View {
        Group {
            switch provider {
            case .google: Image("GoogleMark").resizable().scaledToFit()
            case .apple: Image(systemName: "apple.logo").resizable().scaledToFit().foregroundStyle(Theme.ink)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// «Продовжити з Google»: біла кнопка з кольоровим знаком, як просить Google, розміром із сусідню кнопку Apple.
struct GoogleButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ProviderMark(provider: .google)
                Text(L("Продовжити з Google").s).font(.system(size: 20, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.12))
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(.white, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(red: 0.455, green: 0.467, blue: 0.459), lineWidth: 1))
        }
        .buttonStyle(PressScale())
    }
}

/// Google (якщо сервер має ключ) і Apple. Повертає підтвердження або текст помилки.
struct IdentityButtons: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.webAuthenticationSession) private var web
    var disabled = false
    let done: (Result<IdentityProof, Error>) -> Void
    @State private var nonce = ""

    var body: some View {
        VStack(spacing: 10) {
            if !model.identityOptions.googleClient.isEmpty {
                GoogleButton {
                    Task {
                        do { done(.success(try await IdentitySignIn.google(client: model.identityOptions.googleClient, web: web))) } catch { finish(error) }
                    }
                }
                .transition(.opacity)
            }
            SignInWithAppleButton(.continue) { request in
                nonce = IdentitySignIn.randomNonce()
                IdentitySignIn.prepare(request, nonce: nonce)
            } onCompletion: { result in
                do {
                    guard let c = try result.get().credential as? ASAuthorizationAppleIDCredential else { return }
                    done(.success(try IdentitySignIn.proof(c, nonce: nonce)))
                } catch { finish(IdentitySignIn.appleError(error)) }
            }
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black).id(scheme)
            .frame(height: 54)
            .clipShape(.rect(cornerRadius: 10, style: .continuous))
        }
        .disabled(disabled)
        .opacity(disabled ? 0.6 : 1)
    }

    private func finish(_ error: Error) {
        if !(error is CancellationError) { done(.failure(error)) }
    }
}

/// Google чи Apple впізнали людину, але на цю пошту вже є рахунок із паролем.
struct TwinOffer: Identifiable, Sendable {
    let proof: IdentityProof
    let email: String
    let canClaim: Bool
    var id: String { email }

    init?(_ error: Error, proof: IdentityProof) {
        guard let f = error as? API.Failure, f.code == "link_existing", let email = f.email else { return nil }
        self.proof = proof
        self.email = email
        canClaim = f.canClaim
    }
}

/// Екран прив'язки поверх банку: з'являється, щойно сервер відповів, що рахунок не підтверджено.
/// PIN питаємо раніше: інакше чужа людина з відімкненим телефоном прив'язала б до рахунку свій Google.
struct LinkGate: ViewModifier {
    @Environment(AppModel.self) private var model
    let unlocked: Bool
    let opened: () -> Void
    private var shown: Bool { model.signedIn && model.linkRequired && unlocked }

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(shown)
            .overlay { if shown { LinkGateView().transition(.opacity) } }
            .animation(.smooth(duration: 0.35), value: shown)
            .onChange(of: model.linkRequired) { _, required in if !required { opened() } }
            .onReceive(NotificationCenter.default.publisher(for: .linkRequired).receive(on: RunLoop.main)) { _ in
                if model.signedIn { model.linkRequired = true }
            }
            // без цього екран показував би збережені суми й «Сервер не відповів», хоча входу вже немає
            .onReceive(NotificationCenter.default.publisher(for: .sessionEnded).receive(on: RunLoop.main)) { note in
                if let ended = note.object as? String, ended == model.token { model.signOut() }
            }
    }
}

/// Замість банку, доки старий рахунок не підтверджено: решту сервер однаково тримає закритою.
struct LinkGateView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var me: API.Me?
    @State private var status: String?
    @State private var working = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LupoTile(height: 150, look: .down).padding(.top, 28).rise(0)
                Text(L("Підтвердьте свій рахунок").s)
                    .font(Theme.ui(34, .bold)).tracking(-0.8).padding(.top, 28).rise(1)
                Text(L("Тепер кожен рахунок підтверджують через Google або Apple. Прив'яжіть один із них: гроші, картки й історія лишаються на місці, а входити стане швидше.").s)
                    .font(Theme.ui(style: .body)).foregroundStyle(Theme.muted).padding(.top, 10).rise(1)
                if let me {
                    HStack(spacing: 12) {
                        Image(systemName: "person").font(Theme.ui(17, .semibold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(DisplayName.of(me.fullName)).font(Theme.ui(style: .body, .semibold))
                            if let e = me.email { Text(e).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted) }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(Theme.surface, in: .rect(cornerRadius: 12, style: .continuous))
                    .padding(.top, 20)
                    .transition(.opacity)
                }
                if let status {
                    Label(status, systemImage: "exclamationmark.circle")
                        .font(Theme.ui(style: .subheadline)).foregroundStyle(Theme.alert).padding(.top, 16)
                }
                IdentityButtons(disabled: working) { result in Task { await link(result) } }
                    .padding(.top, 24).rise(2)
                Button(L("Увійти в інший рахунок").s) { model.signOut() }
                    .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.accentText)
                    .frame(maxWidth: .infinity, minHeight: 48).padding(.top, 8)
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { AuthBackdrop(calm: true) }
        .animation(.smooth(duration: 0.25), value: status)
        .animation(.smooth(duration: 0.25), value: me?.email)
        .accessibilityAddTraits(.isModal)
        .task { await model.loadIdentityOptions() }
        .task { await load() }
        .onChange(of: phase) { _, now in if now == .active { Task { await load() } } }
    }

    /// Прив'язати могли й на сайті: тоді екран прибирається сам.
    private func load() async {
        guard let fresh = try? await model.api.me() else { return }
        me = fresh
        if fresh.linkRequired == false { model.linkRequired = false; model.syncTick += 1 }
    }

    private func link(_ result: Result<IdentityProof, Error>) async {
        status = nil
        working = true
        defer { working = false }
        do { try await model.link(result.get()) } catch { status = error.localizedDescription }
    }
}

/// Безпека: що прив'язано до рахунку, з можливістю додати друге або прибрати зайве.
struct LinkedIdentitiesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var web
    @Environment(\.authorizationController) private var apple
    @Binding var status: API.IdentityStatus?
    @State private var error: String?
    @State private var working = false

    private var rows: [IdentityProvider] {
        IdentityProvider.allCases.filter { p in p == .apple || !model.identityOptions.googleClient.isEmpty || email(p) != nil }
    }
    private func email(_ p: IdentityProvider) -> String? { status?.linked.first { $0.provider == p }?.email }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Підтвердження рахунку").s).font(Theme.ui(style: .title3, .bold))
            Surface {
                VStack(spacing: 0) {
                    ForEach(rows) { p in
                        if p != rows.first { Rule() }
                        HStack(spacing: 14) {
                            ProviderMark(provider: p, size: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.title)
                                Text(email(p).map { $0.isEmpty ? L("Прив'язано").s : $0 } ?? L("Не прив'язано").s)
                                    .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer(minLength: 8)
                            if email(p) == nil {
                                action(L("Прив'язати").s) { try await model.api.link(proof(p)) }
                            } else if canUnlink {
                                action(L("Відв'язати").s) { try await model.api.unlink(p) }
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    }
                }
            }
            Text(error ?? L("Входьте будь-яким із прив'язаних: рахунок той самий.").s)
                .font(Theme.ui(style: .footnote)).foregroundStyle(error == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Theme.alert)).padding(.horizontal, 4)
        }
        .task { await model.loadIdentityOptions() }
    }

    /// Останнє підтвердження прибрати не можна, якщо без нього не ввійти.
    private var canUnlink: Bool {
        guard let status else { return false }
        return status.linked.count > 1 || (status.hasPassword && model.identityOptions.policy != .all)
    }

    private func proof(_ p: IdentityProvider) async throws -> IdentityProof {
        p == .google ? try await IdentitySignIn.google(client: model.identityOptions.googleClient, web: web) : try await IdentitySignIn.apple(apple)
    }

    private func action(_ title: String, _ run: @escaping () async throws -> API.IdentityStatus) -> some View {
        Button(title) {
            Task {
                working = true
                defer { working = false }
                do { status = try await run(); error = nil } catch is CancellationError {} catch { self.error = error.localizedDescription }
            }
        }
        .font(Theme.ui(style: .footnote, .semibold))
        .padding(.horizontal, 14).frame(height: 32)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.ink.opacity(0.16), lineWidth: 1))
        .foregroundStyle(Theme.ink)
        .buttonStyle(.plain)
        .disabled(working)
    }
}
