import SwiftUI

// MARK: Вигляд картки, який збирає користувач
// Ті самі значення, що приймає сервер (`PATCH /cards/{id}/style`, CardService._STYLE_CHOICES).

enum CardMaterial: String, CaseIterable, Identifiable, Codable, Sendable {
    case solid, gradient, metal, glass
    var id: String { rawValue }

    var title: String {
        switch self {
        case .solid: L("Матова").s
        case .gradient: L("Градієнт").s
        case .metal: L("Метал").s
        case .glass: L("Скло").s
        }
    }

    var symbol: String {
        switch self {
        case .solid: "square.fill"
        case .gradient: "square.lefthalf.filled"
        case .metal: "sparkles"
        case .glass: "drop"
        }
    }
}

enum CardColor: String, CaseIterable, Identifiable, Codable, Sendable {
    case olive, lime, graphite, black, white, gold, navy, emerald, burgundy, violet, sky, sand
    var id: String { rawValue }

    var title: String {
        switch self {
        case .olive: Tx("Оливка", "Olive", "Олива")
        case .lime: Tx("Лайм", "Lime", "Лайм")
        case .graphite: L("Графіт").s
        case .black: L("Чорний").s
        case .white: L("Білий").s
        case .gold: L("Золото").s
        case .navy: L("Нічний синій").s
        case .emerald: L("Смарагд").s
        case .burgundy: L("Бордо").s
        case .violet: L("Фіалка").s
        case .sky: L("Небо").s
        case .sand: L("Пісок").s
        }
    }

    var base: Color {
        switch self {
        case .olive: Color(red: 0.173, green: 0.204, blue: 0.141)
        case .lime: Color(red: 0.788, green: 0.855, blue: 0.310)
        case .graphite: Color(red: 0.19, green: 0.20, blue: 0.22)
        case .black: Color(white: 0.04)
        case .white: Color(red: 0.95, green: 0.95, blue: 0.93)
        case .gold: Color(red: 0.80, green: 0.64, blue: 0.35)
        case .navy: Color(red: 0.10, green: 0.16, blue: 0.32)
        case .emerald: Color(red: 0.04, green: 0.37, blue: 0.29)
        case .burgundy: Color(red: 0.42, green: 0.10, blue: 0.17)
        case .violet: Color(red: 0.32, green: 0.20, blue: 0.52)
        case .sky: Color(red: 0.50, green: 0.73, blue: 0.91)
        case .sand: Color(red: 0.85, green: 0.78, blue: 0.65)
        }
    }

    /// Друга точка градієнта: зсув відтінку, щоб градієнт жив, а не просто темнішав.
    var partner: Color {
        switch self {
        case .olive: Color(red: 0.24, green: 0.29, blue: 0.19)
        case .lime: Color(red: 0.85, green: 0.90, blue: 0.47)
        case .graphite: Color(red: 0.27, green: 0.28, blue: 0.32)
        case .black: Color(red: 0.11, green: 0.10, blue: 0.12)
        case .white: Color(red: 0.80, green: 0.84, blue: 0.90)
        case .gold: Color(red: 0.55, green: 0.38, blue: 0.16)
        case .navy: Color(red: 0.22, green: 0.38, blue: 0.68)
        case .emerald: Color(red: 0.10, green: 0.62, blue: 0.52)
        case .burgundy: Color(red: 0.75, green: 0.22, blue: 0.30)
        case .violet: Color(red: 0.70, green: 0.36, blue: 0.70)
        case .sky: Color(red: 0.62, green: 0.55, blue: 0.92)
        case .sand: Color(red: 0.92, green: 0.62, blue: 0.48)
        }
    }

    var isLight: Bool { [.lime, .white, .gold, .sky, .sand].contains(self) }
}

enum CardPattern: String, CaseIterable, Identifiable, Codable, Sendable {
    case none, guilloche, microprint, lines, mark, waves
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: L("Без візерунка").s
        case .guilloche: L("Гільйош").s
        case .microprint: L("Мікродрук").s
        case .lines: L("Лінії").s
        case .mark: L("Знак").s
        case .waves: L("Хвилі").s
        }
    }
}

enum CardEmblem: String, CaseIterable, Identifiable, Codable, Sendable {
    case none, seal, mark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: L("Без емблеми").s
        case .seal: L("Печатка").s
        case .mark: L("Знак").s
        }
    }
}

