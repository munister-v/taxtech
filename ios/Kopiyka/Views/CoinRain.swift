import SwiftUI

// «Дощ із монет»: сорок секунд над нічним Римом. Лупо бігає за пальцем, ловить монети й тікає від податку.

@Observable @MainActor final class RainGame {
    enum Kind: Int, CaseIterable { case small, big, star, tax }
    enum Phase { case ready, on, over }
    struct Drop: Identifiable { let id: Int; let kind: Kind; let x: CGFloat; var y: CGFloat; let speed: CGFloat; let turn: Double }
    struct Pop: Identifiable { let id: Int; let text: String; let at: CGPoint; let born: Double; let bad: Bool }

    static let length = 40.0
    private static let key = "lupo.rain"

    private(set) var phase = Phase.ready
    private(set) var score = 0
    private(set) var streak = 0
    private(set) var caught = 0
    private(set) var hit = 0
    private(set) var burn = 0
    private(set) var record = UserDefaults.standard.integer(forKey: key)
    private(set) var longest = 0
    /// Кадри гри екран читає сам: через спостереження вони б перемальовували все.
    @ObservationIgnored private(set) var drops: [Drop] = []
    @ObservationIgnored private(set) var pops: [Pop] = []
    @ObservationIgnored private(set) var clock = 0.0
    @ObservationIgnored var x: CGFloat = 0.5
    @ObservationIgnored private var last: Date?
    @ObservationIgnored private var next = 0.0
    @ObservationIgnored private var serial = 0
    @ObservationIgnored private var beat = 0

    var times: Int { streak >= 24 ? 3 : streak >= 10 ? 2 : 1 }
    var left: Double { max(0, 1 - clock / Self.length) }

    func start() {
        score = 0; streak = 0; caught = 0; longest = 0; beat = 0
        drops = []; pops = []; clock = 0; next = 0.2; last = nil
        phase = .on
    }

    func pause() { last = nil }

    /// Один кадр. Повертає true, коли час вийшов.
    func step(_ now: Date, _ size: CGSize) {
        guard phase == .on else { return }
        let dt = min(last.map { now.timeIntervalSince($0) } ?? 0, 0.05)
        last = now; clock += dt
        let heat = clock / Self.length
        next -= dt
        if next <= 0, clock < Self.length - 1.2 {
            next = 0.62 - 0.36 * heat
            let r = Double.random(in: 0..<1), tax = clock > 5 ? 0.16 : 0
            let kind: Kind = r < tax ? .tax : r < tax + 0.04 ? .star : r < tax + 0.24 ? .big : .small
            serial += 1
            drops.append(Drop(id: serial, kind: kind, x: .random(in: 0.09...0.91), y: -40, speed: (200 + 230 * heat) * (kind == .star ? 1.35 : .random(in: 0.9...1.15)), turn: .random(in: 0..<6)))
        }
        let floor = size.height - 150, me = x * size.width
        var keep: [Drop] = []
        for var d in drops {
            d.y += d.speed * dt
            let at = CGPoint(x: d.x * size.width, y: d.y)
            if d.y > floor - 26, d.y < floor + 66, abs(at.x - me) < 62 { take(d, at); continue }
            if d.y > size.height + 30 { if d.kind != .tax { streak = 0 }; continue }
            keep.append(d)
        }
        drops = keep
        pops.removeAll { clock - $0.born > 0.8 }
        if clock >= Self.length, drops.isEmpty || clock > Self.length + 2.5 { finish() }
    }

    private func take(_ d: Drop, _ at: CGPoint) {
        serial += 1
        if d.kind == .tax {
            let cut = Int((Double(score) * 0.2).rounded())
            score -= cut; streak = 0; burn += 1
            pops.append(Pop(id: serial, text: "−\(cut)", at: at, born: clock, bad: true))
            return
        }
        streak += 1; caught += 1; longest = max(longest, streak); hit += 1
        let gain = (d.kind == .small ? 10 : d.kind == .big ? 25 : 100) * times
        score += gain
        pops.append(Pop(id: serial, text: "+\(gain)", at: at, born: clock, bad: false))
    }

    private func finish() {
        phase = .over
        if score > record { record = score; beat = 1; UserDefaults.standard.set(score, forKey: Self.key) }
    }

