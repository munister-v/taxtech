import EdgeRouter
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @State private var showConsent = false
    @State private var selection = AppTab.overview
    private var pinRequired: Bool {
        get { model.pinRequired }
        nonmutating set { model.pinRequired = newValue }
    }
    @State private var pinKnown = false          // the server has said whether this account has a PIN
    @State private var invoice: PayCode?         // the invoice on screen; model.payCode is the one still waiting
    @State private var page: PushPage?           // екран із пуша поверх вкладок; model.pushPage - той, що ще чекає
    @State private var full: AppRoute?           // нічна сцена на весь екран
    @State private var aside: AppRoute?          // аркуш
    @State private var request: PayRequest?
    @State private var splash = true
    @State private var moreJump: MoreHub.Jump?
    @State private var visited: Set<AppTab> = []
    @State private var showScan = false
    @State private var keyboard = false
    @State private var barHidden = false
    @State private var grounded = false
    @State private var retapCount = 0
    @State private var recording = false

    enum AppTab: Hashable { case lab, overview, operations, cards, taxes, shop, more }

    private var tabs: [FloatingTabBar.Item] {
        if model.signedIn {
            return [
                .init(tab: .overview, symbol: "house"),
                .init(tab: .operations, symbol: "arrow.left.arrow.right"),
                .init(tab: .cards, symbol: "creditcard"),
                .init(tab: .taxes, symbol: "building.columns"),
                .init(tab: .more, symbol: "square.grid.2x2"),
            ]
        }
        return [.init(tab: .overview, symbol: "square.stack.3d.up")] + (model.expert ? [.init(tab: .lab, symbol: "flask")] : [])
    }

    /// Банк знову просить PIN. Відкритий рахунок на оплату повертається в чергу: він не має висіти поверх екрана PIN.
    private func lockBank() {
        if let invoice, pinRequired { model.payCode = invoice; self.invoice = nil }
        if let page, pinRequired { model.pushPage = page; self.page = nil }
        if pinRequired {
            if let r = full ?? aside { model.route = r; full = nil; aside = nil }
            if let q = request { model.payRequest = q; request = nil }
        }
        model.bankUnlocked = false
        Task { pinRequired = model.signedIn ? ((try? await model.api.hasPin()) ?? pinRequired) : false }
    }

    /// The home header is a night sky: the clock above it turns white.
    private var nightTop: Bool {
        model.nightTop && model.signedIn && !model.linkRequired && selection == .overview && !splash && (model.bankUnlocked || !pinRequired)
    }

    /// The bar stays away from the PIN screen and the keyboard.
    private var barVisible: Bool {
        !keyboard && !barHidden && !(model.signedIn && pinRequired && !model.bankUnlocked)
    }

    @ViewBuilder private func content(for tab: AppTab) -> some View {
        switch tab {
        case .overview: if model.signedIn { bank { OverviewView { selection = $0 } } } else { SandboxGate() }
        case .operations: bank { OperationsView() }
        case .cards: bank { CardsTab() }
        case .taxes: bank { TaxesView() }
        case .more: bank { MoreHub(jump: $moreJump) }
        case .lab: LabHome()
        case .shop: EmptyView()
        }
    }

    var body: some View {
        Group {
            if !model.signedIn && !model.expert {
                // без входу вкладка одна: окрема панель з єдиним «Home» лише заважає, тож TabView не показуємо
                SandboxGate()
            } else {
            ZStack {
                ForEach(tabs) { item in
                    if visited.contains(item.tab) || item.tab == selection {
                        content(for: item.tab)
                            .opacity(item.tab == selection ? 1 : 0)
                            .allowsHitTesting(item.tab == selection)
                            .accessibilityHidden(item.tab != selection)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.18), value: selection)
            // вниз по екрану - панель ховається, вгору - повертається
            .gesture(ScrollWatcher { move in
                guard abs(move.y) > abs(move.x) * 1.4, abs(move.y) > 30 else { return }
                let hide = move.y < 0
                if hide != barHidden { withAnimation(.smooth(duration: 0.3)) { barHidden = hide } }
            })
            .onChange(of: selection) { _, _ in withAnimation(.smooth) { barHidden = false } }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if barVisible {
                    FloatingTabBar(items: tabs, selection: $selection,
                                   onScan: model.signedIn ? { showScan = true } : nil,
                                   onPaste: model.signedIn ? { pastePayLink() } : nil,
                                   onRetap: { retapCount += 1; model.retap = TabRetap(tab: $0, n: retapCount); withAnimation(.smooth) { barHidden = false } },
                                   grounded: grounded)
                        .background { TabBarBackdrop() }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .modifier(KeyboardWatcher(shown: $keyboard))
            .onChange(of: selection, initial: true) { _, t in visited.insert(t) }
            .overlay(alignment: .bottom) {
                if let t = model.toast {
                    ToastView(text: t, symbol: model.toastSymbol)
                        .padding(.bottom, 96)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .sensoryFeedback(.success, trigger: t)
                        .allowsHitTesting(false)
                }
            }
            .fullScreenCover(isPresented: $showScan) {
                QRScanView { code in
                    showScan = false
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    // let the scanner close before the invoice sheet comes up
                    Task { try? await Task.sleep(for: .milliseconds(350)); model.accept(code) }
                }
            }
            .overlay(alignment: .top) { if selection == .shop { TopFade() } }
            }
        }
        .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.bottom < 1 } action: { grounded = $0 }
        .tint(Theme.accentText)
        .onChange(of: model.coverNight ?? (nightTop || (scheme == .dark && Look.current != .light && model.signedIn)), initial: true) { _, on in StatusBar.light = on }
        .animation(.smooth(duration: 0.45), value: model.signedIn)
        .animation(.smooth(duration: 0.35), value: model.bankUnlocked)
        // старий рахунок без Google чи Apple: поверх банку, але під заставкою запуску
        .modifier(LinkGate(unlocked: pinKnown && (!pinRequired || model.bankUnlocked), opened: showWaiting))
        .overlay { if splash { LaunchSplash { splash = false } } }
        .task(id: model.signedIn) {
            pinRequired = model.signedIn ? ((try? await model.api.hasPin()) ?? pinRequired) : false
            pinKnown = true
            showWaiting()
        }
        .onChange(of: model.jumpTab) { _, tab in
            guard let tab else { return }
            model.jumpTab = nil
            if model.signedIn && (tab == .shop || tab == .lab) {
                selection = .more
                moreJump = tab == .shop ? .shop : .lab
            } else {
                selection = tab
            }
        }
        .onChange(of: model.signedIn) { _, signedIn in
            if !signedIn { selection = .overview }
        }
        .onChange(of: model.expert) { _, on in
            if !on && selection == .lab { selection = .overview }
        }
        .onChange(of: phase) { _, p in
            switch p {
            case .background:
                model.leftAt = .now
                // без затримки банк зачиняється одразу; із затримкою - коли застосунок повернеться пізніше
                if model.lockDelay == 0 { lockBank() }
            case .active:
                let away = model.leftAt.map { Date.now.timeIntervalSince($0) } ?? 0
                model.leftAt = nil
                if model.lockDelay > 0, away >= Double(model.lockDelay) { lockBank() }
                // з фону після хвилини картина могла застаріти: оновлюємо без жесту
                if away > 60, model.signedIn { model.syncTick += 1 }
            default: break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in recording = ScreenCapture.isOn }
        .onAppear { recording = ScreenCapture.isOn }
        .overlay(alignment: .top) { if model.signedIn { ConnectionBanner() } }
        .animation(.smooth, value: model.online)
        .animation(.smooth, value: model.serverTrouble)
        // перемикач програм і запис екрана бачать завісу, а не суму
        .overlay {
            if model.signedIn && (phase != .active || recording) {
                PrivacyShield(recording: recording && phase == .active).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: phase)
        .onAppear {
            #if DEBUG
            // simctl launch з SIMCTL_CHILD_KOPIYKA_TAB=operations|cards|taxes|shop
            if ProcessInfo.processInfo.environment["KOPIYKA_EXPERT"] == "1" || ProcessInfo.processInfo.environment["KOPIYKA_EXPERIMENT"] != nil { model.expert = true }
            switch ProcessInfo.processInfo.environment["KOPIYKA_TAB"] {
            case "more": selection = .more
            case "lab": selection = .lab
            case "overview": selection = .overview
            case "operations": selection = .operations
            case "cards": selection = .cards
            case "taxes": selection = .taxes
            case "shop": selection = .more; moreJump = .shop
            default: break
            }
            #endif
            showConsent = !model.consentAsked
            #if DEBUG
            if ProcessInfo.processInfo.environment["KOPIYKA_SHOW_CONSENT"] == "1" { showConsent = true }
            #endif
        }
        .fullScreenCover(isPresented: $showConsent) { ConsentView() }
        // https://bank.munister.com/pay/<code> (universal link) or taxtech://pay/<code>: the invoice opens in the app
        .onOpenURL { url in
            if let r = AppRoute(url: url) { model.route = r } else { model.accept(url.absoluteString) }
        }
        // The invoice waits in model.payCode until the screen can take it: the splash is gone, the consent sheet is closed,
        // the PIN question is answered and the bank is unlocked. It used to be bound straight to the sheet, and on a cold
        // start the sheet came up before the PIN was known, was taken down a moment later, and took the code with it.
        .onChange(of: model.payCode) { _, _ in showWaiting() }
        .onChange(of: model.pushPage) { _, _ in showWaiting() }
        .onChange(of: model.route) { _, _ in showWaiting() }
        .onChange(of: model.payRequest) { _, _ in showWaiting() }
        .modifier(FlipToHide())
        .onChange(of: model.bankUnlocked) { _, open in
            // «Заблокувати зараз» натиснули на самому аркуші: він не має лишитися поверх PIN
            if !open, pinRequired { page = nil }
            showWaiting()
        }
        .onChange(of: pinRequired) { _, _ in showWaiting() }
        .onChange(of: splash) { _, _ in showWaiting() }
        .onChange(of: showConsent) { _, _ in showWaiting() }
        // дозвіл на сповіщення питаємо, коли банк уже відкрито, а не поверх привітання чи PIN
        .task(id: bankOpen) { if bankOpen { Names.fill((try? await model.api.contacts()) ?? model.api.cached("family-contacts", as: [API.Contact].self) ?? []); await PushCenter.shared.enable(); await Reminders.refresh(model.api) } }
        // торкання пуша «Підтвердіть платіж»: аркуш із Face ID поверх будь-якого екрана
        .sheet(item: Binding(get: { approvalReady ? model.pushApproval : nil },
                             // банк зачинився під відкритим аркушем: запит не губиться, а чекає на PIN
                             set: { if approvalReady { model.pushApproval = $0 } })) { a in
            PaymentConfirmSheet(challengeId: a.challengeId, amount: a.amount, recipient: a.recipient) { model.pushApproval = nil }
        }
        .sheet(item: $page) { PushPageSheet(page: $0) }
        .fullScreenCover(item: $full) { RouteScreen(route: $0) }
        .sheet(item: $aside) { RouteScreen(route: $0) }
        .sheet(item: $request) { RequestedTransfer(request: $0) }
        .sheet(item: $invoice) { p in
            QRPayView(code: p.code) { model.syncTick += 1 }
                .presentationDragIndicator(.visible)
        }
    }
}

/// Рух пальця по екрану, який лише спостерігають. DragGesture на спільному предку забирав торкання
/// в перемикачів на вкладках: вони не реагували ні на дотик, ні на протягування.
struct ScrollWatcher: UIGestureRecognizerRepresentable {
    let moved: (CGPoint) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.cancelsTouchesInView = false
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        if pan.state == .changed { moved(pan.translation(in: pan.view)) }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

extension RootView {
    /// Довге утримання кнопки QR: посилання на оплату з буфера обміну.
    func pastePayLink() {
        if let text = UIPasteboard.general.string, PayLink.known(text) {
            model.accept(text)
        } else {
            model.showToast(L("У буфері немає посилання на оплату").s, symbol: "doc.on.clipboard")
        }
    }

    /// Без Face ID власника на аркуші ніхто не перевіряє, тож запит чекає, доки банк відімкнуть PIN-кодом.
    private var approvalReady: Bool {
        model.signedIn && !model.linkRequired && pinKnown && (!pinRequired || model.bankUnlocked || Biometrics.kind != .none)
    }

    /// Банк на екрані: вхід є, PIN (якщо він заданий) введено, заставку й згоду закрито.
    private var bankOpen: Bool {
        model.signedIn && !model.linkRequired && pinKnown && (!pinRequired || model.bankUnlocked) && !showConsent && !splash
    }

    /// Рахунок на оплату й екран із пуша чекають, доки банк відкриється.
    func showWaiting() {
        guard pinKnown, !splash, !showConsent, !model.linkRequired, !pinRequired || model.bankUnlocked else { return }
        if let code = model.payCode, invoice == nil {
            model.payCode = nil
            invoice = code
        } else if let next = model.pushPage, model.signedIn {
            model.pushPage = nil
            Task {
                await Self.closeSheets()
                switch next {
                case .operations: selection = .operations; model.syncTick += 1
                case .cards: selection = .cards; model.syncTick += 1
                case .limits, .security, .settings: page = next
                }
            }
        } else if let next = model.payRequest, model.signedIn {
            model.payRequest = nil
            Task { await Self.closeSheets(); request = next }
        } else if let next = model.route, model.signedIn {
            model.route = nil
            Task {
                await Self.closeSheets()
                if next == .scan { showScan = true } else if next.full { full = next } else { aside = next }
            }
        }
    }

    /// Відкритий аркуш (профіль, переказ) закрив би собою екран, на який веде пуш.
    private static func closeSheets() async {
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        guard let root, root.presentedViewController != nil else { return }
        await withCheckedContinuation { c in root.dismiss(animated: true) { c.resume() } }
    }

    /// Банк відкривається кодом, якщо він задан; лабораторія кодом не закрита.
    @ViewBuilder func bank<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if pinRequired && !model.bankUnlocked { PinLockView() } else { content() }
    }
}

enum Format {
    static func money(_ v: Double) -> String {
        // валюта застосунку - навчальний токен TAX, не гривня; копійки лише якщо вони є, як на великих сумах
        short(v)
    }

    /// Число без «,00»: копійки лише якщо вони є, і тоді завжди дві цифри («350,50», не «350,5»).
    static func amount(_ v: Double) -> String {
        let whole = abs(v - v.rounded()) < 0.005
        return v.formatted(.number.precision(.fractionLength(whole ? 0 : 2)).locale(Lang.current.locale))
    }

    /// Сума без «,00»: копійки лише якщо вони є.
    static func short(_ v: Double) -> String { amount(v) + " TAX" }

    static func ms(_ v: Double) -> String {
        v < 10 ? String(format: L("%.1f мс").s, v) : v < 1000 ? L("\(Int(v)) мс").s : String(format: L("%.1f с").s, v / 1000)
    }

    static func ms(_ d: Duration) -> String {
        ms(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
    }

    static func joules(_ v: Double) -> String {
        v < 0.1 ? String(format: L("%.3f Дж").s, v) : String(format: L("%.2f Дж").s, v)
    }
}

/// Де виконалась задача і чому - простий текст під результатом.
struct RoutedNote: View {
    let record: DecisionRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(summary)
                .font(Theme.ui(style: .subheadline))
                .monospacedDigit()
            Text(Translator.server(record.reason))
                .font(Theme.ui(style: .footnote))
                .foregroundStyle(.secondary)
            LearnLink(.router).padding(.top, 4).expertOnly()
        }
    }

    var summary: String {
        var parts = [Translator.server(record.placement.title), Format.ms(record.latencyMs), Format.joules(record.energyJ)]
        if record.escalated { parts.append(L("телефон засумнівався").s) }
        if record.redactions > 0 { parts.append(L("замасковано \(record.redactions)").s) }
        return parts.joined(separator: ", ")
    }
}

/// «Правильно / ні» - відгук, з якого метод вчиться.
struct FeedbackButtons: View {
    @Environment(AppModel.self) private var model
    let id: UUID
    @State private var sent: Bool?

    var body: some View {
        HStack(spacing: 16) {
            Button { send(true) } label: { Image(systemName: sent == true ? "hand.thumbsup.fill" : "hand.thumbsup") }
                .accessibilityLabel(L("Правильно").s)
            Button { send(false) } label: { Image(systemName: sent == false ? "hand.thumbsdown.fill" : "hand.thumbsdown") }
                .accessibilityLabel(L("Неправильно").s)
        }
        .font(Theme.ui(style: .footnote))
        .foregroundStyle(.secondary)
        .buttonStyle(.borderless)
        .disabled(sent != nil)
    }

    private func send(_ correct: Bool) {
        sent = correct
        Task { await model.feedback(id, correct: correct) }
    }
}
