import CoreImage.CIFilterBuiltins
import SwiftUI
import UniformTypeIdentifiers

/// Що надруковано на чеку. Один чек на весь застосунок: оплата, переказ, обмін, термінал, історія, документи.
struct Slip: Equatable, Sendable {
    struct Line: Equatable, Identifiable, Sendable {
        let title: String, value: String
        /// Рахунок людини: у чеку торкання копіює його, а на картинці «Поділитися» його немає.
        var personal = false
        var id: String { title }
    }
    /// Перевірка в реєстрі документів: QR і код.
    struct Check: Equatable, Sendable { let url: String, code: String, serial: String? }
    enum Tone: Sendable { case good, wait, bad }

    /// Кому, де або що.
    var title: String
    var sub = ""
    var symbol = "arrow.up.right"
    var sign = ""
    var amount: Double?
    var unit = "TAX"
    /// «Оплачено», «Повернено», «Спір».
    var status: String
    var tone = Tone.good
    /// Знак у кружку статусу; порожній - за тоном.
    var mark: String?
    var lines: [Line] = []
    /// Номер операції: друкується штрих-кодом.
    var code: String?
    var check: Check?
    /// Код перевірки ще їде з сервера: місце під нього вже є, папір не стрибне.
    var checking = false
    /// `title` - ім'я людини чи закладу: у кружку його ініціали.
    var named = false

    var initials: String? { named ? Self.initials(title) : nil }

    static func initials(_ name: String) -> String? {
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "’" })
            // «l'Antico Moro» - це AM: артикль до назви не входить
            .map { w in w.count > 2 && w.first?.isLowercase == true && "'’".contains(w[w.index(after: w.startIndex)]) ? w.dropFirst(2) : w }
        let big = words.filter { $0.first?.isUppercase == true }
        let out = (big.isEmpty ? words : big).prefix(2).compactMap(\.first).map(String.init).joined()
        return out.isEmpty ? nil : out.uppercased()
    }
}

/// Папір: рівний верх із заокругленими кутами, унизу зубці від відривання.
struct PaperShape: Shape {
    var tooth: CGFloat = 7

    func path(in r: CGRect) -> Path {
        let c: CGFloat = 12, n = max(1, (r.width / (tooth * 2)).rounded()), w = r.width / n
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY - tooth))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.midX, y: r.minY), radius: c)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY - tooth), radius: c)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - tooth))
        for i in stride(from: n, to: 0, by: -1) {
            p.addLine(to: CGPoint(x: r.minX + w * (i - 0.5), y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + w * (i - 1), y: r.maxY - tooth))
        }
        p.closeSubpath()
        return p
    }
}

/// Лінія відриву: пунктир і два надрізи по краях паперу.
struct Perforation: View {
    /// Поле паперу, на краях якого стоять надрізи.
    var margin: CGFloat = 20
    private let hole: CGFloat = 18

    var body: some View {
        HStack(spacing: 4) {
            notch
            Line().stroke(Theme.line2, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])).frame(height: 1.5)
            notch
        }
        .padding(.horizontal, -margin - hole / 2)
    }

    /// Вирізає папір наскрізь: працює всередині `paper()`.
    private var notch: some View { Circle().frame(width: hole, height: hole).blendMode(.destinationOut) }

    private struct Line: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } }
    }
}

extension View {
    /// Папір чека: зубці внизу, водяний знак банку, надрізи від `Perforation`, тінь по контуру.
    func paper() -> some View {
        background {
            PaperShape().fill(Theme.surface)
                .overlay(alignment: .topTrailing) {
                    Image("Mark").renderingMode(.template).resizable().scaledToFit().frame(height: 250)
                        .foregroundStyle(Theme.ink.opacity(0.035)).offset(x: 62, y: -26)
                }
                .clipShape(PaperShape())
        }
        .compositingGroup()
        .shadow(color: Theme.night.opacity(0.22), radius: 0.6)
        .shadow(color: Theme.night.opacity(0.14), radius: 14, y: 8)
        .daylight()
    }
}

