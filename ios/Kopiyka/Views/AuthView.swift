import AuthenticationServices
import CryptoKit
import SwiftUI

/// Вітальний екран: картка в лаймовому сяйві, заголовок і три шляхи - Apple, новий акаунт, вхід.
/// Форми не тут: вхід відкривається аркушем, реєстрація - кроками по одному питанню.
struct AuthView: View {
    @Environment(AppModel.self) private var model
    /// Є, коли вхід відкрито зсередини застосунку: тоді його можна закрити й повернутися до лабораторії.
    var onClose: (() -> Void)?
    @State private var status: String?
    @State private var working = false
    @State private var nonce = ""
    @State private var signingIn = false
    @State private var signingUp = false
    @State private var server = false

    @State private var policy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                // довге натискання на знак - адреса навчального сервера; у звичайному вході її не видно
                MarkView(height: 26, color: .white)
                    .onLongPressGesture { server = true }
                Spacer()
                Menu {
                    ForEach(Lang.allCases) { l in
                        Button { Lang.set(l) } label: { Label(l.title, systemImage: Lang.current == l ? "checkmark" : "") }
                    }
                } label: {
                    Text(Lang.current.rawValue.uppercased())
                        .font(Theme.ui(13, .semibold)).tracking(1.2)
                        .foregroundStyle(Theme.ink.opacity(0.9))
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .accessibilityLabel(L("Мова").s)
                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(Theme.ui(14, .semibold)).foregroundStyle(Theme.ink)
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Закрити").s)
                } else {
                    GearButton()
                }
            }
            .padding(.top, 8)
            .rise(0)

            Spacer(minLength: 0)

            WelcomeCard()
                .frame(maxWidth: .infinity)
                .background { SoftOrb(color: Theme.accent.opacity(0.26), radius: 120, blur: 90) }
                .rise(1)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 8) {
                Text(Brand.name)
                    .font(Theme.ui(48, .bold)).tracking(-1.4)
                    .foregroundStyle(.white)
                Text(L("Рахунок і картка за хвилину").s)
                    .font(Theme.ui(style: .title3, .medium))
                    .foregroundStyle(Theme.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .rise(2)

            if let status {
                Label(status, systemImage: "exclamationmark.circle")
                    .font(Theme.ui(style: .subheadline))
                    .foregroundStyle(Theme.alert)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                    .transition(.opacity)
            }

            VStack(spacing: 10) {
                SignInWithAppleButton(.continue) { request in
                    nonce = Self.randomNonce()
                    request.requestedScopes = [.fullName, .email]
                    request.nonce = Self.sha256(nonce)
                } onCompletion: { result in
                    Task { await finishApple(result) }
                }
                .signInWithAppleButtonStyle(.white)
                .frame(height: 54)
                .clipShape(.capsule)
                .disabled(working)

                Button { signingUp = true } label: {
                    HStack(spacing: 8) {
                        Text(L("Створити акаунт").s)
                        Image(systemName: "arrow.right").font(Theme.ui(14, .bold))
                    }
                }
                .buttonStyle(InkButton())

                Button(L("Увійти телефоном або поштою").s) { signingIn = true }
                    .buttonStyle(AuthGlassButton())

                Button(PrivacyPolicy.heading) { policy = true }
                    .font(Theme.ui(style: .caption1)).foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .buttonStyle(.plain)
            }
            .padding(.top, 22)
            .rise(3)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .background { AuthBackdrop() }
        .animation(.smooth(duration: 0.2), value: status)
        .sheet(isPresented: $signingIn) { SignInSheet() }
        .sheet(isPresented: $signingUp) { SignUpFlow() }
        .sheet(isPresented: $server) { ServerSheet() }
        .sheet(isPresented: $policy) { PrivacyPolicyView() }
        .onAppear {
            #if DEBUG
            // демо-вхід для симулятора: simctl launch з SIMCTL_CHILD_KOPIYKA_DEMO_* одразу відкриває аркуш входу
            if ProcessInfo.processInfo.environment["KOPIYKA_DEMO_IDENTITY"] != nil { signingIn = true }
            #endif
        }
    }

    private func finishApple(_ result: Result<ASAuthorization, Error>) async {
        switch result {
        case .failure(let error):
            status = Self.appleMessage(error)
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else {
                status = L("Apple не віддала токен входу.").s
                return
            }
            // ім'я Apple віддає лише при першому вході
            let name = credential.fullName.flatMap {
                PersonNameComponentsFormatter.localizedString(from: $0, style: .default)
            }
            working = true
            defer { working = false }
            do {
                try await model.signInWithApple(identityToken: token, nonce: nonce, fullName: name)
            } catch {
                status = L("Сервер не прийняв вхід через Apple: \(error.localizedDescription)").s
            }
        }
    }

    /// Людське пояснення, чому Apple не пустила; nil - користувач сам закрив вікно.
    private static func appleMessage(_ error: Error) -> String? {
        guard let e = error as? ASAuthorizationError else { return "Apple: \(error.localizedDescription)" }
        switch e.code {
        case .canceled: return nil
        case .unknown:
            return L("Apple не відповіла (код 1000). Перевірте, що в Параметрах виконано вхід в Apple ID з двоетапною перевіркою, і спробуйте ще раз.").s
        case .notInteractive: return L("Apple не змогла показати вікно входу. Спробуйте ще раз.").s
        case .failed, .invalidResponse, .notHandled:
            return L("Apple не завершила вхід (код \(e.code.rawValue)). Спробуйте ще раз або увійдіть поштою.").s
        default: return L("Apple: код \(e.code.rawValue). \(e.localizedDescription)").s
        }
    }

    private static func randomNonce() -> String {
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
    }

    private static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Одна пряма чорна картка з гільйошем: без нахилу й поворотів.
struct WelcomeCard: View {
    private let look = CardLook(material: .solid, color: .black, pattern: .guilloche)

    var body: some View {
        // одна спокійна картка: без відблиску, що бігає, і без золотого сяйва під нею
        VirtualCardView(number: "•••• 2048", expiry: "09/29", holder: nil, design: .gold, look: look)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: Theme.hairline))
            .frame(width: 300)
    }
}

