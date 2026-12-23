import AVFoundation
import SwiftUI
import VisionKit

/// The QR scanner: the camera under a night veil, a window with four lime corners that jump onto the code,
/// Lupo watching from behind the panel. Without a camera (or a permission) the code is typed or pasted.
/// Calls `found` with the invoice code.
struct QRScanView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    let found: (String) -> Void
    @State private var manual = ""
    @State private var typing = false
    @State private var camera = QRScanView.ready
    @State private var wrong = 0
    @State private var refused = false
    /// Where the recognised code is on the screen: the corners move there.
    @State private var hit: CGRect?
    @State private var breathe = false
    @State private var torch = false
    @FocusState private var focused: Bool

    private static var ready: Bool {
        #if DEBUG
        if demo { return true }
        #endif
        return DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    private var live: Bool { camera && !typing }

    var body: some View {
        ZStack {
            Theme.night.ignoresSafeArea()
            if live { viewfinder.transition(.opacity) }
            VStack(spacing: 0) {
                bar
                if live { Spacer(); panel } else { byHand }
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .statusBarHidden(live)
        .sensoryFeedback(.error, trigger: wrong)
        .sensoryFeedback(.impact(weight: .medium), trigger: hit != nil) { _, now in now }
        .task {
            guard !camera, DataScannerViewController.isSupported, AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined else { return }
            _ = await AVCaptureDevice.requestAccess(for: .video)
            withAnimation(.smooth) { camera = Self.ready }
        }
        .onDisappear { light(false) }
    }

    // MARK: The camera

    private var viewfinder: some View {
        GeometryReader { g in
            let side = min(g.size.width - 96, g.size.height * 0.38)
            let rest = CGRect(x: (g.size.width - side) / 2, y: g.size.height * 0.40 - side / 2, width: side, height: side)
            let rect = hit ?? rest.insetBy(dx: breathe ? 5 : 0, dy: breathe ? 5 : 0)
            ZStack {
                feed(rest)
                ScanWindow(rect: rect, corners: false).fill(Theme.night.opacity(0.62), style: FillStyle(eoFill: true))
                ScanWindow(rect: rect, corners: true).stroke(refused ? .white : Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .modifier(Shake(animatableData: CGFloat(wrong)))
            }
            .animation(.linear(duration: 0.35), value: wrong)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onAppear {
            guard !reduce else { return }
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) { breathe = true }
        }
    }

    @ViewBuilder private func feed(_ rest: CGRect) -> some View {
        #if DEBUG
        if Self.demo { ScanDemo { read($0, at: $1) } } else { QRCamera(onCode: read) }
        #else
        QRCamera(onCode: read)
        #endif
    }

    private func read(_ raw: String, at box: CGRect) {
        guard hit == nil else { return }
        guard let code = PayLink.code(from: raw) else {
            wrong += 1
            withAnimation(.smooth(duration: 0.2)) { refused = true }
            Task { try? await Task.sleep(for: .seconds(1.8)); withAnimation(.smooth) { refused = false } }
            return
        }
        withAnimation(reduce ? .easeOut(duration: 0.15) : .spring(response: 0.34, dampingFraction: 0.68)) { hit = box.insetBy(dx: -14, dy: -14) }
        // the corners land on the code before the bill opens
        Task { try? await Task.sleep(for: .milliseconds(520)); found(code) }
    }

    private func light(_ on: Bool) {
        guard let d = AVCaptureDevice.default(for: .video), d.hasTorch, (try? d.lockForConfiguration()) != nil else { return }
        d.torchMode = on ? .on : .off
        d.unlockForConfiguration()
        torch = on
    }

    // MARK: Controls

    private var bar: some View {
        HStack {
            glyph("xmark", L("Закрити").s) { dismiss() }
            Spacer()
            if live, AVCaptureDevice.default(for: .video)?.hasTorch == true || Self.showsTorch {
                glyph(torch ? "flashlight.on.fill" : "flashlight.off.fill", Tx("Ліхтарик", "Torch", "Фонарик"), on: torch) { light(!torch) }
                    .accessibilityAddTraits(torch ? .isSelected : [])
            } else if camera, typing {
                glyph("qrcode.viewfinder", Tx("Камера", "Camera", "Камера")) { focused = false; withAnimation(.smooth) { typing = false } }
            }
        }
        .padding(.horizontal, 20).padding(.top, 12)
    }

    private func glyph(_ symbol: String, _ label: String, on: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Image(systemName: symbol).font(Theme.ui(17, .semibold)).foregroundStyle(on ? Theme.onAccent : .white)
                .frame(width: 48, height: 48)
                .background(on ? Theme.accent : Theme.night.opacity(0.72), in: .rect(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 0.8))
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
    }

    private static let lupo: CGFloat = 150

    /// Lupo leans on the panel and looks up at the window; he smiles when the code is caught.
    private var panel: some View {
        let side = Self.lupo, head = side * 0.565
        return ZStack(alignment: .top) {
            LupoView(pose: .bust, joy: hit != nil, dusk: true, look: .init(x: -1, y: -1))
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 20)
            VStack(alignment: .leading, spacing: 16) {
                Text(refused ? Tx("Це не код TaxTech", "Not a TaxTech code", "Это не код TaxTech") : Tx("Наведіть на QR-код", "Point at the QR code", "Наведите на QR-код"))
                    .font(Theme.ui(22, .bold)).tracking(-0.4)
                    .contentTransition(.opacity)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Button { withAnimation(.smooth) { typing = true }; focused = true } label: {
                    Label(Tx("Ввести код", "Enter code", "Ввести код"), systemImage: "keyboard")
                }
                .buttonStyle(NightButton())
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.night, in: .rect(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.8))
            .padding(.top, head)
            HStack(spacing: side * 0.42) { paw(-1); paw(1) }
                .frame(width: side)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 20 + side * 0.025)
                .offset(y: head - side * 0.035)
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 12).padding(.bottom, 4)
    }

    private func paw(_ side: CGFloat) -> some View {
        Image(uiImage: LupoArt.image("dusk-grip")).resizable()
            .frame(width: Self.lupo * 0.19, height: Self.lupo * 0.13)
            .scaleEffect(x: side, y: 1)
            .accessibilityHidden(true)
    }

    // MARK: By hand

    private var good: Bool { PayLink.code(from: manual) != nil }

    /// No camera, or the client prefers to type: the code or the whole link, or the clipboard.
    private var byHand: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Tx("Код оплати", "Payment code", "Код оплаты")).font(Theme.ui(32, .bold)).tracking(-0.8).padding(.top, 26)
            HStack(spacing: 8) {
                TextField("", text: $manual, prompt: Text(verbatim: "/pay/…").foregroundStyle(.white.opacity(0.5)))
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    .submitLabel(.go)
                    .font(Theme.mono(20, .regular)).tint(Theme.accent)
                    .focused($focused)
                    .onSubmit(submit)
                    .accessibilityLabel(Tx("Код оплати", "Payment code", "Код оплаты"))
                if manual.isEmpty {
                    // the system paste button reads the clipboard without the "Allow paste?" prompt
                    PasteButton(payloadType: String.self) { items in
                        guard let s = items.first else { return }
                        Task { @MainActor in manual = s; submit() }
                    }
                    .buttonBorderShape(.roundedRectangle(radius: 8)).labelStyle(.titleAndIcon).tint(Theme.bar)
                }
            }
            .padding(.leading, 16).padding(.trailing, 10).frame(height: 60)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(refused ? Theme.accent : .white.opacity(focused ? 0.45 : 0.18), lineWidth: 1))
            .modifier(Shake(animatableData: CGFloat(wrong)))
            .animation(.linear(duration: 0.35), value: wrong)
            if refused {
                Text(Tx("Не схоже на код оплати.", "That does not look like a payment code.", "Не похоже на код оплаты."))
                    .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.accent)
            }
            if good {
                Button(Tx("Далі", "Next", "Далее"), action: submit).buttonStyle(InkButton())
                    .transition(.opacity.combined(with: .offset(y: 8)))
            }
            Spacer(minLength: 0)
            LupoView(pose: .bust, joy: good, dusk: true, look: .init(x: 0, y: -1))
                .frame(width: 330, height: 330)
                .frame(maxWidth: .infinity).frame(height: focused ? 0 : 240, alignment: .top)
                .opacity(focused ? 0 : 1)
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 20)
        .ignoresSafeArea(.container, edges: .bottom)
        .contentShape(.rect)
        .onTapGesture { focused = false }
        .animation(.smooth(duration: 0.25), value: good)
        .onChange(of: manual) { if !manual.isEmpty, good { refused = false } }
        .transition(.opacity)
    }

    private func submit() {
        if let c = PayLink.code(from: manual) { found(c) } else { wrong += 1; withAnimation(.smooth) { refused = true } }
    }
}