/// Статус у кутку чека: позначка в кружку й слово.
struct SlipStatus: View {
    let text: String
    var tone = Slip.Tone.good
    var mark: String?
    /// Позначка вже на місці.
    var on = true

    var body: some View {
        HStack(spacing: 7) {
            Text(text).font(Theme.ui(style: .subheadline, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(tone == .bad ? Theme.alert : Theme.ink)
            Image(systemName: mark ?? (tone == .good ? "checkmark" : tone == .wait ? "ellipsis" : "xmark"))
                .font(.system(size: 11, weight: .heavy)).foregroundStyle(tone == .good ? Theme.onAccent : tone == .wait ? Theme.ink2 : .white)
                .frame(width: 22, height: 22)
                .background(tone == .good ? Theme.accent : tone == .wait ? Theme.panel2 : Theme.alert, in: .circle)
                .scaleEffect(on ? 1 : 0.2)
        }
        .opacity(on ? 1 : 0)
        .accessibilityElement(children: .combine)
    }

    /// Позначка стає на місце з легким поштовхом.
    @MainActor static func land(_ on: @escaping () -> Void) async {
        let tap = UIImpactFeedbackGenerator(style: .light)
        tap.prepare()
        withAnimation(UIAccessibility.isReduceMotionEnabled ? .easeOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.6), on)
        tap.impactOccurred()
    }
}

/// Кружок чека: ініціали людини чи закладу, а де імені немає - знак операції.
struct SlipBadge: View {
    var initials: String?
    let symbol: String
    var size: CGFloat = 48
    var tint = Theme.accent.opacity(0.42)

    var body: some View {
        ZStack {
            if let initials { Text(initials).font(Theme.ui(size * 0.37, .bold)) } else { Image(systemName: symbol).font(Theme.ui(size * 0.39, .semibold)) }
        }
        .foregroundStyle(tint == Theme.accent ? Theme.onAccent : Theme.onPale)
        .frame(width: size, height: size).background(tint, in: .circle)
        .accessibilityHidden(true)
    }
}

/// «−» і «+» перед сумою: у моноширинному шрифті вони завширшки з цифру, тут короткі й на середині цифр.
private struct SignMark: View {
    let sign: String

    var body: some View {
        ZStack {
            Capsule().frame(width: 15, height: 4)
            if sign == "+" { Capsule().frame(width: 4, height: 15) }
        }
        .frame(width: 15, height: 15)
        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 17 }
        .accessibilityLabel(sign)
    }
}