/// Вхід: телефон чи пошта й пароль на окремому аркуші.
struct SignInSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var identity = ""
    @State private var password = ""
    @State private var status: String?
    @State private var working = false
    @State private var forgot = false
    @State private var shakes = 0

    private var valid: Bool { !identity.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").font(Theme.ui(13, .semibold)).foregroundStyle(Theme.ink)
                                .frame(width: 40, height: 40)
                                .glassEffect(.regular.interactive(), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("Закрити").s)
                    }
                    .rise(0)

                    VStack(alignment: .leading, spacing: 10) {
                        AuthBadge(symbol: "person.crop.circle.fill")
                        Text(L("З поверненням").s)
                            .font(Theme.ui(34, .bold)).tracking(-0.8)
                        Text(L("Увійдіть у свій рахунок TaxTech").s)
                            .font(Theme.ui(style: .body)).foregroundStyle(Theme.muted)
                    }
                    .padding(.top, 8).padding(.bottom, 4)
                    .rise(1)

                    VStack(alignment: .leading, spacing: 16) {
                        AuthField(title: L("Телефон або пошта").s, placeholder: L("+380… або you@example.com").s, text: $identity,
                                  content: .username, keyboard: .emailAddress, plain: true)
                        VStack(alignment: .leading, spacing: 12) {
                            AuthField(title: L("Пароль").s, placeholder: L("Пароль").s, text: $password, secure: true,
                                      content: .password, submit: .go) { Task { await submit() } }
                            Button(L("Забули пароль?").s) { forgot = true }
                                .font(Theme.ui(style: .subheadline, .semibold))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .rise(2)

                    if let status {
                        Label(status, systemImage: "exclamationmark.circle")
                            .font(Theme.ui(style: .subheadline))
                            .foregroundStyle(Theme.alert)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .modifier(Shake(animatableData: CGFloat(shakes)))
                    }
                    Button { Task { await submit() } } label: {
                        HStack(spacing: 8) {
                            if working { ProgressView().tint(Theme.onAccent) }
                            Text(L("Увійти").s)
                            if !working { Image(systemName: "arrow.right").font(Theme.ui(14, .bold)) }
                        }
                    }
                    .buttonStyle(InkButton())
                    .disabled(!valid || working)
                    .padding(.top, 4)
                    .rise(3)
                }
                .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { AuthBackdrop(calm: true) }
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(.error, trigger: shakes)
            .sheet(isPresented: $forgot) { ForgotPasswordView(identity: identity) }
            .onAppear {
                if identity.isEmpty { identity = model.lastIdentity }
                #if DEBUG
                let env = ProcessInfo.processInfo.environment
                if let id = env["KOPIYKA_DEMO_IDENTITY"] { identity = id }
                if password.isEmpty, let pw = env["KOPIYKA_DEMO_PASSWORD"] { password = pw }
                #endif
            }
        }
        .presentationDetents([.large])
        .presentationBackground { AuthBackdrop(calm: true) }
        .presentationCornerRadius(34)
        .presentationDragIndicator(.hidden)
    }

    private func submit() async {
        guard valid, !working else { return }
        working = true
        defer { working = false }
        do {
            try await model.signIn(email: identity, password: password)
        } catch {
            let m = error.localizedDescription
            status = m.contains("Невірні облікові дані") ? L("Пароль або логін не підходять. Перевірте або відновіть пароль.").s : m
            withAnimation(.linear(duration: 0.4)) { shakes += 1 }
        }
    }
}