/// The quiet button of the night screens.
struct NightButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(style: .body, .semibold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 15)
            .background(.white.opacity(configuration.isPressed ? 0.18 : 0.11), in: .rect(cornerRadius: 12, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// The veil with a hole in it, or only the four corners of the hole. Both follow the same moving rectangle.
private struct ScanWindow: Shape {
    var rect: CGRect
    let corners: Bool

    var animatableData: CGRect.AnimatableData {
        get { rect.animatableData }
        set { rect.animatableData = newValue }
    }

    func path(in all: CGRect) -> Path {
        let r = min(28, rect.width * 0.14)
        guard corners else {
            var p = Path(all)
            p.addRoundedRect(in: rect, cornerSize: CGSize(width: r, height: r), style: .circular)
            return p
        }
        let arm = r + rect.width * 0.07
        var p = Path()
        for (x, y, dx, dy) in [(rect.minX, rect.minY, 1.0, 1.0), (rect.maxX, rect.minY, -1, 1), (rect.maxX, rect.maxY, -1, -1), (rect.minX, rect.maxY, 1, -1)] {
            p.move(to: CGPoint(x: x, y: y + dy * arm))
            p.addLine(to: CGPoint(x: x, y: y + dy * r))
            p.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: x + dx * r, y: y), radius: r)
            p.addLine(to: CGPoint(x: x + dx * arm, y: y))
        }
        return p
    }
}

