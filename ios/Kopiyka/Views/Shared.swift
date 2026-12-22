import EdgeRouter
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var showConsent = false
    @State private var selection = AppTab.overview
    @State private var pinRequired = false
    @State private var pinKnown = false          // the server has said whether this account has a PIN
    @State private var invoice: PayCode?         // the invoice on screen; model.payCode is the one still waiting
    @State private var splash = true
    @State private var moreJump: MoreHub.Jump?
    @State private var visited: Set<AppTab> = []
    @State private var showScan = false
    @State private var keyboard = false
    @State private var barHidden = false
    @State private var retapCount = 0
    @State private var recording = false

    enum AppTab: Hashable { case lab, overview, operations, cards, taxes, shop, more }

    private var tabs: [FloatingTabBar.Item] {
        if model.signedIn {
            var t: [FloatingTabBar.Item] = [
                .init(tab: .overview, symbol: "house"),
                .init(tab: .operations, symbol: "arrow.left.arrow.right"),
                .init(tab: .cards, symbol: "creditcard"),
                .init(tab: .taxes, symbol: "building.columns"),
            ]
            if Build.shop || model.expert { t.append(.init(tab: .more, symbol: "square.grid.2x2")) }
            return t
        }
        return [.init(tab: .overview, symbol: "square.stack.3d.up")] + (model.expert ? [.init(tab: .lab, symbol: "flask")] : [])
    }

    /// Банк знову просить PIN. Відкритий рахунок на оплату повертається в чергу: він не має висіти поверх екрана PIN.
    private func lockBank() {
        if let invoice, pinRequired { model.payCode = invoice; self.invoice = nil }
        model.bankUnlocked = false
        Task { pinRequired = model.signedIn ? ((try? await model.api.hasPin()) ?? pinRequired) : false }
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
            .simultaneousGesture(DragGesture(minimumDistance: 24).onChanged { v in
                guard abs(v.translation.height) > abs(v.translation.width) * 1.4 else { return }
                let hide = v.translation.height < -30
                if hide != barHidden, abs(v.translation.height) > 30 { withAnimation(.smooth(duration: 0.3)) { barHidden = hide } }
            })
            .onChange(of: selection) { _, _ in withAnimation(.smooth) { barHidden = false } }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if barVisible {
                    FloatingTabBar(items: tabs, selection: $selection,
                                   onScan: model.signedIn ? { showScan = true } : nil,
                                   onPaste: model.signedIn ? { pastePayLink() } : nil,
                                   onRetap: { retapCount += 1; model.retap = TabRetap(tab: $0, n: retapCount); withAnimation(.smooth) { barHidden = false } })
                        .background(alignment: .top) { TabBarBackdrop() }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .modifier(KeyboardWatcher(shown: $keyboard))
            .onChange(of: selection, initial: true) { _, t in visited.insert(t) }
            .overlay(alignment: .bottom) {
                if let t = model.toast {
                    ToastView(text: t, symbol: model.toastSymbol)
                        .padding(.bottom, 92)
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
                    Task { try? await Task.sleep(for: .milliseconds(350)); model.payCode = PayCode(code: code) }
                }
            }
            .overlay(alignment: .top) { if selection == .shop { TopFade() } }
            }
        }
        .tint(Theme.accentText)
        .animation(.smooth(duration: 0.45), value: model.signedIn)
        .animation(.smooth(duration: 0.35), value: model.bankUnlocked)
        .overlay { if splash { LaunchSplash { splash = false } } }
        .task(id: model.signedIn) {
            pinRequired = model.signedIn ? ((try? await model.api.hasPin()) ?? false) : false
            pinKnown = true
            showInvoiceIfReady()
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
        // https://bank.munister.com.ua/pay/<code> (universal link) or taxtech://pay/<code>: the invoice opens in the app
        .onOpenURL { url in
            if let c = PayLink.code(from: url.absoluteString) { model.payCode = PayCode(code: c) }
        }
        // The invoice waits in model.payCode until the screen can take it: the splash is gone, the consent sheet is closed,
        // the PIN question is answered and the bank is unlocked. It used to be bound straight to the sheet, and on a cold
        // start the sheet came up before the PIN was known, was taken down a moment later, and took the code with it.
        .onChange(of: model.payCode) { _, _ in showInvoiceIfReady() }
        .onChange(of: model.bankUnlocked) { _, _ in showInvoiceIfReady() }
        .onChange(of: pinRequired) { _, _ in showInvoiceIfReady() }
        .onChange(of: splash) { _, _ in showInvoiceIfReady() }
        .onChange(of: showConsent) { _, _ in showInvoiceIfReady() }
        // дозвіл на сповіщення питаємо, коли банк уже відкрито, а не поверх привітання чи PIN
        .task(id: model.signedIn && model.bankUnlocked && !showConsent && !splash) {
            if model.signedIn && model.bankUnlocked && !showConsent && !splash { await PushCenter.shared.enable() }
        }
        // торкання пуша «Підтвердіть платіж»: аркуш із Face ID поверх будь-якого екрана
        .sheet(item: Binding(get: { approvalReady ? model.pushApproval : nil },
                             // банк зачинився під відкритим аркушем: запит не губиться, а чекає на PIN
                             set: { if approvalReady { model.pushApproval = $0 } })) { a in
            PaymentConfirmSheet(challengeId: a.challengeId, amount: a.amount, recipient: a.recipient) { model.pushApproval = nil }
        }
        .sheet(item: $invoice) { p in
            QRPayView(code: p.code) { model.syncTick += 1 }
                .presentationDragIndicator(.visible)
        }
    }
}

extension RootView {
    /// Довге утримання кнопки QR: посилання на оплату з буфера обміну.
    func pastePayLink() {
        if let text = UIPasteboard.general.string, let c = PayLink.code(from: text) {
            model.payCode = PayCode(code: c)
        } else {
            model.showToast(L("У буфері немає посилання на оплату").s, symbol: "doc.on.clipboard")
        }
    }

    /// Без Face ID власника на аркуші ніхто не перевіряє, тож запит чекає, доки банк відімкнуть PIN-кодом.
    private var approvalReady: Bool {
        model.signedIn && pinKnown && (!pinRequired || model.bankUnlocked || Biometrics.kind != .none)
    }

    func showInvoiceIfReady() {
        guard let code = model.payCode, invoice == nil, pinKnown, !splash, !showConsent else { return }
        if pinRequired && !model.bankUnlocked { return }
        model.payCode = nil
        invoice = code
    }

    /// Банк відкривається кодом, якщо він задан; лабораторія кодом не закрита.
    @ViewBuilder func bank<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if pinRequired && !model.bankUnlocked { PinLockView() } else { content() }
    }
}

enum Format {
    static func money(_ v: Double) -> String {
        // валюта застосунку - навчальний токен TAX, не гривня
        v.formatted(.number.precision(.fractionLength(2)).locale(Lang.current.locale)) + " TAX"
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