/// Реєстрація кроками: одне питання на екран, велике поле, «Далі».
struct SignUpFlow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var name = ""
    @State private var phone = "+380"
    @State private var email = ""
    @State private var password = ""
    @State private var status: String?
    @State private var working = false
    @FocusState private var focused: Bool

    private let steps = 4

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    ForEach(0..<steps, id: \.self) { i in
                        Capsule().fill(i <= step ? Theme.accent : Theme.line).frame(height: 4)
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: step)
                .padding(.top, 4)

                HStack(alignment: .center) {
                    AuthBadge(symbol: stepSymbol).id("s\(step)").transition(.scale.combined(with: .opacity))
                    Spacer()
                    Text("\(step + 1) / \(steps)").font(Theme.mono(13, .semibold)).foregroundStyle(Theme.muted)
                }
                .padding(.top, 24)

                Text(question).font(Theme.ui(32, .bold)).tracking(-1)
                    .padding(.top, 18)
                    .id("q\(step)")
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)))

                Group {
                    switch step {
                    case 0: bigField(L("Олена Коваленко").s, $name, .name)
                    case 1: bigField("+380 …", $phone, .telephoneNumber, keyboard: .phonePad)
                    case 2: bigField("you@example.com", $email, .emailAddress, keyboard: .emailAddress, plain: true)
                    default:
                        VStack(alignment: .leading, spacing: 14) {
                            SecureField(L("Щонайменше 8 символів").s, text: $password)
                                .textContentType(.newPassword)
                                .font(Theme.ui(24, .semibold))
                                .focused($focused)
                                .padding(.vertical, 10)
                                .overlay(alignment: .bottom) { Rectangle().fill(focused ? Theme.accent : Theme.line).frame(height: 2) }
                            if !password.isEmpty { PasswordStrength(password: password) }
                        }
                    }
                }
                .padding(.top, 26)

                if let status {
                    Label(status, systemImage: "exclamationmark.circle").font(Theme.ui(style: .subheadline))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Theme.alert.opacity(0.14), in: .rect(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(Theme.alert)
                        .padding(.top, 16)
                }

                Spacer()

                if step == steps - 1 {
                    Text(L("Створюючи акаунт, ви погоджуєтеся, що це навчальний банк: токени TAX не мають грошової цінності.").s)
                        .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).padding(.bottom, 12)
                }
                Button { Task { await next() } } label: {
                    HStack(spacing: 8) {
                        if working { ProgressView().tint(Theme.onAccent) }
                        Text(step == steps - 1 ? L("Створити акаунт").s : L("Далі").s)
                        if !working { Image(systemName: step == steps - 1 ? "checkmark" : "arrow.right").font(Theme.ui(14, .bold)) }
                    }
                }
                .buttonStyle(InkButton())
                .disabled(!stepValid || working)
            }
            .padding(24)
            .background { AuthBackdrop(calm: true) }
            .animation(.smooth(duration: 0.3), value: step)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { if step > 0 { step -= 1; status = nil } else { dismiss() } } label: {
                        Image(systemName: step > 0 ? "chevron.left" : "xmark")
                    }
                    .accessibilityLabel(step > 0 ? L("Назад").s : L("Закрити").s)
                }
            }
            .onAppear { focused = true }
            .onChange(of: step) { focused = true }
            .sensoryFeedback(.selection, trigger: step)
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(working)
    }

    private var question: String {
        [L("Як вас звати?").s, L("Ваш номер телефону").s, L("Пошта для входу").s, L("Придумайте пароль").s][step]
    }

    private var stepSymbol: String { ["person.fill", "phone.fill", "envelope.fill", "lock.fill"][step] }

    private var stepValid: Bool {
        switch step {
        case 0: name.trimmingCharacters(in: .whitespaces).count >= 2
        case 1: phone.filter(\.isNumber).count >= 12
        case 2:
            email.split(separator: "@").count == 2 && (email.split(separator: "@").last?.contains(".") ?? false) && !email.contains(" ")
        default: password.count >= 8
        }
    }

    private func bigField(_ placeholder: String, _ text: Binding<String>, _ content: UITextContentType,
                          keyboard: UIKeyboardType = .default, plain: Bool = false) -> some View {
        TextField(placeholder, text: text)
            .textContentType(content)
            .keyboardType(keyboard)
            .textInputAutocapitalization(plain ? .never : .words)
            .autocorrectionDisabled(plain)
            .font(Theme.ui(24, .semibold))
            .focused($focused)
            .submitLabel(.next)
            .onSubmit { Task { await next() } }
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) { Rectangle().fill(focused ? Theme.accent : Theme.line).frame(height: 2) }
    }

    private func next() async {
        guard stepValid, !working else { return }
        status = nil
        if step < steps - 1 { step += 1; return }
        working = true
        defer { working = false }
        do {
            try await model.register(name: name.trimmingCharacters(in: .whitespaces), phone: phone, email: email, password: password)
        } catch {
            status = error.localizedDescription
        }
    }
}