/// Зібраний вигляд картки. Порожня назва - на картці бренд.
struct CardLook: Codable, Equatable, Sendable {
    var material: CardMaterial = .solid
    var color: CardColor = .graphite
    var pattern: CardPattern = .mark
    var emblem: CardEmblem = .none
    var name: String = ""

    static let nameLimit = 24

    /// Старі дизайни (`design`) у новій мові - щоб картки без власного вигляду теж мали чип, візерунок і матеріал.
    init(legacy design: CardDesign) {
        switch design {
        case .dark: self.init(material: .solid, color: .black, pattern: .none, emblem: .none)
        case .slate: self.init(material: .solid, color: .graphite, pattern: .none, emblem: .none)
        case .navy: self.init(material: .solid, color: .navy, pattern: .none, emblem: .none)
        case .forest: self.init(material: .solid, color: .white, pattern: .none, emblem: .none)
        case .gold: self.init(material: .solid, color: .olive, pattern: .mark, emblem: .none)
        case .rose: self.init(material: .solid, color: .burgundy, pattern: .none, emblem: .none)
        }
    }

    init(material: CardMaterial = .solid, color: CardColor = .graphite, pattern: CardPattern = .mark,
         emblem: CardEmblem = .none, name: String = "") {
        self.material = material
        self.color = color
        self.pattern = pattern
        self.emblem = emblem
        self.name = name
    }

    static func random() -> CardLook {
        CardLook(material: CardMaterial.allCases.randomElement()!, color: CardColor.allCases.randomElement()!,
                 pattern: CardPattern.allCases.randomElement()!, emblem: CardEmblem.allCases.randomElement()!)
    }

    var text: Color { color.isLight && material != .glass ? Color(red: 0.106, green: 0.125, blue: 0.071) : .white }
}

extension API.Card {
    /// Вигляд для показу: власний, якщо зібраний, інакше - зі старого дизайну.
    var look: CardLook { style ?? CardLook(legacy: CardDesign(server: design)) }
}

// MARK: Малювання

/// Тло картки: матеріал, колір і візерунок, без тексту.
struct CardSurface: View, Equatable {
    let look: CardLook
    var corner: CGFloat = 18