/// Аркуш чека.
struct SlipPaper: View {
    let slip: Slip
    /// Місце під лапи, що тримають верхній край.
    var top: CGFloat = 20
    /// Позначка статусу вже на місці.
    var marked = true
    /// Копіює особистий рядок; nil - рядки просто текст.
    var copy: ((String) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                SlipBadge(initials: slip.initials, symbol: slip.symbol)
                Spacer(minLength: 0)
                SlipStatus(text: slip.status, tone: slip.tone, mark: slip.mark, on: marked)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(slip.title).font(Theme.ui(24, .bold)).tracking(-0.4).lineLimit(2).minimumScaleFactor(0.8)
                if !slip.sub.isEmpty {
                    Text(slip.sub).font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(Theme.muted).lineLimit(2)
                }
            }
            .padding(.top, 12)
            if let amount = slip.amount {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if !slip.sign.isEmpty { SignMark(sign: slip.sign).padding(.trailing, -4) }
                    Text(Digits.tight(Format.amount(amount), size: 52, tracking: -1.5)).font(Theme.mono(52)).monospacedDigit()
                    Text(slip.unit).font(Theme.ui(17, .bold)).tracking(1).foregroundStyle(Theme.accentText)
                }
                .foregroundStyle(slip.sign == "+" ? Theme.accentText : Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.5).padding(.top, 6)
                .accessibilityElement(children: .combine)
            }
            if !slip.lines.isEmpty {
                Perforation().padding(.vertical, 12)
                VStack(spacing: 10) { ForEach(slip.lines) { row($0) } }
            }
            if slip.check != nil || slip.checking {
                Perforation().padding(.vertical, 12)
                stub
            } else if let code = slip.code, let bars = SlipCode.bars(code) {
                Perforation().padding(.vertical, 12)
                VStack(spacing: 5) {
                    Image(uiImage: bars).interpolation(.none).resizable().frame(height: 38).accessibilityHidden(true)
                    Text(code).font(Theme.mono(12)).tracking(2.5).foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 20).padding(.top, top).padding(.bottom, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .paper()
    }

    @ViewBuilder private func row(_ l: Slip.Line) -> some View {
        let text = HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(l.title).foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            Text(l.value).font(Theme.mono(15)).monospacedDigit().multilineTextAlignment(.trailing)
            if l.personal, copy != nil { Image(systemName: "doc.on.doc").font(Theme.ui(12, .medium)).foregroundStyle(Theme.muted) }
        }
        .font(Theme.ui(style: .subheadline, .medium))
        .accessibilityElement(children: .combine)
        if l.personal, let copy {
            Button { copy(l.value) } label: { text.contentShape(.rect) }.buttonStyle(.plain)
                .accessibilityHint(Tx("Торкніться, щоб скопіювати", "Tap to copy", "Нажмите, чтобы скопировать"))
        } else { text }
    }

    /// Корінець із QR: код звіряють із реєстром банку.
    private var stub: some View {
        HStack(spacing: 16) {
            Group {
                if let c = slip.check, let qr = SlipCode.qr(c.url) {
                    Image(uiImage: qr).interpolation(.none).resizable().transition(.opacity)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel2)
                }
            }
            .frame(width: 92, height: 92)
            .accessibilityLabel(L("QR-код перевірки документа").s)
            VStack(alignment: .leading, spacing: 3) {
                Text(slip.check?.code ?? "TT-0000-0000-0000").font(Theme.mono(16, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                if let serial = slip.check?.serial ?? (slip.checking ? "0000 0000 0000 0000" : nil) {
                    Text(L("Електронний підпис").s).font(Theme.ui(style: .footnote, .medium)).foregroundStyle(Theme.muted).padding(.top, 5)
                    Text(serial).font(Theme.mono(13)).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .opacity(slip.check == nil ? 0 : 1)
            Spacer(minLength: 0)
        }
        .animation(.smooth(duration: 0.3), value: slip.check)
    }
}

/// Штрих-код і QR чорнилом чека. Готові картинки лишаються в пам'яті.
@MainActor private enum SlipCode {
    private static let context = CIContext()
    private static var cache: [String: UIImage] = [:]

    /// Справжній Code 128 з номера операції.
    static func bars(_ text: String) -> UIImage? {
        guard !text.isEmpty, let data = text.data(using: .ascii) else { return nil }
        return made("b" + text) {
            let f = CIFilter.code128BarcodeGenerator()
            f.message = data; f.quietSpace = 0; f.barcodeHeight = 8
            return f.outputImage
        }
    }

    static func qr(_ text: String) -> UIImage? {
        made("q" + text) {
            let f = CIFilter.qrCodeGenerator()
            f.message = Data(text.utf8); f.correctionLevel = "M"
            return f.outputImage
        }
    }

    private static func made(_ key: String, _ draw: () -> CIImage?) -> UIImage? {
        if let hit = cache[key] { return hit }
        let tint = CIFilter.falseColor()
        tint.inputImage = draw()
        tint.color0 = CIColor(color: UIColor(Theme.ink)); tint.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
        guard let out = tint.outputImage, let cg = context.createCGImage(out, from: out.extent) else { return nil }
        let img = UIImage(cgImage: cg)
        cache[key] = img
        return img
    }
}

/// Чек картинкою: нічний Рим, папір, знак банку. Особистих рядків на ній немає.
struct SlipPicture: Transferable, Sendable {
    let slip: Slip

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.png() }.suggestedFileName("TaxTech.png")
    }

    @MainActor func png() throws -> Data {
        var s = slip
        s.lines.removeAll(where: \.personal); s.checking = false
        let r = ImageRenderer(content: SlipPaper(slip: s).padding(.horizontal, 20).padding(.top, 118).padding(.bottom, 24)
            .overlay(alignment: .bottom) { Color.clear.frame(height: 1) }
            .slipNight(still: true).frame(width: 390))
        r.scale = 3
        guard let data = r.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}

extension View {
    /// Тло чека: купол над верхнім краєм паперу, місто з боків, далі рівна ніч.
    func slipNight(still: Bool = false) -> some View {
        background(alignment: .top) {
            RomeNight(still: still)
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.62), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                .visualEffect { c, g in c.offset(y: 122 - g.size.width * 0.46) }
        }
        .background(Theme.sky)
        .clipped()
    }
}

