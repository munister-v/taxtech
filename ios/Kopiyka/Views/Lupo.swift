import SwiftUI

/// Лупо, вовченя банку. Лялька з намальованих шарів: хвіст, тіло, голова, очі, лапа.
/// Моргає, поглядає навколо, махає лапою; радіє, коли гроші пішли, і затуляє очі, поки вводять пароль.
struct LupoView: View {
    enum Pose { case card, coin, bust }
    var pose: Pose = .coin
    /// Лапи на очах: пароль або PIN.
    var hide = false
    var joy = false
    /// Сміється з відкритим ротом: оплата усмішкою.
    var grin = false
    /// Погляд, який диктує екран (поле вводу); nil - дивиться сам.
    var look: Gaze?

    /// Напрям погляду: рядок і стовпчик у сітці 5×3.
    struct Gaze: Equatable {
        var x = 0, y = 0
        var tile: Int { (y + 1) * 5 + x + 2 }
        static let ahead = Gaze(), down = Gaze(x: -1, y: 1)
    }

    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var gaze = Gaze.ahead
    @State private var lid: Int?
    @State private var sway = false
    @State private var wave = false
    @State private var smiling = false
    /// Кадр рота: -1 закритий, далі ширше.
    @State private var mouth = -1

    private var happy: Bool { joy || smiling || grin }
    private var tile: Int { hide ? 7 : happy ? 17 : lid ?? (look ?? gaze).tile }

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            ZStack(alignment: .topLeading) {
                layer("tail", LupoBox.tail, s, turn: sway ? 6 : -3, about: LupoBox.tailPivot)
                pose == .coin ? layer("coin", LupoBox.coin, s) : layer("body", LupoBox.body, s)
                ZStack(alignment: .topLeading) {
                    layer("head", LupoBox.head, s)
                    eyes(s)
                    if LupoArt.mouth.indices.contains(mouth) {
                        Image(uiImage: LupoArt.mouth[mouth]).resizable()
                            .frame(width: LupoBox.grin.width * s, height: LupoBox.grin.height * s)
                            .offset(x: LupoBox.grin.minX * s, y: LupoBox.grin.minY * s)
                            .transaction { $0.animation = nil }
                    }
                }
                .frame(width: s, height: s, alignment: .topLeading)
                .rotationEffect(.degrees(happy ? -3 : Double((look ?? gaze).x) * 1.2), anchor: LupoBox.headPivot)
                .offset(y: happy ? -s * 0.014 : hide ? s * 0.012 : 0)
                .animation(reduce ? nil : .spring(response: 0.45, dampingFraction: 0.7), value: happy)
                .animation(reduce ? nil : .smooth(duration: 0.5), value: gaze)
                if pose == .card { layer("arm", LupoBox.arm, s, turn: wave ? -13 : 0, about: LupoBox.armPivot) }
                if pose == .bust {
                    layer("cover", LupoBox.cover, s)
                        .brightness(0.06)   // інакше лапи зливаються з лобом
                        .offset(y: hide ? 0 : s * 0.48)
                        .opacity(hide ? 1 : 0)
                        .animation(reduce ? nil : .spring(response: 0.38, dampingFraction: 0.78), value: hide)
                }
            }
            .frame(width: s, height: s, alignment: .topLeading)
            .contentShape(.rect)
            .onTapGesture { smile() }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
        .task { await live() }
        .task(id: grin) {
            let to = grin ? LupoArt.mouth.count - 1 : -1
            guard !reduce else { mouth = to; return }
            while mouth != to {
                mouth += mouth < to ? 1 : -1
                guard await pause(0.055) else { return }
            }
        }
    }

    private func layer(_ name: String, _ box: CGRect, _ s: CGFloat, turn: Double = 0, about: UnitPoint = .center) -> some View {
        Image(uiImage: LupoArt.image(name)).resizable()
            .frame(width: box.width * s, height: box.height * s)
            .rotationEffect(.degrees(turn), anchor: about)
            .offset(x: box.minX * s, y: box.minY * s)
    }

    @ViewBuilder private func eyes(_ s: CGFloat) -> some View {
        if LupoArt.eyes.indices.contains(tile) {
            Image(uiImage: LupoArt.eyes[tile]).resizable()
                .frame(width: LupoBox.eyes.width * s, height: LupoBox.eyes.height * s)
                .offset(x: LupoBox.eyes.minX * s, y: LupoBox.eyes.minY * s)
                .transaction { $0.animation = nil }
        }
    }

    private func smile() {
        guard !hide, !smiling else { return }
        smiling = true
        Task { try? await Task.sleep(for: .seconds(1.1)); smiling = false }
    }

    /// Поки екран відкритий: хвіст гойдається, раз на кілька секунд він моргає, дивиться вбік або махає.
    private func live() async {
        guard !reduce else { return }
        withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { sway = true }
        var beat = 0
        while !Task.isCancelled {
            if pose == .card, beat % 3 == 0 { await hello() }
            guard await pause(1.4 + .random(in: 0...1.4)) else { return }
            for t in [15, 16, 15] {
                lid = t
                guard await pause(t == 16 ? 0.085 : 0.045) else { return }
            }
            lid = nil
            guard await pause(0.9) else { return }
            gaze = [.ahead, Gaze(x: -1), .ahead, Gaze(x: 1), Gaze(x: 1, y: -1), .down].randomElement()!
            beat += 1
        }
    }

    private func hello() async {
        for up in [true, false, true, false] {
            withAnimation(.easeInOut(duration: 0.32)) { wave = up }
            guard await pause(0.34) else { return }
        }
    }

    private func pause(_ seconds: Double) async -> Bool {
        (try? await Task.sleep(for: .seconds(seconds))) != nil
    }
}

