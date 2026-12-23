import SwiftUI

/// Оплата усмішкою. Кнопка розливається темрявою, у ній Лупо розплющує очі; Face ID підтверджує платіж,
/// від його обличчя розходиться світло, він сміється й дістає чек.
/// Камера не вмикається: обличчя перевіряє система, застосунок отримує лише «так» або «ні».
struct SmilePayView: View {
    enum Outcome { case paid(Slip), declined, away }
    enum Step { case dark, look, smile, paid, receipt, no, declined }

    let amount: Double
    let name: String
    /// Середина кнопки на екрані: звідси виходить темрява й сюди повертається.
    let origin: CGPoint
    /// Списує гроші, коли Face ID сказав «так».
    let pay: () async -> Outcome
    /// Сцену згорнуто без оплати: далі екран рахунку.
    let close: () -> Void
    /// «Готово» на чеку.
    let done: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var step = Step.dark
    @State private var night = false
    @State private var day = false
    @State private var fill = 0.0
    @State private var burst = 0.0
    @State private var slip: Slip?
    @State private var tries = 0
    @State private var leaving = false

    private var happy: Bool { step == .smile || step == .paid || step == .receipt }
    private var refused: Bool { step == .no || step == .declined }

    var body: some View {
        GeometryReader { g in
            let safe = g.safeAreaInsets
            let size = CGSize(width: g.size.width, height: g.size.height + safe.top + safe.bottom)
            // обличчя посередині екрана, хвіст і низ тулуба - за його краєм
            let side = min(size.width * 1.24, size.height * 0.58)
            let seat = LupoReceipt.Seat(x: size.width / 2 - side * 0.475, y: size.height - side * 0.93, side: side)
            let face = CGPoint(x: size.width / 2, y: seat.y + side * 0.44)
            let reach = 2 * hypot(size.width, size.height)

            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    Theme.night
                    ring(side, at: face, ink: .white, glow: Theme.accent, scan: step == .look)
                        .opacity(step == .dark ? 0 : refused ? 0.35 : 1)
                        .animation(.easeOut(duration: 0.5), value: step)
                    Color.clear.overlay(alignment: .topLeading) {
                        LupoView(pose: .bust, hide: refused, dusk: true, asleep: step == .dark, look: .ahead, bare: true)
                            .frame(width: side, height: side).offset(x: seat.x, y: seat.y)
                    }
                    head(ink: .white, call: Theme.accent).padding(.top, safe.top).padding(.bottom, safe.bottom)
                }
                .mask { pool(night, at: origin, reach) }

                ZStack(alignment: .topLeading) {
                    Theme.accent
                    ring(side, at: face, ink: Theme.bar, glow: Theme.bar, scan: false)
                        .opacity(step == .receipt ? 0 : 1).scaleEffect(step == .receipt ? 1.25 : 1, anchor: UnitPoint(x: 0.5, y: face.y / size.height))
                        .animation(.easeOut(duration: 0.4), value: step)
                    LupoReceipt(slip: slip ?? Slip(title: name, amount: amount, status: caption, named: true),
                                seat: .init(x: seat.x, y: seat.y - safe.top, side: side),
                                out: step == .receipt, grin: happy, done: done)
                        .padding(.top, safe.top).padding(.bottom, safe.bottom)
                    head(ink: Theme.onAccent, call: Theme.onAccent).padding(.top, safe.top).padding(.bottom, safe.bottom)
                        .opacity(step == .receipt ? 0 : 1)
                        .animation(.easeOut(duration: 0.2), value: step)
                        .allowsHitTesting(false)
                }
                .mask { pool(day, at: face, reach) }
                .allowsHitTesting(day)
                .accessibilityHidden(!day)
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
        }
        .preferredColorScheme(day ? .light : .dark)
        .sensoryFeedback(.error, trigger: refused) { _, now in now }
        .onChange(of: step) { if step != .dark && step != .receipt { AccessibilityNotification.Announcement(caption).post() } }
        .task(id: tries) { await run() }
    }

    private var caption: String {
        switch step {
        case .dark, .look: Tx("Усміхніться", "Smile", "Улыбнитесь")
        case .smile: Tx("Авторизація…", "Authorising…", "Авторизация…")
        case .paid, .receipt: L("Оплачено").s
        case .no: Tx("Не підтверджено", "Not confirmed", "Не подтверждено")
        case .declined: L("Відхилено").s
        }
    }

    /// Пляма світла або темряви, що розходиться з точки. «Зменшити рух» - звичайне проявлення.
    @ViewBuilder private func pool(_ on: Bool, at p: CGPoint, _ reach: CGFloat) -> some View {
        if reduce { Rectangle().opacity(on ? 1 : 0) } else {
            Circle().frame(width: on ? reach : 0, height: on ? reach : 0).position(p)
        }
    }

    private func ring(_ side: CGFloat, at p: CGPoint, ink: Color, glow: Color, scan: Bool) -> some View {
        SmileRing(fill: fill, burst: burst, scan: scan && !reduce, ink: ink, glow: glow)
            .frame(width: side * 0.84, height: side * 0.84).position(p)
            .accessibilityHidden(true)
    }

    private func head(ink: Color, call: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { Task { await leave() } } label: {
                Image(systemName: "xmark").font(Theme.ui(18, .semibold)).frame(width: 44, height: 44, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Закрити").s)
            .opacity(happy ? 0 : 1).disabled(happy)
            Text(name).font(Theme.ui(19, .semibold)).opacity(0.72).lineLimit(1).padding(.top, 8)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Digits.tight(Format.amount(amount), size: 64, tracking: -2)).font(Theme.mono(64)).monospacedDigit()
                Text("TAX").font(Theme.ui(19, .bold)).tracking(1).opacity(0.72)
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            Text(caption).font(Theme.ui(26, .bold)).tracking(-0.4).foregroundStyle(call)
                .contentTransition(.opacity).padding(.top, 8)
                .animation(.smooth(duration: 0.25), value: step)
            Spacer()
            if step == .no {
                Button(Tx("Ще раз", "Try again", "Ещё раз")) { tries += 1 }
                    .buttonStyle(InkButton())
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(ink)
        .padding(.horizontal, 20).padding(.bottom, 8)
    }

    // MARK: Хід сцени

    private func run() async {
        if !night {
            withAnimation(reduce ? .easeOut(duration: 0.2) : .easeInOut(duration: 0.5)) { night = true }
            try? await Task.sleep(for: .milliseconds(reduce ? 200 : 520))
        }
        withAnimation(.smooth(duration: 0.3)) { step = .look }
        try? await Task.sleep(for: .milliseconds(650))   // він устигає розплющити очі раніше за вікно Face ID
        guard !Task.isCancelled else { return }
        guard await Biometrics.unlock(reason: "\(L("Підтвердити").s) · \(Format.short(amount)) · \(name)", cancel: L("Скасувати").s) else {
            withAnimation(.smooth) { step = .no }
            return
        }
        guard !Task.isCancelled, !leaving else { return }   // екран закрито: грошей не списуємо
        step = .smile
        withAnimation(reduce ? .easeOut(duration: 0.25) : .easeIn(duration: 0.55)) { day = true }
        withAnimation(.easeOut(duration: 1.3).delay(0.25)) { fill = 0.86 }
        let laugh = Task { await laugh() }
        let start = ContinuousClock.now
        let outcome = await pay()
        // усмішку видно навіть на швидкому звʼязку
        try? await Task.sleep(until: start + .milliseconds(1150), clock: .continuous)
        laugh.cancel()
        switch outcome {
        case .paid(let s):
            slip = s
            step = .paid
            withAnimation(.easeOut(duration: 0.28)) { fill = 1 }
            withAnimation(.easeOut(duration: 0.6).delay(0.2)) { burst = 1 }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            try? await Task.sleep(for: .milliseconds(760))
            step = .receipt
        case .declined:
            step = .declined
            withAnimation(.easeOut(duration: 0.4)) { day = false }
            fill = 0
            try? await Task.sleep(for: .milliseconds(1500))
            await leave()
        case .away:
            withAnimation(.easeOut(duration: 0.35)) { day = false }
            fill = 0
            try? await Task.sleep(for: .milliseconds(300))
            await leave()
        }
    }

    private func leave() async {
        guard !leaving else { return }
        leaving = true
        withAnimation(.easeInOut(duration: reduce ? 0.2 : 0.38)) { night = false }
        try? await Task.sleep(for: .milliseconds(reduce ? 200 : 380))
        close()
    }

    /// Сміх відчувається рукою: мʼякі поштовхи в ритмі голови Лупо, що слабшають.
    private func laugh() async {
        let tap = UIImpactFeedbackGenerator(style: .soft)
        tap.prepare()
        try? await Task.sleep(for: .milliseconds(165))   // рот відкривається за три кадри
        for i in 0..<LupoView.laughs {
            guard !Task.isCancelled else { return }
            tap.impactOccurred(intensity: 1 - CGFloat(i) * 0.11)
            try? await Task.sleep(for: .seconds(LupoView.beat))
        }
    }
}

/// Кільце рисок навколо обличчя. Поки він дивиться, по колу біжать два відблиски; далі коло заповнюється
/// й розходиться хвилею.
private struct SmileRing: View, @preconcurrency Animatable {
    var fill: Double
    var burst: Double
    let scan: Bool
    let ink: Color, glow: Color

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(fill, burst) }
        set { fill = newValue.first; burst = newValue.second }
    }

    var body: some View {
        TimelineView(.animation(paused: !scan)) { t in
            let turn = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000) * 2.1
            Canvas { c, size in
                let n = 96, mid = CGPoint(x: size.width / 2, y: size.height / 2), r0 = size.width / 2 - 30
                for i in 0..<n {
                    let part = Double(i) / Double(n), a = part * 2 * .pi - .pi / 2
                    var length = 9.0, light = 0.0
                    if scan {
                        light = pow(max(0, cos(a - turn)), 14) + pow(max(0, -cos(a - turn)), 14)
                        length += 13 * light
                    } else if fill > 0 {
                        light = part < fill ? 1 : 0
                        length += 4 * light + 9 * exp(-pow((part - fill) * 16, 2)) * (fill < 1 ? 1 : 0)
                        length += 11 * sin(.pi * burst)
                    }
                    let d = CGVector(dx: cos(a), dy: sin(a)), from = r0 + 6 * burst
                    var tick = Path()
                    tick.move(to: CGPoint(x: mid.x + d.dx * from, y: mid.y + d.dy * from))
                    tick.addLine(to: CGPoint(x: mid.x + d.dx * (from + length), y: mid.y + d.dy * (from + length)))
                    let style = StrokeStyle(lineWidth: 3, lineCap: .round)
                    c.stroke(tick, with: .color(ink.opacity(0.2)), style: style)
                    if light > 0.01 { c.stroke(tick, with: .color(glow.opacity(min(1, light))), style: style) }
                }
            }
        }
    }
}