/// Екран чека: папір на нічному місті, під папером дії.
struct SlipScreen<Below: View>: View {
    let slip: Slip
    let close: () -> Void
    var copy: ((String) -> Void)?
    @ViewBuilder let below: Below

    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var laid = false
    @State private var marked = false
    /// 1 - папір під'їхав під хрестик, 2 - сума вже сховалася.
    @State private var under = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                SlipPaper(slip: slip, marked: marked, copy: copy)
                    .offset(y: laid || reduce ? 0 : 70).opacity(laid ? 1 : 0)
                below
            }
            .padding(.horizontal, 20).padding(.top, 118).padding(.bottom, 40)
            .frame(maxWidth: .infinity)
            .slipNight()
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: Int.self) { g in
            let y = g.contentOffset.y + g.contentInsets.top
            return y > 250 ? 2 : y > 36 ? 1 : 0
        } action: { _, v in withAnimation(.easeOut(duration: 0.18)) { under = v } }
        .background(Theme.sky.ignoresSafeArea())
        .overlay(alignment: .top) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(slip.title).font(Theme.ui(style: .body, .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                if let v = slip.amount { Text(slip.sign + Format.amount(v)).font(Theme.mono(17, .bold)).lineLimit(1) }
            }
            .foregroundStyle(.white).opacity(under == 2 ? 1 : 0)
            .padding(.leading, 78).padding(.trailing, 20)
            .frame(maxWidth: .infinity).frame(height: 56).padding(.top, 16).padding(.bottom, 6)
            .background(Theme.sky)
            .opacity(under > 0 ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
        }
        .overlay(alignment: .topLeading) {
            Button(action: close) {
                Image(systemName: "xmark").font(Theme.ui(17, .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Theme.night.opacity(0.82), in: .rect(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 0.8))
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("Закрити").s)
            .padding(.leading, 20).padding(.top, 22)
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .presentationBackground(Theme.sky)
        .task {
            withAnimation(reduce ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.82)) { laid = true }
            try? await Task.sleep(for: .milliseconds(reduce ? 100 : 430))
            await SlipStatus.land { marked = true }
        }
        .onChange(of: slip.status) {
            // статус змінився: стара позначка зникає, нова стає на її місце
            marked = false
            Task { try? await Task.sleep(for: .milliseconds(120)); await SlipStatus.land { marked = true } }
        }
    }
}

/// Дія під чеком: плитка на нічному тлі.
struct NightAction: View {
    let title: String, symbol: String
    var busy = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                if busy { ProgressView().tint(.white) } else { Image(systemName: symbol).font(Theme.ui(21, .semibold)) }
            }
            .frame(width: 58, height: 58)
            .background(.white.opacity(0.11), in: .rect(cornerRadius: 12, style: .continuous))
            Text(title).font(Theme.ui(style: .caption1, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }
}

struct SlipShare: View {
    let slip: Slip
    var body: some View {
        ShareLink(item: SlipPicture(slip: slip), preview: SharePreview(slip.title)) {
            NightAction(title: L("Поділитися").s, symbol: "square.and.arrow.up")
        }
        .buttonStyle(PressScale())
    }
}

/// Гроші пішли: Лупо тримає чек лапами. Тло дає екран, на якому він стоїть.
struct LupoReceipt: View {
    /// Де Лупо стояв до чека: лівий верхній кут і сторона його кадру.
    struct Seat: Equatable { var x: CGFloat, y: CGFloat, side: CGFloat }

