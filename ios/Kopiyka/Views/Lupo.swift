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
    /// Освітлення: у темряві видно контур хутра й очі, удень - усе.
    var dusk = false
    /// Спить із заплющеними очима, доки сцена не почалась.
    var asleep = false
    /// Погляд, який диктує екран (поле вводу); nil - дивиться сам.
    var look: Gaze?
    /// Рука гладить його: голова тягнеться за нею, від -1 до 1.
    var lean: Double?
    /// Без окулярів: екрану потрібні його очі.
    var bare = false

    /// Напрям погляду: рядок і стовпчик у сітці 5×3.
    struct Gaze: Equatable {
        var x = 0, y = 0
        var tile: Int { (y + 1) * 5 + x + 2 }
        static let ahead = Gaze(), down = Gaze(x: -1, y: 1)
    }

    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage(Gear.key) private var wear = ""
    @State private var gaze = Gaze.ahead
    @State private var lid: Int?
    @State private var sway = false
    @State private var wave = false
    @State private var smiling = false
    /// Кадр рота: -1 закритий, далі ширше.
    @State private var mouth = -1
    /// Сміх: голова підстрибує.
    @State private var bob = false
    /// Жмуриться від радості: лише мить, далі знову дивиться на людину.
    @State private var beaming = false

    private var happy: Bool { joy || smiling || grin }
    private var tile: Int { hide ? 16 : beaming || smiling ? 17 : asleep ? 16 : lid ?? (look ?? gaze).tile }

    private var gear: [Gear] { Gear.parse(wear).filter { !(bare && $0.slot == .eyes) } }

    var body: some View {
        // шарф, метелик і медаль висять там, де в нього монета: з ними він її не тримає
        let neck = gear.first { $0.slot == .neck }, head = gear.filter { $0.slot != .neck }
        let pose = pose == .coin && neck != nil ? .card : pose
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            ZStack(alignment: .topLeading) {
                layer("tail", LupoBox.tail, s, turn: sway ? 6 : -3, about: LupoBox.tailPivot)
                pose == .coin ? layer("coin", LupoBox.coin, s) : layer("body", LupoBox.body, s)
                if let neck { worn(neck, s) }
                ZStack(alignment: .topLeading) {
                    layer("head", LupoBox.head, s)
                    eyes(s)
                    if LupoArt.mouth.indices.contains(mouth) {
                        Image(uiImage: LupoArt.mouth[mouth]).resizable()
                            .frame(width: LupoBox.grin.width * s, height: LupoBox.grin.height * s)
                            .offset(x: LupoBox.grin.minX * s, y: LupoBox.grin.minY * s)
                            .transaction { $0.animation = nil }
                    }
                    ForEach(head) { worn($0, s) }
                }
                .frame(width: s, height: s, alignment: .topLeading)
                .rotationEffect(.degrees(lean.map { $0 * 9 } ?? (happy ? (bob ? 2.4 : -3) : Double((look ?? gaze).x) * 1.2)), anchor: LupoBox.headPivot)
                .offset(y: happy ? (bob ? s * 0.006 : -s * 0.018) : hide || asleep ? s * 0.012 : 0)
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
        .task(id: joy || grin) {
            beaming = joy || grin
            guard beaming, await pause(1.2) else { return }
            beaming = false
        }
        .task(id: grin) {
            let to = grin ? LupoArt.mouth.count - 1 : -1
            guard !reduce else { mouth = min(to, 0); return }
            while mouth != to {
                mouth += mouth < to ? 1 : -1
                guard await pause(0.055) else { return }
            }
            guard grin else { bob = false; return }
            // «ха-ха-ха»: голова й рот рухаються в одному ритмі, далі лишається легка усмішка
            for i in 0..<LupoView.laughs {
                withAnimation(.easeInOut(duration: LupoView.beat)) { bob.toggle() }
                mouth = i.isMultiple(of: 2) ? 1 : 2
                guard await pause(LupoView.beat) else { return }
            }
            mouth = 0
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { bob = false }
        }
    }

    /// Скільки разів він пирскає і як швидко: ті самі числа веде вібрація на екрані оплати.
    static let laughs = 7, beat = 0.115

    private func layer(_ name: String, _ box: CGRect, _ s: CGFloat, turn: Double = 0, about: UnitPoint = .center) -> some View {
        Image(uiImage: LupoArt.image(dusk ? "dusk-\(name)" : name)).resizable()
            .frame(width: box.width * s, height: box.height * s)
            .rotationEffect(.degrees(turn), anchor: about)
            .offset(x: box.minX * s, y: box.minY * s)
    }

    /// Річ із гардероба: сідає зверху з пружиною.
    private func worn(_ g: Gear, _ s: CGFloat) -> some View {
        layer("gear-\(g.rawValue)", LupoBox.gear[g.rawValue] ?? .zero, s)
            .transition(reduce ? .opacity : .offset(y: g.slot == .neck ? s * 0.05 : -s * 0.16).combined(with: .opacity))
    }

    @ViewBuilder private func eyes(_ s: CGFloat) -> some View {
        let art = dusk ? LupoArt.duskEyes : LupoArt.eyes
        if art.indices.contains(tile) {
            Image(uiImage: art[tile]).resizable()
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
    static let eyes = tiles("eyes", 18)
    static let duskEyes = tiles("dusk-eyes", 18)

    private static func tiles(_ name: String, _ n: Int) -> [UIImage] {
        guard let strip = image(name).cgImage else { return [] }
        let h = strip.height / n
        return (0..<n).compactMap { strip.cropping(to: CGRect(x: 0, y: $0 * h, width: strip.width, height: h)).map { UIImage(cgImage: $0) } }
    }

    /// Рот: три кадри від усмішки до сміху, лежать поверх закритого.
    static let mouth = tiles("grin", 3)

    /// Сцена оплати відкривається одразу: обидва освітлення розпаковано заздалегідь, по шару за кадр.
    static func warm() async {
        for name in ["dusk-tail", "dusk-body", "dusk-head", "dusk-cover", "tail", "body", "head", "grip"] {
            _ = image(name)
            try? await Task.sleep(for: .milliseconds(16))
        }
        _ = duskEyes; _ = eyes; _ = mouth
    }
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
