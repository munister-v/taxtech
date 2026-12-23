import SwiftUI
import VisionKit

// Pay by QR: scan a Roma Live code (or open its link), see the place and the amount, confirm with Face ID, 3-D Secure
// from 1000 TAX, get the receipt. The scanner falls back to typing or pasting the code when there is no camera or no
// permission (the simulator too); a payment the app cannot make can always be finished in the browser.

/// The scanner and its fallback. Calls `found` with the invoice code.
struct QRScanView: View {
    @Environment(\.dismiss) private var dismiss
    let found: (String) -> Void
    @State private var manual = ""
    @State private var typing = false
    @State private var wrong = false
    @State private var camera = DataScannerViewController.isSupported && DataScannerViewController.isAvailable

    var body: some View {
        NavigationStack {
            ZStack {
                if camera && !typing {
                    QRCamera { raw in
                        if let c = PayLink.code(from: raw) { found(c) } else { wrong = true }
                    }
                    .ignoresSafeArea()
                    frame
                } else {
                    fallback
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(L("Закрити").s) { dismiss() } }
                if camera {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(typing ? Tx("Камера", "Camera", "Камера") : Tx("Ввести код", "Enter code", "Ввести код")) { withAnimation(.smooth) { typing.toggle() } }
                    }
                }
            }
            .sensoryFeedback(.error, trigger: wrong)
        }
    }

    /// A quiet viewfinder: four corners and one line of text.
    private var frame: some View {
        VStack(spacing: 18) {
            Spacer()
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, dash: [44, 160], dashPhase: 22))
                .frame(width: 250, height: 250)
            Text(wrong ? Tx("Це не код TaxTech", "Not a TaxTech code", "Это не код TaxTech") : Tx("Наведіть на QR-код", "Point at the QR code", "Наведите на QR-код"))
                .font(Theme.ui(17, .semibold))
                .padding(.horizontal, 16).frame(height: 40)
                .glassCapsule()
            Spacer()
            Spacer()
        }
        .allowsHitTesting(false)
    }

    /// No camera (or no permission): the code or the whole link by hand, or from the clipboard.
    private var fallback: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(Tx("Код оплати", "Payment code", "Код оплаты")).font(.display(32, .medium)).tracking(-0.8).padding(.top, 12)
            Text(camera ? Tx("Код під QR або посилання /pay/…", "The code under the QR or the /pay/… link", "Код под QR или ссылка /pay/…")
                        : Tx("Камера недоступна. Вставте посилання /pay/… або код під QR.", "No camera here. Paste the /pay/… link or the code under the QR.", "Камера недоступна. Вставьте ссылку /pay/… или код под QR."))
                .foregroundStyle(.secondary)
            TextField("bank.munister.com.ua/pay/…", text: $manual)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                .font(Theme.mono(17, .regular))
                .padding(16).background(.ultraThinMaterial, in: .rect(cornerRadius: 12, style: .continuous))
                .onSubmit(submit)
            HStack(spacing: 10) {
                // the system paste button reads the clipboard without the "Allow paste?" prompt
                PasteButton(payloadType: String.self) { items in
                    guard let s = items.first else { return }
                    Task { @MainActor in manual = s; submit() }
                }
                .buttonBorderShape(.roundedRectangle(radius: 10)).labelStyle(.titleAndIcon).tint(Theme.gold).controlSize(.large)
                Button(Tx("Далі", "Next", "Далее"), action: submit)
                    .buttonStyle(InkButton()).disabled(PayLink.code(from: manual) == nil)
            }
            if wrong { Text(Tx("Не схоже на код оплати.", "That does not look like a payment code.", "Не похоже на код оплаты.")).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.alert) }
            Spacer()
        }
        .padding(.horizontal, 20)
        .screenBackground()
    }

    private func submit() {
        if let c = PayLink.code(from: manual) { found(c) } else { wrong.toggle() }
    }
}

/// VisionKit's live scanner, QR only, reporting the first payload it recognises.
private struct QRCamera: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced,
                                           recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false,
                                           isPinchToZoomEnabled: true, isGuidanceEnabled: false, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) { vc.stopScanning() }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var last = ""
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case let .barcode(b) in items {
                guard let v = b.payloadStringValue, v != last else { continue }
                last = v
                onCode(v)
                return
            }
        }
    }
}