    var slip: Slip {
        Slip(title: Tx("Дощ із монет", "Coin rain", "Дождь из монет"), sub: "Lupo", symbol: "gamecontroller.fill", amount: Double(score), unit: Tx("очок", "points", "очков"),
             status: beat == 1 ? Tx("Рекорд", "Record", "Рекорд") : Tx("Час вийшов", "Time's up", "Время вышло"),
             lines: [.init(title: Tx("Спіймано", "Caught", "Поймано"), value: "\(caught)"), .init(title: Tx("Найдовша серія", "Longest streak", "Лучшая серия"), value: "\(longest)"),
                     .init(title: Tx("Рекорд", "Record", "Рекорд"), value: Format.amount(Double(record)))])
    }

    func again() { phase = .ready }
}

struct CoinRainView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var game = RainGame()
    @State private var x: CGFloat = 0.5
    @State private var joy = false
    @State private var scared = false
    @State private var slip: Slip?

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                Theme.sky.ignoresSafeArea()
                let side = max(g.size.width + 8, g.size.height * 0.5)
                RomeNight(still: true).frame(width: side, height: side).frame(width: g.size.width).frame(maxHeight: .infinity, alignment: .bottom).opacity(0.85).ignoresSafeArea()
                if game.phase == .on { rain(g.size) }
                lupo(g.size)
                hud
                if game.phase == .ready { ready }
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                guard game.phase == .on else { return }
                let to = min(max(v.location.x / g.size.width, 0.12), 0.88)
                game.x = to
                withAnimation(.interactiveSpring(response: 0.16, dampingFraction: 0.8)) { x = to }
            })
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .persistentSystemOverlays(game.phase == .on ? .hidden : .automatic)
        .lupoReceipt(slip) { slip = nil; game.again() }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: game.hit)
        .sensoryFeedback(.error, trigger: game.burn)
        .onChange(of: game.hit) { flash($joy, 0.28) }
        .onChange(of: game.burn) { flash($scared, 0.6) }
        .onChange(of: game.phase) { _, p in
            if p == .over { withAnimation(.smooth(duration: 0.3)) { slip = game.slip; x = 0.5; game.x = 0.5 } }
        }
        .onChange(of: scene) { _, s in if s != .active { game.pause() } }
        #if DEBUG
        .task {
            guard let n = ProcessInfo.processInfo.environment["KOPIYKA_RAIN"].flatMap(Double.init) else { return }
            // сам собі гравець: біжить до найближчої монети
            try? await Task.sleep(for: .seconds(1)); game.start()
            while game.phase == .on, game.clock < n {
                if let d = game.drops.filter({ $0.kind != .tax && $0.y > 60 }).max(by: { $0.y < $1.y }) { game.x += (d.x - game.x) * 0.2; withAnimation(.linear(duration: 0.03)) { x = game.x } }
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
        #endif
    }

    private func flash(_ b: Binding<Bool>, _ t: Double) {
        b.wrappedValue = true
        Task { try? await Task.sleep(for: .seconds(t)); b.wrappedValue = false }
    }

    // MARK: Гра

    private func rain(_ size: CGSize) -> some View {
        TimelineView(.animation) { t in
            Canvas { c, _ in
                for d in game.drops {
                    guard let s = c.resolveSymbol(id: d.kind) else { continue }
                    var k = c
                    k.translateBy(x: d.x * size.width, y: d.y)
                    if d.kind == .tax { k.rotate(by: .degrees(sin(d.turn + game.clock * 3) * 16)) }
                    else if !reduce { k.scaleBy(x: max(0.18, abs(cos(d.turn + game.clock * 4.5))), y: 1) }
                    k.draw(s, at: .zero)
                }
                for p in game.pops {
                    let a = (game.clock - p.born) / 0.8
                    c.draw(Text(p.text).font(Theme.mono(26, .bold)).foregroundStyle(p.bad ? Color.white : Theme.accent).kerning(-1).bold(), at: CGPoint(x: min(max(p.at.x, 44), size.width - 44), y: p.at.y - 34 - 60 * a))
                }
            } symbols: {
                coin(44).tag(RainGame.Kind.small)
                coin(66).tag(RainGame.Kind.big)
                star.tag(RainGame.Kind.star)
                paper.tag(RainGame.Kind.tax)
            }
            .onChange(of: t.date) { _, d in game.step(d, size) }
        }
        .ignoresSafeArea(edges: .bottom)
        .accessibilityHidden(true)
    }

    private func coin(_ d: CGFloat) -> some View {
        Circle().fill(Theme.accent)
            .overlay(Circle().strokeBorder(Theme.onAccent.opacity(0.28), lineWidth: 1.6).padding(d * 0.09))
            .overlay(MarkView(height: d * 0.44, color: Theme.onAccent.opacity(0.78)))
            .frame(width: d, height: d)
    }

    /// Рідкісна: темна, з лаймовим ободом.
    private var star: some View {
        Circle().fill(.white)
            .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 6))
            .overlay(Text("100").font(Theme.mono(19, .bold)).tracking(-1).foregroundStyle(Theme.onAccent))
            .frame(width: 58, height: 58)
    }

    private var paper: some View {
        Text("−20%").font(Theme.mono(17, .bold)).tracking(-0.8).foregroundStyle(Theme.alert)
            .padding(.bottom, 6).frame(width: 62, height: 70).background { PaperShape(tooth: 4).fill(Color(white: 0.98)) }
    }

    private func lupo(_ size: CGSize) -> some View {
        LupoView(pose: .bust, hide: scared, joy: joy && !scared, look: game.phase == .on ? .init(x: 0, y: -1) : nil)
            .frame(width: 196, height: 196)
            .rotationEffect(.degrees(scared ? -4 : 0))
            .position(x: x * size.width, y: size.height - 70)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
    }

    // MARK: Підписи

    private var hud: some View {
        VStack(spacing: 14) {
            ZStack {
                HStack {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(Theme.ui(17, .semibold)).foregroundStyle(.white).nightGlyph() }
                        .buttonStyle(PressScale()).accessibilityLabel(L("Закрити").s)
                    Spacer()
                    if game.phase == .on, game.times > 1 {
                        Text("×\(game.times)").font(Theme.mono(22, .bold)).foregroundStyle(Theme.onAccent).frame(width: 52, height: 44).background(Theme.accent, in: .rect(cornerRadius: 10, style: .continuous))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                if game.phase == .on {
                    Text(Format.amount(Double(game.score))).font(Theme.mono(46)).tracking(-2).contentTransition(.numericText(value: Double(game.score)))
                        .animation(.snappy(duration: 0.2), value: game.score).accessibilityLabel(Tx("очок", "points", "очков")).accessibilityValue("\(game.score)")
                }
            }
            if game.phase == .on {
                TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                    GeometryReader { g in Capsule().fill(game.left < 0.2 ? Color.white : Theme.accent).frame(width: g.size.width * game.left) }
                }
                .frame(height: 5).background(.white.opacity(0.14), in: .capsule)
            }
        }
        .padding(.horizontal, Theme.gutter).padding(.top, 8)
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: game.times)
    }

    private var ready: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 96)
            Text(Tx("Дощ із монет", "Coin rain", "Дождь из монет")).font(Theme.ui(38, .bold)).tracking(-1)
            if game.record > 0 {
                Text("\(Tx("Рекорд", "Record", "Рекорд")) \(Format.amount(Double(game.record)))").font(Theme.ui(19, .semibold)).foregroundStyle(Theme.accent).padding(.top, 8)
            }
            HStack(alignment: .bottom, spacing: 26) {
                legend("+10") { coin(44) }
                legend("+25") { coin(62) }
                legend("+100") { star }
                legend(Tx("Податок", "Tax", "Налог")) { paper.scaleEffect(0.86) }
            }
            .padding(.top, 38)
            Button(Tx("Грати", "Play", "Играть")) { withAnimation(.smooth(duration: 0.25)) { game.start() } }
                .buttonStyle(InkButton()).frame(maxWidth: 230).padding(.top, 40)
            Spacer()
        }
        .transition(.opacity)
    }

    private func legend<V: View>(_ t: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(spacing: 10) { v().frame(height: 64, alignment: .center); Text(t).font(Theme.ui(style: .subheadline, .bold)).foregroundStyle(.white.opacity(0.85)) }
            .accessibilityElement(children: .combine)
    }
}