/// Шари з пакета застосунку: читаються раз і лишаються в пам'яті.
@MainActor enum LupoArt {
    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String) -> UIImage {
        if let hit = cache[name] { return hit }
        let made = Bundle.main.url(forResource: "lupo-\(name)", withExtension: "webp")
            .flatMap { UIImage(contentsOfFile: $0.path) }.map { $0.preparingForDisplay() ?? $0 } ?? UIImage()
        cache[name] = made
        return made
    }

    /// Смужка очей, розрізана на кадри: 15 поглядів, напівзаплющені, заплющені, усмішка.
    static let eyes: [UIImage] = {
        guard let strip = image("eyes").cgImage else { return [] }
        let h = strip.height / 18
        return (0..<18).compactMap { strip.cropping(to: CGRect(x: 0, y: $0 * h, width: strip.width, height: h)).map { UIImage(cgImage: $0) } }
    }()
}

/// Рот: три кадри від усмішки до сміху, лежать поверх закритого.
extension LupoArt {
    static let mouth: [UIImage] = {
        guard let strip = image("grin").cgImage else { return [] }
        let h = strip.height / 3
        return (0..<3).compactMap { strip.cropping(to: CGRect(x: 0, y: $0 * h, width: strip.width, height: h)).map { UIImage(cgImage: $0) } }
    }()
}

/// Лупо визирає з лаймової плитки: вуха вище краю, груди зрізані її низом.
struct LupoTile: View {
    var height: CGFloat = 64
    var width: CGFloat?
    var hide = false
    var joy = false
    var look: LupoView.Gaze?

    var body: some View {
        let side = height * 1.62
        RoundedRectangle(cornerRadius: height * 0.2, style: .continuous).fill(Theme.accent)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .overlay(alignment: .top) {
                LupoView(pose: .bust, hide: hide, joy: joy, look: look)
                    .frame(width: side, height: side)
                    .offset(x: side * 0.02, y: -height * 0.32)
                    .frame(height: height, alignment: .top)
                    // низ зрізає плитка, верх вільний
                    .mask(alignment: .bottom) {
                        UnevenRoundedRectangle(bottomLeadingRadius: height * 0.2, bottomTrailingRadius: height * 0.2, style: .continuous)
                            .frame(width: width ?? side * 1.2, height: height * 1.5)
                    }
            }
            .padding(.top, height * 0.26)
            .accessibilityHidden(true)
    }
}

/// Гроші пішли: Лупо радіє, поруч галочка.
struct LupoDone: View {
    @State private var tick = false

    var body: some View {
        LupoView(joy: true).frame(width: 190)
            .overlay(alignment: .topTrailing) {
                Image(systemName: "checkmark").font(Theme.ui(20, .bold)).foregroundStyle(Theme.onAccent)
                    .frame(width: 46, height: 46)
                    .background(Theme.accent, in: .circle)
                    .scaleEffect(tick ? 1 : 0.3).opacity(tick ? 1 : 0)
                    .offset(y: 14)
            }
            .onAppear { withAnimation(.spring(response: 0.4, dampingFraction: 0.6).delay(0.15)) { tick = true } }
            .accessibilityHidden(true)
    }
}