/// One invoice: review, confirm, 3-D Secure, receipt. `done` runs after a payment so the screens behind refresh.
struct QRPayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let code: String
    var done: () async -> Void = {}

    enum Step: Equatable { case loading, review, paying, result, closed, failed(String) }
    @State private var step: Step = .loading
    @State private var inv: API.QRInvoice?
    @State private var me: API.CityMe?
    @State private var challenge: API.Challenge?
    @State private var otp = ""
    @State private var error: String?
    @State private var left = 0
    @State private var smile = false
    @State private var button = CGPoint.zero
    @State private var asked: API.Challenge?   // 3-D Secure waits until the smile screen has closed
    @State private var faceID = Biometrics.kind == .faceID
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                bar
                switch step {
                case .loading: ProgressView().frame(maxHeight: .infinity)
                case .failed(let msg): failed(msg).frame(maxHeight: .infinity, alignment: .top)
                default: if let inv { bill(inv) }
                }
            }
        }
        .lupoReceipt(step == .result && inv?.status == "paid" && !smile ? inv.map(slip) : nil) { dismiss() }
        .animation(.smooth(duration: 0.3), value: step)
        .task { await load() }
        .onReceive(tick) { _ in
            guard step == .review, left > 0, !smile else { return }
            left -= 1
            if left == 0 { step = .closed }
        }
        .sheet(item: $challenge) { c in
            PaymentConfirmSheet(challengeId: c.challengeId, amount: inv?.amount ?? 0, recipient: inv.map { "Roma · \($0.name)" } ?? "",
                                demoOtp: c.demoOtp, onToken: { t in challenge = nil; await pay(tds: t, skipBiometrics: true) }) { challenge = nil }
        }
        .fullScreenCover(isPresented: $smile, onDismiss: { if let a = asked { asked = nil; challenge = a } }) {
            SmilePayView(amount: inv?.amount ?? 0, name: inv?.name ?? "", origin: button) {
                await pay(tds: nil, smiled: true)
                guard let q = inv else { return .away }
                return q.status == "paid" ? .paid(slip(q)) : q.status == "declined" ? .declined : .away
            } close: {
                still { smile = false }
            } done: {
                dismiss()
            }
            .presentationBackground(.clear)
        }
        .sensoryFeedback(.success, trigger: inv?.status == "paid") { _, now in now && !smile }
        .sensoryFeedback(.error, trigger: inv?.status == "declined") { _, now in now && !smile }
    }

    /// The smile scene opens and closes with its own motion, so the system slide is switched off.
    private func still(_ change: () -> Void) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t, change)
    }

    // MARK: Screens

    private var bar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(Theme.ui(15, .semibold)).foregroundStyle(Theme.ink).frame(width: 44, height: 44).glassCircle()
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("Закрити").s)
            Spacer()
            if let inv, step == .review || step == .paying { timer(inv) }
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 14)
    }

    /// How long the code lives: a ring that runs out, the time inside.
    private func timer(_ q: API.QRInvoice) -> some View {
        let last = left <= 30
        return HStack(spacing: 8) {
            Text("\(left / 60):\(String(format: "%02d", left % 60))").font(Theme.mono(15)).monospacedDigit()
                .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: left)
            ZStack {
                Circle().stroke(Theme.line, lineWidth: 3)
                Circle().trim(from: 0, to: Double(left) / Double(max(q.expiresIn, 1)))
                    .stroke(last ? Theme.alert : Theme.bar, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90)).animation(.linear(duration: 1), value: left)
            }
            .frame(width: 20, height: 20)
        }
        .foregroundStyle(last ? Theme.alert : Theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Tx("Дійсний", "Valid for", "Действует") + " \(left / 60):\(String(format: "%02d", left % 60))")
    }

    /// The bill on paper; Lupo looks at it from behind the button.
    private func bill(_ q: API.QRInvoice) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                paper(q).padding(.horizontal, 20).rise(0)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paperHeight = $0 }
            }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
            .overlay(alignment: .bottom) { peek }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
            actions(q)
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 8)
                .background(alignment: .top) { Theme.bg.ignoresSafeArea(edges: .bottom) }
        }
    }

    @State private var paperHeight: CGFloat = 0
    @State private var room: CGFloat = 0

    /// Lupo fills the room between the bill and the button. With little room he stays away.
    @ViewBuilder private var peek: some View {
        let gap = room - paperHeight - 18
        if paperHeight > 0, gap > 120, step != .closed {
            let side = min(gap / 0.66, 460)
            LupoView(pose: .bust, hide: step == .result || short, look: .init(x: 0, y: -1))
                .frame(width: side, height: side)
                .offset(x: side * 0.025)
                .frame(height: side * 0.72, alignment: .top)
                .mask { Rectangle().padding(.horizontal, -200) }   // зрізає кнопка знизу, хвіст збоку вільний
                .rise(2)
                .allowsHitTesting(false)
        }
    }

    private var short: Bool { if let me, let inv { me.balance < inv.amount } else { false } }

    private func paper(_ q: API.QRInvoice) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: glyph(q.cat)).font(Theme.ui(20, .semibold)).foregroundStyle(Theme.accent)
                    .frame(width: 48, height: 48).background(Theme.bar, in: .rect(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(q.name).font(Theme.ui(20, .bold)).tracking(-0.3).lineLimit(2)
                    Text("\(category(q.cat)) · \(q.rione.isEmpty ? "Roma" : q.rione)").font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Digits.tight(Format.amount(q.amount), size: 64, tracking: -2)).font(Theme.mono(64)).monospacedDigit()
                Text("TAX").font(Theme.ui(19, .bold)).tracking(1).foregroundStyle(Theme.accentText)
            }
            .lineLimit(1).minimumScaleFactor(0.5).padding(.top, 16)
            Perforation().padding(.vertical, 16)
            if step == .result { if q.status == "declined" { declined(q) } }
            else if step == .closed { closed(q) }
            else if !model.signedIn { Text(Tx("Увійдіть у банк, щоб оплатити.", "Sign in to the bank to pay.", "Войдите в банк, чтобы оплатить.")).foregroundStyle(Theme.muted) }
            else { account(q) }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { PaperShape().fill(Theme.surface).overlay(PaperShape().stroke(Theme.line, lineWidth: 1)) }
    }

    /// Which card pays and what stays on it.
    private func account(_ q: API.QRInvoice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.bar).frame(width: 46, height: 30)
                    .overlay { MarkView(height: 14, color: Theme.accent) }
                Text(me.map { $0.cardLast4.map { "•• \($0)" } ?? $0.who } ?? "…").font(Theme.ui(17, .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                if let me {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(Format.amount(me.balance)).font(Theme.mono(17)).foregroundStyle(short ? Theme.alert : Theme.ink)
                        if !short { Text("→ " + Format.amount(me.balance - q.amount)).font(Theme.mono(14)).foregroundStyle(Theme.muted) }
                    }
                    .monospacedDigit()
                }
            }
            if short { Text(Tx("Бракує коштів на рахунку.", "Not enough on the account.", "Недостаточно средств.")).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.alert) }
        }
    }

    @ViewBuilder private func actions(_ q: API.QRInvoice) -> some View {
        VStack(spacing: 6) {
            if let error { Text(error).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.alert).frame(maxWidth: .infinity, alignment: .leading) }
            if step == .result || step == .closed {
                Button(Tx("Готово", "Done", "Готово")) { dismiss() }.buttonStyle(InkButton())
            } else if !model.signedIn {
                webButton
            } else if faceID {
                Button { still { smile = true } } label: {
                    Label(Tx("Сплатити усмішкою", "Pay with a smile", "Оплатить улыбкой"), systemImage: "faceid")
                }
                .buttonStyle(InkButton())
                .onGeometryChange(for: CGPoint.self) { let f = $0.frame(in: .global); return CGPoint(x: f.midX, y: f.midY) } action: { button = $0 }
                .disabled(step == .paying)
                Button(Tx("Без усмішки", "No smile", "Без улыбки")) { Task { await pay(tds: nil) } }
                    .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.ink2)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .disabled(step == .paying)
            } else {
                Button { Task { await pay(tds: nil) } } label: {
                    HStack(spacing: 8) {
                        if step == .paying { ProgressView().tint(Theme.onAccent) } else if model.biometricsEnabled { Image(systemName: Biometrics.symbol) }
                        Text(step == .paying ? Tx("Авторизація…", "Authorising…", "Авторизация…") : "\(L("Підтвердити").s) · \(Format.short(q.amount))")
                    }
                }
                .buttonStyle(InkButton())
                .disabled(step == .paying)
            }
        }
    }

    /// What the receipt prints.
    private func slip(_ q: API.QRInvoice) -> Slip {
        var lines: [Slip.Line] = []
        if let c = me?.cardLast4 { lines.append(.init(title: Tx("З рахунку", "From", "Со счёта"), value: "•• \(c)")) }
        if let b = q.newBalance ?? me?.balance { lines.append(.init(title: Tx("Баланс", "Balance", "Баланс"), value: Format.amount(b))) }
        if let a = q.authCode { lines.append(.init(title: Tx("Код авторизації", "Auth code", "Код авторизации"), value: a)) }
        if q.threeDs == true { lines.append(.init(title: "SCA", value: "3-D Secure")) }
        if let r = q.rrn { lines.append(.init(title: "RRN", value: r)) }
        return Slip(title: L("Оплачено").s, name: "\(q.name) · \(q.rione.isEmpty ? "Roma" : q.rione)", amount: q.amount, lines: lines, code: q.rrn)
    }

    private func declined(_ q: API.QRInvoice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Відхилено").s).font(Theme.ui(22, .bold)).foregroundStyle(Theme.alert)
            if let c = q.responseCode { row(Tx("Відповідь", "Response", "Ответ"), c + (q.message.map { " · \($0)" } ?? "")) }
            if let r = q.rrn { row("RRN", r) }
        }
    }

    private func closed(_ q: API.QRInvoice) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(q.status == "cancelled" ? Tx("Скасовано", "Cancelled", "Отменено") : q.status == "paid" ? L("Оплачено").s : Tx("Час вийшов", "Expired", "Истёк"))
                .font(Theme.ui(22, .bold))
            if q.status != "paid" { Text(Tx("Попросіть новий код.", "Ask for a new code.", "Попросите новый код.")).foregroundStyle(Theme.muted) }
        }
    }

    private func failed(_ msg: String) -> some View {
        VStack(spacing: 14) {
            LupoView(pose: .bust, look: .down).frame(width: 240).padding(.top, 40)
            Text(msg).font(Theme.ui(20, .semibold)).multilineTextAlignment(.center)
            Button(Tx("Ще раз", "Try again", "Ещё раз")) { Task { await load() } }.buttonStyle(InkButton())
            webButton
        }
        .padding(.horizontal, 20)
    }

    /// The fallback: the same invoice on the web page.
    private var webButton: some View {
        Button { openURL(PayLink.web(code, base: model.serverURL)) } label: {
            Label(Tx("Відкрити в браузері", "Open in the browser", "Открыть в браузере"), systemImage: "safari")
        }
        .buttonStyle(LineButton())
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k).foregroundStyle(.secondary); Spacer(); Text(v).font(Theme.mono(15, .regular)).monospacedDigit() }
            .font(Theme.ui(style: .subheadline))
    }

    // MARK: Work

    private func load() async {
        step = .loading
        do {
            let q = try await model.api.qrInvoice(code)
            inv = q
            left = q.expiresIn
            step = q.status == "pending" ? .review : (q.status == "paid" || q.status == "declined") ? .result : .closed
            if model.signedIn { me = try? await model.api.cityMe() }
            if faceID { await LupoArt.warm() }
            #if DEBUG
            if ProcessInfo.processInfo.environment["KOPIYKA_SMILE"] == "1", step == .review { try? await Task.sleep(for: .seconds(2)); still { smile = true } }
            #endif
        } catch let e as API.Failure where e.message.lowercased().contains("not found") {
            step = .failed(Tx("Код не знайдено.", "Code not found.", "Код не найден."))
        } catch {
            step = .failed(Tx("Немає зв'язку з банком.", "No connection to the bank.", "Нет связи с банком."))
        }
    }

    /// `smiled`: Face ID has already said yes on the smile screen.
    private func pay(tds: String?, skipBiometrics: Bool = false, smiled: Bool = false) async {
        guard let q = inv else { return }
        error = nil
        // Face ID before money leaves, when the client turned it on for the bank
        if model.biometricsEnabled && !skipBiometrics && !smiled && Biometrics.kind != .none {
            guard await Biometrics.unlock(reason: "\(L("Підтвердити").s) · \(Format.short(q.amount)) · \(q.name)") else { return }
        }
        step = .paying
        do {
            var r = try await model.api.qrConfirm(code, cardId: me?.cardId, tds: tds)
            if r.outcome == "sca_required" {
                let c = try await model.api.challenge(amount: q.amount, recipient: "Roma · \(q.name)")
                // усмішка вже підтвердила цю суму й отримувача через Face ID: другий раз не питаємо
                if smiled, let t = try? await model.api.tdsApprove(c.challengeId) {
                    r = try await model.api.qrConfirm(code, cardId: me?.cardId, tds: t)
                } else {
                    if smiled { asked = c } else { challenge = c }
                    step = .review
                    return
                }
            }
            inv = r
            step = r.status == "paid" || r.status == "declined" ? .result : .closed
            await done()
        } catch {
            self.error = error.localizedDescription
            step = .review
        }
    }

    private func glyph(_ c: String) -> String {
        switch c {
        case "cafe": "cup.and.saucer.fill"
        case "food": "fork.knife"
        case "bar": "wineglass.fill"
        case "shop": "bag.fill"
        case "stay": "bed.double.fill"
        case "culture": "building.columns.fill"
        case "money": "banknote.fill"
        case "health": "cross.fill"
        default: "mappin"
        }
    }

    private func category(_ c: String) -> String {
        switch c {
        case "cafe": Tx("Кава", "Coffee", "Кофе")
        case "food": Tx("Ресторан", "Restaurant", "Ресторан")
        case "bar": Tx("Бар", "Bar", "Бар")
        case "shop": Tx("Крамниця", "Shop", "Магазин")
        case "stay": Tx("Готель", "Hotel", "Отель")
        case "culture": Tx("Культура", "Culture", "Культура")
        case "money": Tx("Банк", "Bank", "Банк")
        case "health": Tx("Аптека", "Pharmacy", "Аптека")
        default: Tx("Місце", "Place", "Место")
        }
    }
}
