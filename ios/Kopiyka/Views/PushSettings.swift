import SwiftUI
import UserNotifications

/// Екран із пуша поверх вкладок: ліміти й регулярні платежі, безпека або налаштування сповіщень.
struct PushPageSheet: View {
    @Environment(\.dismiss) private var dismiss
    let page: PushPage

    var body: some View {
        NavigationStack {
            Group {
                switch page {
                case .limits: LimitsView()
                case .security: SecurityView()
                case .settings: PushSettingsView()
                case .operations, .cards: EmptyView()    // це вкладки, їх вибирає RootView
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрити").s) { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }
}

/// Які сповіщення приходять на телефон. Підтвердження платежів і нові входи не вимикаються.
struct PushSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var settings: API.PushSettings?
    @State private var status: UNAuthorizationStatus?
    @State private var error: String?
    @State private var testing = false

    private static let groups: [(id: String, title: String)] = [
        ("income", "Надходження"), ("recurring", "Регулярні платежі"), ("budget", "Ліміти витрат"), ("cards", "Дії з картками"),
    ]

    private var allowed: Bool { status == .authorized || status == .provisional || status == .ephemeral }

    var body: some View {
        LabForm {
            if status == .denied {
                Section {
                    Text(L("Сповіщення вимкнено в iPhone").s)
                    Button(L("Відкрити налаштування iPhone").s) {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .fontWeight(.semibold)
                }
            } else if status == .notDetermined {
                Section {
                    Button(L("Увімкнути сповіщення").s) {
                        Task { await PushCenter.shared.enable(); await readStatus() }
                    }
                    .fontWeight(.semibold)
                }
            }
            Section(L("Завжди").s) {
                always(L("Підтвердження платежів").s)
                always(L("Нові входи в акаунт").s)
            }
            if let settings {
                Section(L("На вибір").s) {
                    ForEach(Self.groups, id: \.id) { g in
                        Toggle(Translator.text(g.title, []), isOn: Binding(
                            get: { settings.groups[g.id] ?? true },
                            set: { on in
                                self.settings?.groups[g.id] = on
                                save { try await model.api.setPush(group: g.id, on: on) } undo: { self.settings?.groups[g.id] = !on }
                            }))
                    }
                }
                Section {
                    Toggle(L("Суми в сповіщеннях").s, isOn: Binding(
                        get: { settings.details },
                        set: { on in
                            self.settings?.details = on
                            save { try await model.api.setPushDetails(on) } undo: { self.settings?.details = !on }
                        }))
                }
            }
            if allowed, settings != nil {
                Section {
                    Button(L("Надіслати пробне").s) { Task { await test() } }.disabled(testing)
                }
            }
            if let error {
                Section {
                    Text(error).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                    if settings == nil { Button(Tx("Ще раз", "Retry", "Ещё раз")) { Task { await load() } } }
                }
            }
        }
        .labForm()
        .navigationTitle(L("Налаштування сповіщень").s)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: settings) { old, _ in old != nil }
        .task { await readStatus(); await load() }
        // повернулися з налаштувань iPhone: дозвіл міг змінитися
        .onChange(of: phase) { _, p in
            if p == .active { Task { await readStatus(); if allowed { await PushCenter.shared.enable() } } }
        }
    }

    private func always(_ title: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Image(systemName: "checkmark").font(Theme.ui(style: .footnote, .bold)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func readStatus() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func load() async {
        do { settings = try await model.api.pushSettings(); error = nil }
        catch { self.error = error.localizedDescription }
    }

    /// Перемикач уже стоїть на новому місці; не зберіглося - повертаємо його назад.
    private func save(_ call: @escaping () async throws -> Void, undo: @escaping () -> Void) {
        Task {
            do { try await call(); error = nil }
            catch { undo(); self.error = error.localizedDescription }
        }
    }

    private func test() async {
        testing = true; defer { testing = false }
        do {
            var sent = false
            if let token = PushCenter.shared.currentToken { sent = try await model.api.testPush(token: token) }
            error = sent ? nil : L("Телефон ще не отримує сповіщень. Спробуйте за хвилину.").s
        } catch { self.error = error.localizedDescription }
    }
}
