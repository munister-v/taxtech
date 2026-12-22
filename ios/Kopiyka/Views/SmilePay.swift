import SwiftUI

/// Оплата усмішкою. Лупо дивиться на вас з рамки, Face ID підтверджує платіж, Лупо сміється, гроші йдуть.
/// Камера не вмикається: обличчя перевіряє система, застосунок отримує лише «так» або «ні».
struct SmilePayView: View {
    let amount: Double
    let name: String
    /// Списує гроші, коли Face ID сказав «так». true - оплачено.
    let pay: () async -> Bool

    enum Step { case look, smile, paid, no }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var step = Step.look
    @State private var scan = false
    @State private var tries = 0

    private var happy: Bool { step == .smile || step == .paid }

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width * 1.24, g.size.height * 0.64)
            ZStack(alignment: .bottom) {
                Theme.accent.ignoresSafeArea()
                // обличчя посередині екрана, хвіст і низ тулуба - за його краєм
                stage(side)
                    .offset(x: side * 0.025, y: side * 0.10)
                    .frame(width: g.size.width)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea(edges: .bottom)
                VStack(alignment: .leading, spacing: 0) {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(Theme.ui(18, .semibold)).frame(width: 44, height: 44, alignment: .leading) }
                        .accessibilityLabel(L("Закрити").s)
                        .opacity(happy ? 0 : 1).disabled(happy)
                    Text(name).font(Theme.ui(19, .semibold)).lineLimit(1).padding(.top, 10)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Digits.tight(Format.amount(amount), size: 56)).font(Theme.mono(56)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                        Text("TAX").font(Theme.ui(19, .semibold))
                    }
                    Text(caption).font(Theme.ui(19, .semibold)).contentTransition(.opacity).padding(.top, 6)
                        .animation(.smooth(duration: 0.25), value: step)
                    Spacer()
                    if step == .no {
                        Button(Tx("Ще раз", "Try again", "Ещё раз")) { tries += 1 }
                            .font(Theme.ui(style: .body, .semibold)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(Theme.bar, in: .rect(cornerRadius: 10, style: .continuous))
                            .buttonStyle(.plain)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 20).padding(.bottom, 8)
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: step == .smile) { _, now in now }
        .sensoryFeedback(.error, trigger: step == .no) { _, now in now }
        .onChange(of: step) { AccessibilityNotification.Announcement(caption).post() }
        .task(id: tries) { await run() }
    }

    private var caption: String {
        switch step {
        case .look: Tx("Усміхніться", "Smile", "Улыбнитесь")
        case .smile: Tx("Авторизація…", "Authorising…", "Авторизация…")
        case .paid: L("Оплачено").s
        case .no: Tx("Не підтверджено", "Not confirmed", "Не подтверждено")
        }
    }

    /// Рамка й коло стоять навколо обличчя: його середина на (47,5 %, 44 %) кадру Лупо.
    private func stage(_ s: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Circle().trim(from: 0, to: step == .paid ? 1 : 0)
                .stroke(Theme.bar, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduce ? nil : .easeInOut(duration: 0.6), value: step)
                .frame(width: s * 0.72, height: s * 0.72).offset(x: s * 0.115, y: s * 0.08)
            LupoView(pose: .bust, hide: step == .no, grin: happy, look: step == .look ? .ahead : nil).frame(width: s, height: s)
            ZStack(alignment: .top) {
                if step == .look && !reduce {
                    LinearGradient(colors: [.white.opacity(0), .white.opacity(0.5)], startPoint: .top, endPoint: .bottom)
                        .frame(height: s * 0.24)
                        .overlay(alignment: .bottom) { Rectangle().fill(.white).frame(height: 2) }
                        .offset(y: scan ? s * 0.48 : -s * 0.24)
                }
                FaceCorners().stroke(Theme.bar, style: StrokeStyle(lineWidth: 5, lineCap: .round)).padding(3)
            }
            .frame(width: s * 0.72, height: s * 0.72)
            .clipShape(.rect(cornerRadius: s * 0.11, style: .continuous))
            .scaleEffect(step == .look ? 0.96 : happy ? 1.08 : 1)
            .opacity(step == .paid || step == .no ? 0 : 1)
            .animation(reduce ? nil : .spring(response: 0.4, dampingFraction: 0.65), value: step)
            .offset(x: s * 0.115, y: s * 0.08)
            Image(systemName: "checkmark").font(Theme.ui(30, .bold)).foregroundStyle(Theme.accent)
                .frame(width: 68, height: 68).background(Theme.bar, in: .circle)
                .scaleEffect(step == .paid ? 1 : 0.3).opacity(step == .paid ? 1 : 0)
                .animation(reduce ? nil : .spring(response: 0.4, dampingFraction: 0.55).delay(0.35), value: step)
                .offset(x: s * 0.67, y: s * 0.56)
        }
        .frame(width: s, height: s, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func run() async {
        step = .look
        scan = false
        try? await Task.sleep(for: .milliseconds(50))
        if !reduce { withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { scan = true } }
        try? await Task.sleep(for: .milliseconds(600))   // екран встигає відкритись раніше за Face ID
        guard !Task.isCancelled else { return }
        guard await Biometrics.unlock(reason: "\(L("Підтвердити").s) · \(Format.short(amount)) · \(name)", cancel: L("Скасувати").s) else {
            withAnimation(.smooth) { step = .no }
            return
        }
        guard !Task.isCancelled else { return }   // the screen is gone: no payment
        step = .smile
        let start = ContinuousClock.now
        let paid = await pay()
        // усмішку видно навіть на швидкому звʼязку
        try? await Task.sleep(until: start + .milliseconds(900), clock: .continuous)
        guard paid else { dismiss(); return }
        step = .paid
        try? await Task.sleep(for: .milliseconds(1500))
        dismiss()
    }
}

/// Чотири кути рамки розпізнавання.
private struct FaceCorners: Shape {
    func path(in b: CGRect) -> Path {
        let r = b.width * 0.15, l = b.width * 0.09
        var p = Path()
        for turn in 0..<4 {
            var c = Path()
            c.move(to: CGPoint(x: b.minX, y: b.minY + r + l))
            c.addLine(to: CGPoint(x: b.minX, y: b.minY + r))
            c.addArc(center: CGPoint(x: b.minX + r, y: b.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            c.addLine(to: CGPoint(x: b.minX + r + l, y: b.minY))
            p.addPath(c, transform: CGAffineTransform(translationX: b.midX, y: b.midY).rotated(by: .pi / 2 * CGFloat(turn)).translatedBy(x: -b.midX, y: -b.midY))
        }
        return p
    }
}