    nonisolated static func == (a: CardSurface, b: CardSurface) -> Bool { a.look == b.look && a.corner == b.corner }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        if look.material == .solid {
            // однотонна картка: чистий колір, тонка лінія по краю й, якщо є, візерунок. Без бліків, зерна й фаски
            ZStack {
                look.color.base
                CardPatternLayer(pattern: look.pattern, ink: look.text)
                shape.strokeBorder(look.text.opacity(look.color.isLight ? 0.14 : 0.16), lineWidth: 0.8)
            }
            .clipShape(shape)
        } else {
        ZStack {
            fill
            CardPatternLayer(pattern: look.pattern, ink: look.color == .black && look.pattern == .guilloche ? Theme.cardGold : look.text)
                .opacity(look.material == .glass ? 0.8 : 1)
            if look.material == .metal { brushed }
            CardGrain(light: look.color.isLight)
            // освітлення не рівне: до країв і кутів картка темнішає
            shape.fill(RadialGradient(colors: [.clear, .black.opacity(look.color.isLight ? 0.12 : 0.30)],
                                      center: UnitPoint(x: 0.42, y: 0.38), startRadius: 80, endRadius: 270))
            // відблиск зверху ліворуч: картка - предмет, а не плитка
            shape.fill(LinearGradient(colors: [.white.opacity(look.color.isLight ? 0.30 : 0.14), .clear],
                                      startPoint: .topLeading, endPoint: UnitPoint(x: 0.7, y: 0.6)))
            // м'яка діагональна смуга глянцю
            shape.fill(LinearGradient(stops: [
                .init(color: .clear, location: 0.30),
                .init(color: .white.opacity(look.color.isLight ? 0.22 : 0.09), location: 0.42),
                .init(color: .white.opacity(look.color.isLight ? 0.10 : 0.03), location: 0.52),
                .init(color: .clear, location: 0.64),
            ], startPoint: UnitPoint(x: 0.1, y: 0.0), endPoint: UnitPoint(x: 0.9, y: 1.0)))
            // фаска: світла кромка зверху-ліворуч, темна знизу-праворуч, і внутрішня тонка лінія
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(look.material == .glass ? 0.55 : 0.38), .white.opacity(0.04),
                                                       .black.opacity(0.35)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing),
                               lineWidth: look.material == .glass ? 1.2 : 1)
            RoundedRectangle(cornerRadius: max(corner - 1.5, 2), style: .continuous)
                .strokeBorder(.white.opacity(0.07), lineWidth: 0.5).padding(1.5)
            // гравійована рамка всередині краю: тонка лінія
            if look.pattern == .guilloche {
                RoundedRectangle(cornerRadius: max(corner - 5, 4), style: .continuous)
                    .strokeBorder(look.text.opacity(0.16), lineWidth: 0.5).padding(5)
            }
        }
        .clipShape(shape)
        // десяток шарів із гравюрою, зерном і шліфуванням зводимо в одну текстуру: далі картку лише пересувають
        .drawingGroup()
        }
    }

    @ViewBuilder private var fill: some View {
        let c = look.color
        switch look.material {
        case .solid:
            ZStack {
                c.base
                RadialGradient(colors: [.white.opacity(c.isLight ? 0.35 : 0.10), .clear], center: .topLeading, startRadius: 0, endRadius: 360)
                LinearGradient(colors: [.clear, .black.opacity(c.isLight ? 0.10 : 0.35)], startPoint: .center, endPoint: .bottomTrailing)
            }
        case .gradient:
            LinearGradient(colors: [c.partner, c.base], startPoint: .topTrailing, endPoint: .bottomLeading)
                .overlay(RadialGradient(colors: [c.partner.opacity(0.7), .clear], center: .bottomTrailing,
                                        startRadius: 0, endRadius: 260))
        case .metal:
            // шліфована сталь дає конічний відблиск: світлі промені розходяться від центру
            let hi = Color.white.mix(with: c.base, by: look.color == .black ? 0.80 : 0.58)
            let lo = c.base.mix(with: .black, by: 0.4)
            AngularGradient(stops: [
                .init(color: c.base, location: 0),
                .init(color: c.partner, location: 0.09),
                .init(color: hi, location: 0.19),
                .init(color: c.partner, location: 0.30),
                .init(color: lo, location: 0.46),
                .init(color: c.partner, location: 0.58),
                .init(color: hi, location: 0.69),
                .init(color: c.partner, location: 0.82),
                .init(color: c.base, location: 1),
            ], center: UnitPoint(x: 0.30, y: 1.45))
        case .glass:
            ZStack {
                LinearGradient(colors: [c.base.opacity(0.98), c.partner.opacity(0.62)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Rectangle().fill(.white.opacity(0.05))
            }
        }
    }

    /// Шліфування металу: тонкі горизонтальні риски.
    private var brushed: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            var seed: UInt64 = 7
            while y < size.height {
                seed = seed &* 6364136223846793005 &+ 1
                let a = Double(seed >> 58) / 64
                var p = Path()
                p.move(to: CGPoint(x: 0, y: y))
                p.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(p, with: .color(.white.opacity(0.03 + a * 0.06)), lineWidth: 0.5)
                y += 1.5
            }
        }
        .blendMode(.overlay)
        .allowsHitTesting(false)
    }
}

/// Візерунок захисного друку поверх заливки.
struct CardPatternLayer: View {
    let pattern: CardPattern
    let ink: Color

