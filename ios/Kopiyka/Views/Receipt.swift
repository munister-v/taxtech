import CoreImage.CIFilterBuiltins
import SwiftUI

/// Що надруковано на чеку.
struct Slip: Equatable {
    struct Line: Equatable, Identifiable {
        let title: String, value: String
        var id: String { title }
    }

    var title: String
    var name: String
    var amount: Double
    var unit = "TAX"
    var lines: [Line] = []
    /// Номер операції: друкується штрих-кодом.
    var code: String?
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

/// Лінія відриву на папері.
struct Perforation: View {
    var body: some View {
        Line().stroke(Theme.line2, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])).frame(height: 1.5)
    }

    private struct Line: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } }
    }
}

/// Аркуш чека.
struct SlipPaper: View {
    let slip: Slip
    /// Місце під лапи, що тримають верхній край.
    var top: CGFloat = 20

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(slip.title).font(Theme.ui(22, .bold)).tracking(-0.3)
                    Text(slip.name).font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(Theme.muted).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark").font(Theme.ui(17, .bold)).foregroundStyle(Theme.onAccent)
                    .frame(width: 40, height: 40).background(Theme.accent, in: .circle)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Digits.tight(Format.amount(slip.amount), size: 50, tracking: -1.5)).font(Theme.mono(50)).monospacedDigit()
                Text(slip.unit).font(Theme.ui(17, .bold)).tracking(1).foregroundStyle(Theme.accentText)
            }
            .lineLimit(1).minimumScaleFactor(0.5).padding(.top, 10)
            if !slip.lines.isEmpty {
                Perforation().padding(.vertical, 14)
                VStack(spacing: 9) {
                    ForEach(slip.lines) { l in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(l.title).foregroundStyle(Theme.muted)
                            Spacer(minLength: 0)
                            Text(l.value).font(Theme.mono(15)).monospacedDigit().multilineTextAlignment(.trailing)
                        }
                        .font(Theme.ui(style: .subheadline, .medium))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if let bars = slip.code.flatMap(Barcode.image) {
                Image(uiImage: bars).interpolation(.none).resizable().frame(height: 34).padding(.top, 18).accessibilityHidden(true)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 20).padding(.top, top).padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: PaperShape())
    }
}

/// Справжній Code 128 з номера операції.
@MainActor private enum Barcode {
    static func image(_ text: String) -> UIImage? {
        guard !text.isEmpty, let data = text.data(using: .ascii) else { return nil }
        let code = CIFilter.code128BarcodeGenerator()
        code.message = data; code.quietSpace = 0; code.barcodeHeight = 8
        let tint = CIFilter.falseColor()
        tint.inputImage = code.outputImage
        tint.color0 = CIColor(color: UIColor(Theme.ink)); tint.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
        guard let out = tint.outputImage, let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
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

    var body: some View {
        GeometryReader { g in
            let foot: CGFloat = 54 + 8
            let top = max(g.size.height - foot - 20 - paper, g.size.height * 0.24)
            let side = max(180, min((top + 4) / 0.64, g.size.width * 1.12))
            let base = seat?.side ?? side
            let place = Seat(x: g.size.width / 2 - 0.475 * side, y: top - 0.695 * side, side: side)
            let from = seat ?? Seat(x: place.x, y: g.size.height + 40, side: side)
            let now = shown ? place : from
            let paw = side * 0.17
            ZStack(alignment: .topLeading) {
                // Лупо ширший за екран: у шарі overlay він не розтягує решту
                Color.clear.overlay(alignment: .topLeading) {
                    LupoView(pose: .bust, grin: grin && (seat != nil || shown))
                        .frame(width: base, height: base)
                        .scaleEffect(now.side / base, anchor: .topLeading)
                        .offset(x: now.x, y: now.y)
                }
                ScrollView {
                    SlipPaper(slip: slip, top: paw * 0.56).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paper = $0 }
                }
                .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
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
                Button(Tx("Готово", "Done", "Готово"), action: done)
                    .buttonStyle(PlaneButton())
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
            }
        }
    }
}