/// Адреса навчального сервера: окремий аркуш замість поля на головному екрані.
struct ServerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var server = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                AuthBadge(symbol: "server.rack")
                Text(L("Сервер").s).font(Theme.ui(30, .bold)).tracking(-0.8)
                Text(L("Застосунок працює з навчальним банком. За замовчуванням - публічний сервер; для занять у класі вкажіть адресу локального.").s)
                    .font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary)
                TextField("https://…", text: $server)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(Theme.mono(style: .body))
                    .padding(.horizontal, 16)
                    .frame(minHeight: 54)
                    .background(Theme.surface, in: .rect(cornerRadius: 16, style: .continuous))
                    .onSubmit(save)
                Button(L("Зберегти").s, action: save).buttonStyle(InkButton())
                Button(L("Повернути стандартний").s) { server = AppModel.defaultServer.absoluteString; save() }
                    .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity)
                Spacer()
            }
            .padding(24)
            .background { AuthBackdrop(calm: true) }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрити").s) { dismiss() } } }
            .onAppear { server = model.serverURL.absoluteString }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground { AuthBackdrop(calm: true) }
    }

    private func save() {
        if let url = URL(string: server.trimmingCharacters(in: .whitespaces)), url.scheme != nil, AppModel.reachable(url) {
            model.serverURL = url
            dismiss()
        }
    }
}

// MARK: Поля, надійність пароля, відновлення

/// Поле форми: підпис над рамкою, рамка темнішає у фокусі, око для пароля, підказка під полем.
struct AuthField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var secure = false
    var hint: String?
    var content: UITextContentType?
    var keyboard: UIKeyboardType = .default
    /// Без автокапіталізації й автовиправлення: пошта, логін, коди.
    var plain = false
    var submit: SubmitLabel = .next
    var onSubmit: (() -> Void)?
    @FocusState private var focused: Bool
    @State private var reveal = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).caption()
            HStack(spacing: 10) {
                Group {
                    if secure && !reveal {
                        SecureField(placeholder, text: $text)
                    } else {
                        TextField(placeholder, text: $text)
                    }
                }
                .textContentType(content)
                .keyboardType(keyboard)
                .textInputAutocapitalization(plain || secure ? .never : .words)
                .autocorrectionDisabled(plain || secure)
                .submitLabel(submit)
                .onSubmit { onSubmit?() }
                .focused($focused)
                if secure && !text.isEmpty {
                    Button { reveal.toggle(); focused = true } label: {
                        Image(systemName: reveal ? "eye.slash" : "eye").foregroundStyle(.secondary)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(reveal ? L("Сховати пароль").s : L("Показати пароль").s)
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, secure ? 8 : 16)
            .frame(minHeight: 54)
            .background(Theme.surface.opacity(0.9), in: .rect(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(focused ? AnyShapeStyle(Theme.accent) : (hint != nil ? AnyShapeStyle(Theme.accent.opacity(0.5)) : AnyShapeStyle(Theme.edge)),
                                  lineWidth: focused ? 1.4 : 0.9)
            )
            .shadow(color: focused ? Theme.accent.opacity(0.25) : .clear, radius: 12)
            .animation(.snappy(duration: 0.15), value: focused)
            if let hint {
                Text(hint).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.ink.opacity(0.75))
                    .transition(.opacity)
            }
        }
    }
}

