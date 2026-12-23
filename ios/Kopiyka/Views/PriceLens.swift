import AVFoundation
import SwiftUI
import Vision

// Ціна через камеру: наводиш на меню чи цінник, і поверх кожної ціни лягає сума у вибраній валюті.
// Торкнувся кількох - знизу їхня сума. Кадри розпізнаються на телефоні й ніде не лишаються.

struct PriceLens: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("fx.from") private var from = "EUR"
    @AppStorage("fx.to") private var to = "TAX"
    let book: RateBook
    /// Забрати суму в конвертер.
    let take: (Double, String) -> Void

    @State private var tags: [PriceTag] = []
    @State private var frame = CGSize(width: 9, height: 16)
    @State private var picked: Set<Int> = []
    @State private var still = false
    @State private var torch = false
    @State private var denied = false
    @State private var next = 0
    @State private var camera = PriceCamera()

    private var chosen: [PriceTag] { tags.filter { picked.contains($0.id) } }
    /// Сума вибраного; якщо в кадрі одна ціна, то вона.
    private var total: (Double, String)? {
        let list = chosen.isEmpty ? (tags.count == 1 ? tags : []) : chosen
        guard let cur = list.first?.currency else { return nil }
        let sum = list.reduce(0.0) { $0 + (book.turn($1.value, $1.currency, cur) ?? 0) }
        return (sum, cur)
    }

    var body: some View {
        ZStack {
            Theme.night.ignoresSafeArea()
            GeometryReader { g in
                ZStack(alignment: .topLeading) {
                    feed.frame(width: g.size.width, height: g.size.height)
                    ForEach(tags) { t in tag(t, in: g.size) }
                }
            }
            .ignoresSafeArea()
            VStack(spacing: 0) {
                bar
                Spacer()
                panel
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .sensoryFeedback(.selection, trigger: picked)
        .sensoryFeedback(.impact(weight: .medium), trigger: still)
        .task { await start() }
        .onChange(of: from) { _, v in camera.fallback(v) }
        .onDisappear { light(false); camera.stop() }
    }

    // MARK: Кадр

    @ViewBuilder private var feed: some View {
        #if DEBUG
        if let pic = Self.demo { Image(uiImage: pic).resizable().scaledToFill() } else { CameraFeed(session: camera.session, live: !still) }
        #else
        CameraFeed(session: camera.session, live: !still)
        #endif
    }

    /// Мітка лежить рівно на ціні: кадр заповнює екран, зайве зрізано порівну з боків.
    private func tag(_ t: PriceTag, in s: CGSize) -> some View {
        let k = max(s.width / frame.width, s.height / frame.height), w = frame.width * k, h = frame.height * k
        let b = CGRect(x: t.box.minX * w - (w - s.width) / 2, y: t.box.minY * h - (h - s.height) / 2, width: t.box.width * w, height: t.box.height * h)
        // однакові за висотою рядки дістають однакові мітки
        let even = tags.map(\.box.height).sorted()[tags.count / 2] * h, tall = abs(b.height / max(even, 1) - 1) < 0.4 ? even : b.height
        let on = picked.contains(t.id), size = min(max(tall * 0.9, 14), 40)
        return Button { pick(t) } label: {
            Text(book.turn(t.value, t.currency, to).map { RateBook.brief($0) } ?? "-")
                .font(Theme.mono(size, .bold)).tracking(-size * 0.03).lineLimit(1).fixedSize()
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, size * 0.4).frame(minWidth: b.width + 10).padding(.vertical, size * 0.18)
                .background(Theme.accent, in: .rect(cornerRadius: min(size * 0.36, 10), style: .continuous))
                .overlay { if on { RoundedRectangle(cornerRadius: min(size * 0.36, 10), style: .continuous).strokeBorder(.white, lineWidth: 3) } }
                .scaleEffect(on ? 1.08 : 1)
                .frame(minWidth: 44, minHeight: 34).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .position(x: b.midX, y: b.midY)
        .animation(reduce ? nil : .smooth(duration: 0.18), value: t.box)
        .transition(reduce ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
        .accessibilityLabel("\(RateBook.brief(t.value)) \(t.currency), \(book.turn(t.value, t.currency, to).map { RateBook.brief($0) } ?? "") \(to)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func pick(_ t: PriceTag) {
        freeze(true)
        withAnimation(reduce ? nil : .spring(response: 0.28, dampingFraction: 0.6)) { if picked.remove(t.id) == nil { picked.insert(t.id) } }
    }

    private func freeze(_ on: Bool) {
        guard on != still else { return }
        still = on; camera.hold(on)
        if !on { withAnimation(.easeOut(duration: 0.15)) { picked = [] } }
    }

    // MARK: Знизу

    private var panel: some View {
        VStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if denied {
                    Text(Tx("Камеру вимкнено", "Camera is off", "Камера выключена")).font(Theme.ui(19, .bold))
                    Spacer()
                    Button(L("Налаштування").s) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                        .font(Theme.ui(17, .bold)).foregroundStyle(Theme.accent)
                } else if let total {
                    Text("\(RateBook.brief(total.0)) \(total.1)").font(Theme.mono(17)).foregroundStyle(.white.opacity(0.66)).lineLimit(1)
                    Spacer(minLength: 8)
                    Button { take(total.0, total.1); dismiss() } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(book.turn(total.0, total.1, to).map { Format.amount($0) } ?? "-").font(Theme.mono(30, .bold)).tracking(-0.9).contentTransition(.numericText())
                            Text(to).font(Theme.ui(15, .bold)).foregroundStyle(.white.opacity(0.66))
                        }
                        .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(tags.isEmpty ? Tx("Наведіть на ціну", "Point at a price", "Наведите на цену") : Tx("Виберіть ціни", "Pick the prices", "Выберите цены")).font(Theme.ui(19, .bold))
                    Spacer()
                }
            }
            .frame(height: 40)
            HStack(spacing: 10) {
                choice($from, RateBook.all.filter { $0 != to && $0 != "TAX" })
                Image(systemName: "arrow.right").font(Theme.ui(15, .bold)).foregroundStyle(.white.opacity(0.5)).accessibilityHidden(true)
                choice($to, RateBook.all.filter { $0 != from })
                Spacer()
                Button { freeze(!still) } label: {
                    Image(systemName: still ? "play.fill" : "pause.fill").font(Theme.ui(19, .bold)).foregroundStyle(Theme.onAccent)
                        .frame(width: 64, height: 48).background(Theme.accent, in: .rect(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(still ? Tx("Далі", "Resume", "Дальше") : Tx("Зупинити кадр", "Freeze the picture", "Остановить кадр"))
            }
        }
        .padding(16)
        .background(Theme.bar, in: .rect(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12).padding(.bottom, 8)
        .animation(.easeOut(duration: 0.18), value: total?.0)
    }

    private func choice(_ v: Binding<String>, _ list: [String]) -> some View {
        Menu {
            Picker("", selection: v) { ForEach(list, id: \.self) { Text($0).tag($0) } }
        } label: {
            HStack(spacing: 6) {
                Text(v.wrappedValue).font(Theme.ui(17, .bold))
                Image(systemName: "chevron.up.chevron.down").font(Theme.ui(11, .bold)).opacity(0.6)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14).frame(height: 48)
            .background(.white.opacity(0.10), in: .rect(cornerRadius: 12, style: .continuous))
        }
    }

    private var bar: some View {
        HStack {
            glyph("xmark", L("Закрити").s) { dismiss() }
            Spacer()
            if AVCaptureDevice.default(for: .video)?.hasTorch == true {
                glyph(torch ? "flashlight.on.fill" : "flashlight.off.fill", Tx("Ліхтарик", "Torch", "Фонарик"), on: torch) { light(!torch) }
            }
        }
        .padding(.horizontal, 20).padding(.top, 12)
    }

    private func glyph(_ symbol: String, _ label: String, on: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Image(systemName: symbol).font(Theme.ui(17, .semibold)).foregroundStyle(on ? Theme.onAccent : .white)
                .frame(width: 48, height: 48)
                .background(on ? Theme.accent : Theme.night.opacity(0.72), in: .rect(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
    }

    // MARK: Камера

    private func start() async {
        #if DEBUG
        if let pic = Self.demo, let cg = pic.cgImage {
            frame = pic.size
            let cur = from
            let got = await Task.detached { PriceReader.read(VNImageRequestHandler(cgImage: cg), fallback: cur) }.value
            show(got)
            if let n = Int(ProcessInfo.processInfo.environment["KOPIYKA_LENS_PICK"] ?? "") { still = true; picked = Set(tags.prefix(n).map(\.id)) }
            return
        }
        #endif
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined { _ = await AVCaptureDevice.requestAccess(for: .video) }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { denied = true; return }
        camera.fallback(from)
        for await shot in camera.start() {
            guard !still else { continue }
            frame = shot.size
            show(shot.tags)
        }
    }

    private func show(_ got: [PriceTag]) {
        let now = PriceReader.follow(tags, got, next: &next)
        withAnimation(reduce ? nil : .smooth(duration: 0.2)) { tags = now }
    }

    private func light(_ on: Bool) {
        guard let d = AVCaptureDevice.default(for: .video), d.hasTorch, (try? d.lockForConfiguration()) != nil else { return }
        d.torchMode = on ? .on : .off
        d.unlockForConfiguration()
        torch = on
    }
}

/// Камера, що віддає ціни з кадру: новий кадр читається, коли дочитано попередній.
final class PriceCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    struct Shot: Sendable { let tags: [PriceTag], size: CGSize }

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "price.camera")
    private var out: AsyncStream<Shot>.Continuation?
    private var cur = "EUR", held = false, last = Date.distantPast

    func start() -> AsyncStream<Shot> {
        let (stream, c) = AsyncStream.makeStream(of: Shot.self, bufferingPolicy: .bufferingNewest(1))
        queue.async { [self] in
            out = c
            if session.inputs.isEmpty { build() }
            if !session.isRunning { session.startRunning() }
        }
        return stream
    }

    func stop() { queue.async { [self] in out?.finish(); out = nil; if session.isRunning { session.stopRunning() } } }
    func hold(_ on: Bool) { queue.async { [self] in held = on } }
    func fallback(_ c: String) { queue.async { [self] in cur = c } }

    private func build() {
        guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back), let input = try? AVCaptureDeviceInput(device: cam) else { return }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .hd1920x1080
        guard session.canAddInput(input) else { return }
        session.addInput(input)
        let o = AVCaptureVideoDataOutput()
        o.alwaysDiscardsLateVideoFrames = true
        o.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(o) else { return }
        session.addOutput(o)
        // кадри приходять уже вертикальними: ті самі частки, що й на екрані
        if let c = o.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        if (try? cam.lockForConfiguration()) != nil {
            if cam.isFocusModeSupported(.continuousAutoFocus) { cam.focusMode = .continuousAutoFocus }
            if cam.isAutoFocusRangeRestrictionSupported { cam.autoFocusRangeRestriction = .near }
            cam.unlockForConfiguration()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !held, out != nil, Date().timeIntervalSince(last) > 0.12, let px = CMSampleBufferGetImageBuffer(buffer) else { return }
        let tags = PriceReader.read(VNImageRequestHandler(cvPixelBuffer: px), fallback: cur)
        last = Date()
        out?.yield(Shot(tags: tags, size: CGSize(width: CVPixelBufferGetWidth(px), height: CVPixelBufferGetHeight(px))))
    }
}

/// Живе зображення. Пауза спиняє саме картинку, сеанс камери йде далі.
private struct CameraFeed: UIViewRepresentable {
    let session: AVCaptureSession
    let live: Bool

    final class Screen: UIView {
        override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> Screen {
        let v = Screen()
        v.preview.session = session
        v.preview.videoGravity = .resizeAspectFill
        return v
    }
    func updateUIView(_ v: Screen, context: Context) {
        if v.preview.connection?.isEnabled == !live { v.preview.connection?.isEnabled = live }
    }
}

#if DEBUG
extension PriceLens {
    /// KOPIYKA_LENS=demo: у симуляторі камери немає, замість неї намальоване меню. Розпізнавання справжнє.
    static let demo: UIImage? = {
        guard ProcessInfo.processInfo.environment["KOPIYKA_LENS"] == "demo" else { return nil }
        let r = ImageRenderer(content: LensMenu().frame(width: 540, height: 960)); r.scale = 2
        return r.uiImage
    }()
}

private struct LensMenu: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.36, green: 0.25, blue: 0.17), Color(red: 0.17, green: 0.11, blue: 0.08)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 22) {
                Text(verbatim: "Trattoria da Lupo").font(.custom("Georgia-Bold", size: 34)).frame(maxWidth: .infinity)
                Text(verbatim: "PRIMI").font(.custom("Georgia", size: 18)).tracking(4).frame(maxWidth: .infinity)
                row("Cacio e pepe", "12,00"); row("Carbonara", "13,50"); row("Amatriciana", "13,00"); row("Gnocchi al ragù", "14,50")
                Text(verbatim: "SECONDI").font(.custom("Georgia", size: 18)).tracking(4).frame(maxWidth: .infinity)
                row("Saltimbocca", "18,00"); row("Coda alla vaccinara", "19,50")
                Text(verbatim: "DOLCI").font(.custom("Georgia", size: 18)).tracking(4).frame(maxWidth: .infinity)
                row("Tiramisù", "€ 7")
            }
            .foregroundStyle(Color(red: 0.14, green: 0.10, blue: 0.08))
            .padding(30).background(Color(red: 0.96, green: 0.93, blue: 0.86)).rotationEffect(.degrees(-1.6)).padding(.horizontal, 62).offset(y: -40)
        }
    }
    private func row(_ a: String, _ b: String) -> some View {
        HStack { Text(verbatim: a); Spacer(); Text(verbatim: b) }.font(.custom("Georgia", size: 25))
    }
}
#endif