    let slip: Slip
    /// nil - Лупо піднімається з-за нижнього краю разом із папером.
    var seat: Seat?
    /// Чек виїхав. Сцена оплати тримає його схованим, доки Лупо сміється.
    var out = true
    var grin = true
    let done: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var paper: CGFloat = 0
    @State private var shown = false
    @State private var paws = false
    /// Малий екран: чек без штрих-коду, щоб уміститися цілим.
    @State private var tight = false
    @State private var marked = false

    private var printed: Slip {
        var s = slip
        if tight { s.code = nil }
        return s
    }

    var body: some View {
        GeometryReader { g in
            let foot: CGFloat = 54 + 8
            let top = max(g.size.height - foot - 20 - paper, g.size.height * 0.2)
            let side = max(180, min((top + 4) / 0.64, g.size.width * 1.12))
            let base = seat?.side ?? side
            let place = Seat(x: g.size.width / 2 - 0.475 * side, y: top - 0.695 * side, side: side)
            let from = seat ?? Seat(x: place.x, y: g.size.height + 40, side: side)
            let now = shown ? place : from
            let paw = side * 0.17
            ZStack(alignment: .topLeading) {
                // Лупо ширший за екран: у шарі overlay він не розтягує решту
                Color.clear.overlay(alignment: .topLeading) {
                    LupoView(pose: .bust, grin: grin && (seat != nil || shown), bare: true)
                        .frame(width: base, height: base)
                        .scaleEffect(now.side / base, anchor: .topLeading)
                        .offset(x: now.x, y: now.y)
                }
                ScrollView {
                    SlipPaper(slip: printed, top: paw * 0.56, marked: marked)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                            paper = $0
                            if $0 > g.size.height * 0.8 - foot - 20 { tight = true }
                        }
                }
                .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
                // чек цілий: тінь під зубцями не обрізається рамкою прокрутки
                .scrollClipDisabled(paper <= g.size.height - foot - 20 - top + 1)
                .frame(height: max(0, min(paper, g.size.height - foot - 20 - top)))
                .padding(.horizontal, 20)
                .offset(y: shown ? top : g.size.height + 80)
                ForEach([-1, 1], id: \.self) { (k: CGFloat) in
                    Image(uiImage: LupoArt.image("grip")).resizable()
                        .frame(width: paw, height: paw * 0.683)
                        .scaleEffect(x: k, y: 1)
                        .offset(x: g.size.width / 2 + k * side * 0.27 - paw / 2, y: top - paw * (paws ? 0.24 : 0.02))
                        .opacity(paws ? 1 : 0)
                }
                .accessibilityHidden(true)
                HStack(spacing: 10) {
                    Button(Tx("Готово", "Done", "Готово"), action: done).buttonStyle(PlaneButton())
                    ShareLink(item: SlipPicture(slip: slip), preview: SharePreview(slip.title)) {
                        Image(systemName: "square.and.arrow.up").font(Theme.ui(18, .semibold)).foregroundStyle(Theme.onAccent)
                            .frame(width: 54, height: 54).background(Theme.ink.opacity(0.10), in: .rect(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(L("Поділитися").s)
                }
                    .padding(.horizontal, 20)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 8)
                    .opacity(paws ? 1 : 0)
                    .allowsHitTesting(paws)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .task(id: out) {
            guard out, !shown else { return }
            try? await Task.sleep(for: .milliseconds(60))   // висоту паперу вже виміряно
            withAnimation(reduce ? .easeOut(duration: 0.2) : .spring(response: 0.62, dampingFraction: 0.78)) { shown = true }
            try? await Task.sleep(for: .milliseconds(reduce ? 200 : 330))
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { paws = true }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            try? await Task.sleep(for: .milliseconds(260))
            await SlipStatus.land { marked = true }
        }
    }
}

extension View {
    /// Чек поверх аркуша, коли гроші пішли: лайм закриває форму разом із шапкою.
    func lupoReceipt(_ slip: Slip?, done: @escaping () -> Void) -> some View {
        accessibilityHidden(slip != nil).overlay {
            if let slip {
                LupoReceipt(slip: slip, done: done)
                    .background { Theme.accent.ignoresSafeArea() }
                    .transition(.opacity)
                    .onAppear { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
    }
}