    var body: some View {
        switch pattern {
        case .none:
            Color.clear
        case .mark:
            GeometryReader { g in
                Image("Mark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(height: g.size.height * 1.32)
                    .foregroundStyle(ink.opacity(0.09))
                    .position(x: g.size.width * 0.86, y: g.size.height * 0.56)
            }
        case .guilloche:
            Canvas { ctx, size in
                // головна розетка праворуч, мала ліворуч-вгорі: два центри дають муар на перетині
                let main = CGPoint(x: size.width * 0.78, y: size.height * 0.60)
                let r = size.height * 0.68
                Engraving.rosette(in: &ctx, center: main, radius: r, curves: 30, lobes: 7, depth: 0.26, second: 0.07,
                                  steps: 300, color: ink.opacity(0.10), width: 0.45)
                Engraving.rosette(in: &ctx, center: main, radius: r * 0.52, curves: 18, lobes: 5, depth: 0.22, second: 0.06,
                                  steps: 200, color: ink.opacity(0.14), width: 0.4)
                Engraving.rings(in: &ctx, center: main, from: r * 0.06, to: r * 0.2, count: 6, color: ink.opacity(0.16))
                let small = CGPoint(x: size.width * 0.12, y: size.height * 0.18)
                Engraving.rosette(in: &ctx, center: small, radius: size.height * 0.34, curves: 16, lobes: 6, depth: 0.24,
                                  second: 0.06, steps: 160, color: ink.opacity(0.08), width: 0.4)
                // смуги плетених хвиль уздовж верху й низу
                Engraving.band(in: &ctx, y: 6, width: size.width, height: 9, lines: 6, color: ink.opacity(0.10))
                Engraving.band(in: &ctx, y: size.height - 15, width: size.width, height: 9, lines: 6, color: ink.opacity(0.10))
            }
        case .microprint:
            Canvas { ctx, size in
                let line = String(repeating: "TAXTECH · VIRTUAL · ", count: 8)
                var y: CGFloat = 4
                var row = 0
                while y < size.height {
                    let text = Text(line).font(Theme.mono(5, .medium))
                        .foregroundStyle(ink.opacity(0.07))
                    ctx.draw(text, at: CGPoint(x: row.isMultiple(of: 2) ? 0 : -18, y: y), anchor: .topLeading)
                    y += 7
                    row += 1
                }
            }
        case .lines:
            Canvas { ctx, size in
                var x: CGFloat = -size.height
                while x < size.width {
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: size.height))
                    p.addLine(to: CGPoint(x: x + size.height, y: 0))
                    ctx.stroke(p, with: .color(ink.opacity(0.08)), lineWidth: 1)
                    x += 9
                }
            }
        case .waves:
            Canvas { ctx, size in
                for k in 0..<14 {
                    var p = Path()
                    let base = size.height * (0.25 + Double(k) * 0.055)
                    for i in 0...80 {
                        let x = size.width * Double(i) / 80
                        let y = base + sin(Double(i) / 80 * .pi * 2.4 + Double(k) * 0.35) * size.height * 0.08
                        i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
                    }
                    ctx.stroke(p, with: .color(ink.opacity(0.12)), lineWidth: 0.8)
                }
            }
        }
    }
}

/// Чип EMV: золота пластина з контактними майданчиками, фаскою й бліком.
struct CardChip: View {
    var flat = false

    var body: some View {
        if flat { flatChip } else { richChip }
    }