/// Надійність пароля: чотири риски й перелік вимог, що вже виконані.
struct PasswordStrength: View {
    let password: String

    private var rules: [(String, Bool)] {
        [
            (L("8+ символів").s, password.count >= 8),
            (L("Літери й цифри").s, password.rangeOfCharacter(from: .letters) != nil && password.rangeOfCharacter(from: .decimalDigits) != nil),
            (L("Великі й малі").s, password.rangeOfCharacter(from: .uppercaseLetters) != nil && password.rangeOfCharacter(from: .lowercaseLetters) != nil),
            (L("Спецсимвол").s, password.rangeOfCharacter(from: CharacterSet.alphanumerics.union(.whitespaces).inverted) != nil),
        ]
    }

    private var score: Int {
        guard password.count >= 8 else { return password.isEmpty ? 0 : 1 }
        return min(4, rules.filter(\.1).count + (password.count >= 12 ? 1 : 0))
    }

    /// Від терракоти до лайму: колір слабкого пароля видно ще до того, як прочитаєш слово.
    private var tint: Color { [Theme.line, Theme.alert, Theme.amber, Theme.accent, Theme.income][score] }

    private var label: String {
        ["", L("Слабкий").s, L("Середній").s, L("Надійний").s, L("Дуже надійний").s][score]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(i < score ? tint : Theme.line).frame(height: 4)
                }
                Text(label).font(Theme.ui(style: .footnote, .semibold)).frame(width: 104, alignment: .trailing)
            }
            .animation(.snappy(duration: 0.2), value: score)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 6) {
                ForEach(rules, id: \.0) { rule in
                    Label(rule.0, systemImage: rule.1 ? "checkmark.circle.fill" : "circle")
                        .font(Theme.ui(style: .footnote))
                        .foregroundStyle(rule.1 ? Theme.accent : Color.secondary)
                }
            }
        }
    }
}