/// VisionKit's live scanner, QR only: what it read and where the code is on the screen.
private struct QRCamera: UIViewControllerRepresentable {
    let onCode: (String, CGRect) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced,
                                           recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false,
                                           isPinchToZoomEnabled: true, isGuidanceEnabled: false, isHighlightingEnabled: false)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) { context.coordinator.onCode = onCode }

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) { vc.stopScanning() }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onCode: (String, CGRect) -> Void
        init(onCode: @escaping (String, CGRect) -> Void) { self.onCode = onCode }

        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case let .barcode(b) in items {
                guard let v = b.payloadStringValue else { continue }
                let q = [b.bounds.topLeft, b.bounds.topRight, b.bounds.bottomLeft, b.bounds.bottomRight]
                let xs = q.map(\.x), ys = q.map(\.y)
                onCode(v, CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!))
                return
            }
        }
    }
}

extension QRScanView {
    #if DEBUG
    /// KOPIYKA_SCAN=demo: the simulator has no camera, so a drawn bill lies under the window.
    fileprivate static let demo = ProcessInfo.processInfo.environment["KOPIYKA_SCAN"] == "demo"
    fileprivate static let showsTorch = demo
    #else
    fileprivate static let showsTorch = false
    #endif
}

#if DEBUG
private struct ScanDemo: View {
    let read: (String, CGRect) -> Void
    @State private var box = CGRect.zero

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.42, green: 0.30, blue: 0.20), Color(red: 0.20, green: 0.13, blue: 0.09)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 14) {
                Text(verbatim: "Caffè Greco").font(Theme.ui(20, .bold)).foregroundStyle(.black)
                Image(uiImage: Self.code).interpolation(.none).resizable().frame(width: 128, height: 128)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { box = $0 }
            }
            .padding(22).background(Color(white: 0.96)).rotationEffect(.degrees(-3)).offset(x: 14, y: -70)
        }
        .task {
            try? await Task.sleep(for: .seconds(Double(ProcessInfo.processInfo.environment["KOPIYKA_SCAN_AFTER"] ?? "") ?? 600))
            read(ProcessInfo.processInfo.environment["KOPIYKA_SCAN_CODE"] ?? "not a code", box)
        }
    }

    private static let code: UIImage = {
        let f = CIFilter(name: "CIQRCodeGenerator")!
        f.setValue(Data("https://bank.munister.com.ua/pay/demo".utf8), forKey: "inputMessage")
        return UIImage(cgImage: CIContext().createCGImage(f.outputImage!, from: f.outputImage!.extent)!)
    }()
}
#endif