    private var flatChip: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return ZStack {
            shape.fill(Color(red: 0.86, green: 0.76, blue: 0.52))
            Canvas { ctx, size in
                let w = size.width, h = size.height
                var p = Path()
                p.move(to: CGPoint(x: 0, y: h * 0.5)); p.addLine(to: CGPoint(x: w, y: h * 0.5))
                p.move(to: CGPoint(x: w * 0.34, y: 0)); p.addLine(to: CGPoint(x: w * 0.34, y: h))
                p.move(to: CGPoint(x: w * 0.66, y: 0)); p.addLine(to: CGPoint(x: w * 0.66, y: h))
                ctx.stroke(p, with: .color(.black.opacity(0.28)), lineWidth: 0.7)
            }
            shape.strokeBorder(.black.opacity(0.28), lineWidth: 0.7)
        }
        .frame(width: 42, height: 32)
        .clipShape(shape)
    }

    @ViewBuilder private var richChip: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(stops: [
                .init(color: Color(red: 0.97, green: 0.88, blue: 0.62), location: 0),
                .init(color: Color(red: 0.84, green: 0.68, blue: 0.36), location: 0.5),
                .init(color: Color(red: 0.66, green: 0.50, blue: 0.24), location: 1),
            ], startPoint: .topLeading, endPoint: .bottomTrailing))
            Canvas { ctx, size in
                let w = size.width, h = size.height
                let line = Color.black.opacity(0.32)
                var p = Path()
                // дві горизонтальні розділові лінії
                p.move(to: CGPoint(x: 0, y: h * 0.34)); p.addLine(to: CGPoint(x: w * 0.30, y: h * 0.34))
                p.move(to: CGPoint(x: w * 0.70, y: h * 0.34)); p.addLine(to: CGPoint(x: w, y: h * 0.34))
                p.move(to: CGPoint(x: 0, y: h * 0.66)); p.addLine(to: CGPoint(x: w * 0.30, y: h * 0.66))
                p.move(to: CGPoint(x: w * 0.70, y: h * 0.66)); p.addLine(to: CGPoint(x: w, y: h * 0.66))
                // центральна пластина
                p.addRoundedRect(in: CGRect(x: w * 0.30, y: h * 0.18, width: w * 0.40, height: h * 0.64),
                                 cornerSize: CGSize(width: 3, height: 3))
                // стики до центру
                p.move(to: CGPoint(x: w * 0.30, y: h * 0.5)); p.addLine(to: CGPoint(x: 0, y: h * 0.5))
                p.move(to: CGPoint(x: w * 0.70, y: h * 0.5)); p.addLine(to: CGPoint(x: w, y: h * 0.5))
                ctx.stroke(p, with: .color(line), lineWidth: 0.7)
            }
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .black.opacity(0.3)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
            shape.fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .topLeading, endPoint: UnitPoint(x: 0.6, y: 0.5)))
        }
        .frame(width: 42, height: 32)
        .clipShape(shape)
        .padding(2.5)
        // чип вдавлений у пластик: темний паз, тінь зверху, світла кромка знизу
        .background(RoundedRectangle(cornerRadius: 8.5, style: .continuous)
            .fill(LinearGradient(colors: [.black.opacity(0.42), .black.opacity(0.14)], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 8.5, style: .continuous)
            .strokeBorder(LinearGradient(colors: [.black.opacity(0.45), .white.opacity(0.32)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
    }
}

/// Знак безконтактної оплати (NFC): чотири дуги.
struct ContactlessMark: View {
    var body: some View {
        Canvas { ctx, size in
            let origin = CGPoint(x: size.width * 0.12, y: size.height / 2)
            for i in 0..<4 {
                let r = size.height * (0.18 + 0.2 * Double(i))
                var p = Path()
                p.addArc(center: origin, radius: r, startAngle: .degrees(-42), endAngle: .degrees(42), clockwise: false)
                ctx.stroke(p, with: .foreground, style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
            }
        }
        .frame(width: 22, height: 24)
    }
}

/// Дрібне зерно пластику: статичний детермінований шум, щоб заливка не була цифрово гладкою.
struct CardGrain: View {
    let light: Bool

    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 0x9E3779B97F4A7C15
            let count = Int(size.width * size.height / 14)
            for _ in 0..<count {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let x = Double(seed >> 40 & 0xFFFF) / 65535 * size.width
                let y = Double(seed >> 24 & 0xFFFF) / 65535 * size.height
                let a = Double(seed >> 58) / 64
                let color: Color = seed & 1 == 0 ? .white : .black
                ctx.fill(Path(CGRect(x: x, y: y, width: 0.8, height: 0.8)),
                         with: .color(color.opacity((light ? 0.05 : 0.04) + a * 0.05)))
            }
        }
        .blendMode(.overlay)
        .allowsHitTesting(false)
    }
}

/// Емблема в правому верхньому куті.
struct CardEmblemView: View {
    let emblem: CardEmblem
    let ink: Color

    var body: some View {
        switch emblem {
        case .none: EmptyView()
        case .seal:
            ZStack {
                Circle().strokeBorder(ink.opacity(0.55), lineWidth: 1)
                Circle().strokeBorder(ink.opacity(0.35), style: StrokeStyle(lineWidth: 0.8, dash: [1.5, 2])).padding(3)
                Image("Mark").renderingMode(.template).resizable().scaledToFit()
                    .frame(height: 14).foregroundStyle(ink.opacity(0.8))
            }
            .frame(width: 34, height: 34)
        case .mark:
            Image("Mark").renderingMode(.template).resizable().scaledToFit()
                .frame(height: 26).foregroundStyle(ink.opacity(0.85))
        }
    }
}

// MARK: Колекції - готові вигляди одним дотиком

struct CardPreset: Identifiable {
    let title: String
    let look: CardLook
    var id: String { title }

    /// Однотонні: чистий колір, без візерунка, лише знак у куті - як справжні банківські картки.
    static let solids: [CardPreset] = [
        CardPreset(title: Tx("Оливка", "Olive", "Олива"), look: CardLook(material: .solid, color: .olive, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Лайм", "Lime", "Лайм"), look: CardLook(material: .solid, color: .lime, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Чорна", "Black", "Чёрная"), look: CardLook(material: .solid, color: .black, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Графіт", "Graphite", "Графит"), look: CardLook(material: .solid, color: .graphite, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Біла", "White", "Белая"), look: CardLook(material: .solid, color: .white, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Нічна", "Midnight", "Ночная"), look: CardLook(material: .solid, color: .navy, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Смарагд", "Emerald", "Изумруд"), look: CardLook(material: .solid, color: .emerald, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Бордо", "Bordeaux", "Бордо"), look: CardLook(material: .solid, color: .burgundy, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Фіалка", "Violet", "Фиалка"), look: CardLook(material: .solid, color: .violet, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Пісок", "Sand", "Песок"), look: CardLook(material: .solid, color: .sand, pattern: .mark, emblem: .none)),
        CardPreset(title: Tx("Чорний метал", "Black metal", "Чёрный металл"), look: CardLook(material: .metal, color: .black, pattern: .none, emblem: .mark)),
        CardPreset(title: Tx("Золото", "Gold", "Золото"), look: CardLook(material: .metal, color: .gold, pattern: .none, emblem: .mark)),
    ]

    static let all: [CardPreset] = solids + [
        CardPreset(title: L("Обсидіан").s, look: CardLook(material: .metal, color: .black, pattern: .guilloche, emblem: .seal)),
        CardPreset(title: L("Шампань").s, look: CardLook(material: .metal, color: .gold, pattern: .microprint, emblem: .seal)),
        CardPreset(title: L("Аврора").s, look: CardLook(material: .gradient, color: .violet, pattern: .waves, emblem: .mark)),
        CardPreset(title: L("Океан").s, look: CardLook(material: .glass, color: .sky, pattern: .waves)),
        CardPreset(title: L("Смарагд").s, look: CardLook(material: .gradient, color: .emerald, pattern: .guilloche, emblem: .seal)),
        CardPreset(title: L("Бордо").s, look: CardLook(material: .solid, color: .burgundy, pattern: .lines, emblem: .mark)),
        CardPreset(title: L("Нічне місто").s, look: CardLook(material: .glass, color: .navy, pattern: .microprint)),
        CardPreset(title: L("Пісок").s, look: CardLook(material: .solid, color: .sand, pattern: .none, emblem: .mark)),
        CardPreset(title: L("Полярна").s, look: CardLook(material: .metal, color: .white, pattern: .lines)),
    ]
}

// MARK: Голограма й зворот

/// Райдужний перелив, що їде за нахилом телефона: метал і скло виглядають як справжні.
struct HoloSheen: View {
    let look: CardLook
    @State private var tilt = DeviceTilt.shared
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let x = reduce ? 0 : tilt.x, y = reduce ? 0 : tilt.y
        let strength: Double = switch look.material {
        case .metal: 0.12
        case .glass: 0.10
        case .gradient: 0.14
        case .solid: 0.06
        }
        let peak: Double = (look.material == .metal ? 0.34 : look.material == .glass ? 0.24 : look.material == .gradient ? 0.20 : 0.15) * (look.color.isLight ? 0.55 : 1)
        let c = 0.36 + x * 0.34 + y * 0.12
        let at: (Double) -> Double = { min(max($0, 0), 1) }
        ZStack {
            RadialGradient(colors: [Color(red: 1, green: 0.96, blue: 0.88), .clear],
                           center: UnitPoint(x: 0.25 + x * 0.6, y: 0.1 + y * 0.6), startRadius: 0, endRadius: 320)
                .opacity(strength * 1.6)
                .blendMode(look.color.isLight ? .multiply : .overlay)
            // блік від софтбокса: вузька смуга з м'якими краями їде за нахилом
            LinearGradient(stops: [
                .init(color: .clear, location: at(c - 0.24)),
                .init(color: .white.opacity(peak), location: at(c - 0.03)),
                .init(color: .white.opacity(peak * 0.55), location: at(c + 0.05)),
                .init(color: .clear, location: at(c + 0.26)),
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
                .blendMode(.plusLighter)
        }
        .allowsHitTesting(false)
        .animation(.interactiveSpring(response: 0.4, dampingFraction: 0.85), value: x)
        .animation(.interactiveSpring(response: 0.4, dampingFraction: 0.85), value: y)
    }
}

/// Зворот картки: магнітна смуга, смужка підпису з CVV, номер на всю ширину.
struct CardBack: View {
    let look: CardLook
    let number: String
    let cvv: String
    let expiry: String?
    var holder: String?

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, k = w / 345, edge = 20 * k
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            VStack(alignment: .leading, spacing: 0) {
                LinearGradient(colors: [Color(white: 0.10), Color(white: 0.02), Color(white: 0.07)], startPoint: .leading, endPoint: .trailing)
                    .frame(height: 40 * k)
                    .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.10)).frame(height: 0.7) }
                    .padding(.top, 18 * k)
                strip(k).padding(.horizontal, edge).padding(.top, 14 * k)
                Spacer(minLength: 0)
                // 16 цифр по 0.6 кегля й три вузькі пробіли: номер стає рівно на ширину смужки
                Text(grouped)
                    .font(Theme.mono((w - edge * 2) / 10.4)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, edge)
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 22 * k) {
                    fact(Tx("Дійсна до", "Valid until", "Действует до"), expiry ?? "—", k)
                    if let holder, !holder.isEmpty { fact(L("Власник").s, holder, k) }
                    Spacer(minLength: 0)
                    NetworkMark(tint: look.color.isLight ? look.text : Theme.accent)
                }
                .padding(.horizontal, edge).padding(.bottom, 16 * k)
            }
            .foregroundStyle(look.text)
            .background { CardSurface(look: CardLook(material: look.material, color: look.color, pattern: .none), corner: 14) }
            .clipShape(shape)
            .overlay(shape.strokeBorder(look.text.opacity(0.16), lineWidth: 0.8))
        }
        .aspectRatio(1.586, contentMode: .fit)
    }

    /// Сервер віддає відкритий номер суцільним рядком: ділимо по чотири, як на пластику.
    private var grouped: String {
        let n = Array(number.filter { !$0.isWhitespace })
        return stride(from: 0, to: n.count, by: 4).map { String(n[$0..<min($0 + 4, n.count)]) }.joined(separator: " ")
    }

    /// Паперова смужка: підпис власника, а в її правому кінці, як на пластику, три цифри.
    private func strip(_ k: CGFloat) -> some View {
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                Color(red: 0.95, green: 0.94, blue: 0.90)
                CardPatternLayer(pattern: .lines, ink: Theme.bar).opacity(0.5)
                Text((holder ?? "").capitalized)
                    .font(.custom("SnellRoundhand-Bold", fixedSize: 21 * k))
                    .foregroundStyle(Color(red: 0.12, green: 0.16, blue: 0.34))
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .rotationEffect(.degrees(-2.5))
                    .padding(.horizontal, 14 * k)
            }
            HStack(spacing: 7 * k) {
                Text(verbatim: "CVV").font(Theme.ui(10 * k, .bold)).foregroundStyle(Theme.muted)
                Text(cvv).font(Theme.mono(19 * k, .bold)).foregroundStyle(Theme.onAccent)
            }
            .fixedSize()
            .padding(.horizontal, 12 * k)
            .frame(maxHeight: .infinity)
            .background(.white)
        }
        .frame(height: 36 * k)
        .clipShape(.rect(cornerRadius: 4, style: .continuous))
    }

    private func fact(_ title: String, _ value: String, _ k: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(Theme.ui(10 * k, .medium)).opacity(0.62)
            Text(value).font(Theme.ui(13 * k, .semibold)).monospacedDigit()
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// Перевертає вміст навколо вертикальної осі: лице до 90°, далі зворот (кут анімується, тож заміна - рівно на ребрі).
struct FlipCard<Front: View, Back: View>: View, @preconcurrency Animatable {
    var angle: Double
    let front: Front
    let back: Back

    init(flipped: Bool, @ViewBuilder front: () -> Front, @ViewBuilder back: () -> Back) {
        angle = flipped ? 180 : 0
        self.front = front()
        self.back = back()
    }

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            front.opacity(angle < 90 ? 1 : 0)
            back.opacity(angle < 90 ? 0 : 1)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
    }
}