/// «Забули пароль?»: телефон чи пошта → код → новий пароль; після зміни одразу входимо.
struct ForgotPasswordView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var identity: String
    @State private var ticket: API.ResetTicket?
    @State private var code = ""
    @State private var newPassword = ""
    @State private var left = 0
    @State private var screen = Screen()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    AuthBadge(symbol: ticket == nil ? "key.fill" : "lock.rotation")
                    Text(ticket == nil ? L("Відновлення пароля").s : L("Новий пароль").s)
                        .font(Theme.ui(30, .bold)).tracking(-0.8)
                    if let ticket {
                        Text(ticket.demoCode == nil ? L("Код надіслано на \(ticket.sentTo). Він діє \(ticket.expiresIn / 60) хвилин.").s
                                                    : L("Код для \(ticket.sentTo) діє \(ticket.expiresIn / 60) хвилин.").s)
                            .foregroundStyle(.secondary)
                        if let demo = ticket.demoCode {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("Навчальний банк: SMS не надсилаємо").s).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                                    Text(demo).font(Theme.mono(24, .bold)).tracking(4)
                                }
                                Spacer()
                                Button(L("Вставити").s) { code = demo }
                                    .font(Theme.ui(style: .subheadline, .semibold))
                                    .padding(.horizontal, 14).frame(height: 36)
                                    .overlay(Capsule().stroke(Theme.ink.opacity(0.16), lineWidth: 1))
                                    .foregroundStyle(Theme.ink)
                                    .buttonStyle(.plain)
                            }
                            .padding(14)
                            .background(Theme.surface, in: .rect(cornerRadius: 16, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 7) {
                            Text(L("Код із 6 цифр").s).font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(.secondary)
                            TextField("000000", text: $code)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .font(Theme.mono(28, .semibold))
                                .tracking(6)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 60)
                                .background(Theme.surface, in: .rect(cornerRadius: 16, style: .continuous))
                                .onChange(of: code) { code = String(code.filter(\.isNumber).prefix(6)) }
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            AuthField(title: L("Новий пароль").s, placeholder: L("Щонайменше 8 символів").s, text: $newPassword,
                                      secure: true, content: .newPassword, submit: .done) { Task { await reset() } }
                            if !newPassword.isEmpty { PasswordStrength(password: newPassword) }
                        }
                        Button(L("Змінити пароль і увійти").s) { Task { await reset() } }
                            .buttonStyle(InkButton())
                            .disabled(code.count != 6 || newPassword.count < 8 || screen.busy)
                        HStack {
                            Text(left > 0 ? String(format: L("Повторно через %d:%02d").s, left / 60, left % 60) : L("Код не прийшов?").s)
                                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).monospacedDigit()
                            Spacer()
                            Button(L("Надіслати ще раз").s) { Task { await request() } }
                                .font(Theme.ui(style: .footnote, .semibold))
                                .foregroundStyle(Theme.accent)
                                .disabled(left > 0 || screen.busy)
                        }
                    } else {
                        Text(L("Вкажіть телефон або пошту акаунта. Надішлемо код, після нього задасте новий пароль, а всі старі сесії буде завершено.").s)
                            .foregroundStyle(.secondary)
                        AuthField(title: L("Телефон або пошта").s, placeholder: L("+380… або you@example.com").s, text: $identity,
                                  content: .username, keyboard: .emailAddress, plain: true, submit: .send) { Task { await request() } }
                        Button(L("Надіслати код").s) { Task { await request() } }
                            .buttonStyle(InkButton())
                            .disabled(identity.trimmingCharacters(in: .whitespaces).isEmpty || screen.busy)
                    }
                    if let e = screen.error {
                        Label(e, systemImage: "exclamationmark.circle").font(Theme.ui(style: .subheadline))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .foregroundStyle(Theme.alert)
                            .background(Theme.alert.opacity(0.14), in: .rect(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { AuthBackdrop(calm: true) }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
            .task(id: ticket?.resetId) {
                guard ticket != nil else { return }
                left = 60
                while left > 0 && !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    left -= 1
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground { AuthBackdrop(calm: true) }
        .animation(.smooth(duration: 0.25), value: ticket?.resetId)
    }

    private func request() async {
        await screen.run {
            ticket = try await model.api.forgotPassword(identity: identity.trimmingCharacters(in: .whitespaces))
            code = ""
        }
    }

    private func reset() async {
        guard let ticket, code.count == 6, newPassword.count >= 8 else { return }
        if await screen.run({ try await model.resetPassword(ticket, code: code, newPassword: newPassword) }) {
            model.lastIdentity = identity.trimmingCharacters(in: .whitespaces)
            dismiss()
        }
    }
}


// MARK: Тло, значок кроку, скляна кнопка

/// Тло входу: оливково-чорне з тихим лаймовим сяйвом зверху. Сітка градієнта нерухома, тож нічого не коштує на кадр.
struct AuthBackdrop: View {
    /// Спокійне тло для аркушів і форм: сяйво слабше.
    var calm = false

    var body: some View {
        let glow = Color(red: 0.21, green: 0.27, blue: 0.08).opacity(calm ? 0.55 : 1)
        let deep = Color(red: 0.07, green: 0.10, blue: 0.05).opacity(calm ? 0.6 : 1)
        let bg = Theme.bg
        MeshGradient(width: 3, height: 3,
                     points: [[0, 0], [0.5, 0], [1, 0], [0, 0.45], [0.55, 0.38], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                     colors: [bg, glow, bg, bg, deep, glow.opacity(0.6), bg, bg, bg])
            .background(bg)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

/// Значок над заголовком: символ лаймом на склі.
struct AuthBadge: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(Theme.ui(22, .semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: 56, height: 56)
            .glassEffect(.regular.tint(Theme.accent.opacity(0.12)), in: .circle)
            .accessibilityHidden(true)
    }
}

/// Другорядна дія на вході: капсула зі скла, що відгукується на дотик.
struct AuthGlassButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(style: .body, .medium))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .glassEffect(.regular.interactive(), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
