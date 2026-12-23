import SwiftUI

/// Назва й позиціонування. Одне місце, щоб не розходилось між екранами.
enum Brand {
    static let name = "TaxTech"
    static var lab: String { L("Віртуальна лабораторія цифрових фінансів і технологій розподіленого реєстру").s }
}

/// Візуальна мова TaxTech, як у кабінеті на сайті: світлий папір, білі панелі з тонкою лінією, один лаймовий акцент.
/// Без градієнтів: різницю дають площини кольору, вага шрифту й тонкі лінії.
enum Theme {
    static let corner: CGFloat = 10
    static let gutter: CGFloat = 16
    static let hairline: CGFloat = 0.5

    /// Пара: світлий кабінет сайту і його ніч. Темну вмикає `Look`.
    private static func dynamic(light: UInt32, dark: UInt32) -> Color { Pair.color(UIColor(hex: light), UIColor(hex: dark)) }

    static let bg = dynamic(light: 0xF4F3EC, dark: 0x10140D)
    /// Тло темного вигляду; у світлому прозоре.
    static let dusk = Pair.color(.clear, UIColor(hex: 0x10140D))
    /// Контур темної плитки, видимий лише в темному вигляді.
    static let duskLine = Pair.color(.clear, UIColor(hex: 0x3F4A33))
    static let surface = dynamic(light: 0xFFFEF9, dark: 0x1A2015)
    static let line = dynamic(light: 0xE3E1D3, dark: 0x2B3323)
    static let ink = dynamic(light: 0x23291F, dark: 0xF1F2EA)
    /// Текст на заливці кольору тексту.
    static let onInk = dynamic(light: 0xFFFFFF, dark: 0x141810)
    /// Лайм - єдиний акцент: головні кнопки, вибране, суми TAX.
    static let accent = Color(UIColor(hex: 0xC9DA4F))
    /// Лайм як колір тексту й значків на світлому: глибока зелень сайту (--plus), бо лайм на папері не читається.
    static let accentText = dynamic(light: 0x4F7A2C, dark: 0xC9DA4F)
    /// Темна олива шапки й вибраного, як --dark на сайті.
    static let bar = Color(UIColor(hex: 0x2C3424))
    /// Стовпчик графіка: на темній панелі олива шапки зникла б, тож тут світліший мох.
    static let column = dynamic(light: 0x2C3424, dark: 0x6F7D55)
    /// Темрява сцени оплати.
    static let night = Color(UIColor(hex: 0x171C11))
    /// Небо над нічним Римом: у цей колір переходить верх картинки (web/scripts/rome-night.py).
    static let sky = Color(UIColor(hex: 0x121710))
    /// Друга лінія сайту (--line2): контури кнопок і полів.
    static let line2 = dynamic(light: 0xC9C7B4, dark: 0x3F4A33)
    /// Другий папір сайту (--panel2): плитки значків, поля, вибраний рядок.
    static let panel2 = dynamic(light: 0xF0EFE5, dark: 0x242C1C)
    /// Другорядний текст сайту (--ink2).
    static let ink2 = dynamic(light: 0x4A5243, dark: 0xC6CBB9)
    /// Блідий лайм і мох: третя й четверта плитки у великих розкладках.
    static let pale = dynamic(light: 0xE3EAB4, dark: 0x3D4728)
    static let moss = Color(UIColor(hex: 0x56613F))
    /// Тінь на ребрі монети.
    static let edgeDark = Color(UIColor(hex: 0x7F8C2B))
    /// Збій у досліді: розбіжність, підробка, високий ризик.
    static let alert = dynamic(light: 0xB5432F, dark: 0xE8785F)
    /// Текст на лаймі - завжди темна олива.
    static let onAccent = Color(UIColor(hex: 0x1B2012))
    /// Текст на блідому лаймі: темна олива вдень, світлий уночі.
    static let onPale = dynamic(light: 0x1B2012, dark: 0xF1F2EA)
    /// Колір вибраного: лайм.
    static let tint = dynamic(light: 0x23291F, dark: 0xC9DA4F)
    /// Глибший лайм для рамок, капітелей і гільйошу (колись тут було золото; назви лишено, щоб не чіпати виклики).
    static let gold = Color(UIColor(hex: 0xB4C640))
    static let goldLight = Color(UIColor(hex: 0xC9DA4F))
    /// Золото самих карток: це продукт, а не інтерфейс, тому лишається золотом.
    static let cardGold = Color(UIColor(hex: 0xDCC195))
    /// Палітра фону: шампанське золото й глибокий графітово-синій. Без жовтого й бірюзового, що давали болотний відтінок.
    static let auraGold = Color(UIColor(hex: 0x8FA02E))
    static let auraCool = Color(UIColor(hex: 0x2A3F66))
    static let auraBronze = Color(UIColor(hex: 0x8A5A3C))
    /// Смислові кольори: кожен означає одне й те саме на всіх екранах.
    /// Надходження й успіх: м'ята, тепла, не «світлофорна».
    static let income = dynamic(light: 0x4F7A2C, dark: 0xB4CF5C)
    /// Витрата й попередження, що не є збоєм: приглушений корал.
    static let expense = dynamic(light: 0xB5432F, dark: 0xE8856C)
    /// Заморожено, лід.
    static let ice = Color(UIColor(hex: 0x8CC8E8))
    /// Перекази, нейтральна інформація.
    static let info = Color(UIColor(hex: 0x86A9E6))
    static let violet = Color(UIColor(hex: 0xB093E0))
    /// Другорядний текст: тепло-сірий замість системного холодного.
    static let muted = dynamic(light: 0x6B7062, dark: 0x9CA38F)
    /// Відтінки вкладок: тло й скло панелі беруть їх за вибраною вкладкою.
    static let teal = Color(UIColor(hex: 0x3F8F7B))
    static let tealDeep = Color(UIColor(hex: 0x1B3B45))
    static let amber = Color(UIColor(hex: 0xB8793A))

    /// Восьмитонова палітра для аватарів і значків: колір не випадковий, а за ключем, тож у людини він завжди той самий.
    static let tones: [Color] = [0xC9DA4F, 0x86A9E6, 0x8FD9B0, 0xB093E0, 0xE59A86, 0x7CC8C0, 0xD9A8C4, 0xB5C77E]
        .map { Color(UIColor(hex: $0)) }

    static func tone(for key: String) -> Color {
        let h = key.unicodeScalars.reduce(UInt32(5381)) { ($0 &* 33) &+ $1.value }
        return tones[Int(h % UInt32(tones.count))]
    }

    /// Золотий градієнт для великих цифр і заголовків.
    static let goldFill = LinearGradient(colors: [Color(UIColor(hex: 0xC9DA4F)), Color(UIColor(hex: 0xC9DA4F))],
                                         startPoint: .top, endPoint: .bottom)
    /// Золота волоскова рамка поверхні: світліша зверху-ліворуч, тихіша в середині.
    static let edge = LinearGradient(colors: [line, line], startPoint: .top, endPoint: .bottom)
    /// Плита: єдина поверхня всіх карток і панелей. Суцільна заливка замість розмиття тла - її не треба
    /// перераховувати на кожен кадр прокрутки.
    static let plate = dynamic(light: 0xFFFEF9, dark: 0x1A2015)
    /// Кромка плити: світліша зверху-ліворуч, майже зникає внизу.
    static let rim = dynamic(light: 0xE3E1D3, dark: 0x2B3323)
    /// Напівпрозора підкладка кнопок і плиток на місці колишнього матеріалу.
    static let frost = Pair.color(UIColor(hex: 0x23291F).withAlphaComponent(0.06), UIColor(hex: 0xF1F2EA).withAlphaComponent(0.09))

    /// Великі суми: звичайне накреслення Cousine - жирне моно на великому кеглі виглядає важким.
    static func balance(_ size: CGFloat = 46) -> Font {
        Theme.mono(size)
    }

    /// Відтінок за місцем у переліку: найбільша категорія найтемніша.
    static func shade(_ rank: Int) -> Color {
        ink.opacity(max(0.14, 1 - 0.17 * Double(rank)))
    }
}

private extension UIColor {
    convenience init(hex v: UInt32) {
        self.init(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}

extension View {
    /// Тло екрана.
    func screenBackground(_ style: BackdropStyle = .logo) -> some View {
        background { GlassAura(style: style).ignoresSafeArea() }
    }

    /// Скляна панель: матеріал, світлий торець зверху, тонка лінія, м'яка тінь.
    func glass(_ radius: CGFloat = 22) -> some View {
        modifier(GlassPanel(radius: radius))
    }

    /// Контент, що з'їжджає вгору, розчиняється під годинником, а не налазить на нього.
    /// `amount` 0...1: у спокої затемнення не видно, воно проявляється разом із прокруткою.
    func statusScrim(_ amount: CGFloat = 1, night: Bool = false) -> some View {
        overlay(alignment: .top) {
            Rectangle().fill(night ? AnyShapeStyle(Theme.sky) : AnyShapeStyle(.ultraThinMaterial))
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 76)
                .ignoresSafeArea(edges: .top)
                .opacity(amount)
                .allowsHitTesting(false)
        }
    }

    /// Тло форми: без стандартного тла груп.
    func labForm() -> some View {
        scrollContentBackground(.hidden).screenBackground()
    }
}

/// Форма на плоских поверхнях лабораторії замість стандартних груп iOS.
struct LabForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form {
            Group { content }.listRowBackground(Theme.surface)
        }
        .font(Theme.ui(style: .body))
        .tint(Theme.tint)
        .keyboardDone()
    }
}

// MARK: Знак

/// Знак лабораторії - векторний, малюється кольором тексту.
struct MarkView: View {
    var height: CGFloat = 44
    var color: Color = Theme.ink

    var body: some View {
        Image("Mark")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

// MARK: Типографіка

extension View {
    /// Мала підпис-мітка над блоком: капітель, розряджений набір.
    func caption() -> some View {
        font(Theme.ui(style: .subheadline, .medium))
            .foregroundStyle(.secondary)
    }

    /// Золота волоскова рамка, як на панелях лендингу.
    func goldEdge(_ radius: CGFloat = 22) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.edge, lineWidth: 0.8))
    }
}

// MARK: Поверхні

/// Плоска поверхня: біла (в темній темі - графітова) площина з тонкою лінією по краю, без градієнтів і тіней.
struct Surface<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            .glass(22)
    }
}

/// Тло екрана: рівний майже чорний колір.
struct GlassAura: View {
    var style: BackdropStyle = .logo
    var body: some View {
        // тло нерухоме й зведене в одну текстуру: воно лежить під кожним екраном, тож не має коштувати нічого
        // рівне тло без плям і гравюр: глибину дають поверхні, а не підсвічування
        Theme.bg.allowsHitTesting(false)
    }
}

/// М'яка пляма кольору: те саме, що коло під .blur, але як радіальний градієнт - без фільтра на кожен кадр.
struct SoftOrb: View {
    let color: Color
    let radius: CGFloat
    var blur: CGFloat = 70

    var body: some View {
        let outer = max(radius + blur * 1.3, 1)
        let core = max(radius - blur, 0) / outer
        Circle()
            .fill(RadialGradient(stops: [
                .init(color: color, location: 0),
                .init(color: color, location: core),
                .init(color: color.opacity(0.5), location: radius / outer),
                .init(color: color.opacity(0.12), location: (radius + blur * 0.7) / outer),
                .init(color: color.opacity(0), location: 1),
            ], center: .center, startRadius: 0, endRadius: outer))
            .frame(width: outer * 2, height: outer * 2)
    }
}

extension View {
    /// Повільний нескінченний дрейф: вмикається, коли екран видно, і зупиняється, коли його сховали.
    func drift(reduce: Bool, _ a: Binding<Bool>, _ da: Double, _ b: Binding<Bool>? = nil, _ db: Double = 0) -> some View {
        onAppear {
            guard !reduce else { return }
            withAnimation(.easeInOut(duration: da).repeatForever(autoreverses: true)) { a.wrappedValue = true }
            if let b { withAnimation(.easeInOut(duration: db).repeatForever(autoreverses: true)) { b.wrappedValue = true } }
        }
        .onDisappear {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { a.wrappedValue = false; b?.wrappedValue = false }
        }
    }
}

extension View {
    /// Затемнення під годинником з'являється лише тоді, коли контент поїхав угору: у спокої тло йде під рядок стану.
    func scrimOnScroll() -> some View { modifier(ScrollScrim()) }
}

private struct ScrollScrim: ViewModifier {
    @State private var edge = ScrollEdge()

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                let e = (min(max(y / 70, 0), 1) * 20).rounded() / 20
                if e != edge.value { edge.value = e }
            }
            .overlay(alignment: .top) { EdgeScrim(edge: edge) }
    }
}

/// Затухання тла під рядком стану: заголовки не налазять на годинник при прокрутці.
struct TopFade: View {
    var body: some View {
        GeometryReader { g in
            let top = g.safeAreaInsets.top
            LinearGradient(stops: [
                .init(color: Theme.bg, location: 0),
                .init(color: Theme.bg.opacity(0.96), location: top / (top + 10)),
                .init(color: Theme.bg.opacity(0), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(height: top + 10)
            .offset(y: -top)
        }
        .allowsHitTesting(false)
    }
}

/// Заголовок блоку над поверхнею.
struct BlockTitle: View {
    let text: String
    var trailing: String?

    init(_ text: String, trailing: String? = nil) {
        self.text = text
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(Theme.ui(19, .bold))
            Spacer()
            if let trailing {
                Text(trailing).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }
}

/// Тонка роздільна лінія між рядками поверхні.
struct Rule: View {
    var body: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
    }
}

/// Головна дія: плоска жовта капсула з чорним текстом. Жовтий - єдиний акцент, тож лише тут і на головних значках.
struct InkButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(style: .body, .semibold))
            .foregroundStyle(enabled ? Theme.onAccent : Theme.onPale.opacity(0.5))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.accent.opacity(enabled ? 1 : 0.35))
                    .brightness(configuration.isPressed ? -0.06 : 0)
            }
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, new in new }
    }
}

/// Другорядна дія: плоска капсула з тонким контуром.
struct LineButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(style: .body, .medium))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Theme.plate, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line2, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Дія на лаймовій площині: суцільна оливкова.
struct PlaneButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        configuration.label
            .font(Theme.ui(style: .body, .semibold))
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Theme.bar, in: shape)
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, new in new }
    }
}

extension View {
    /// Кнопка-значок на лаймі: темніша пляма того самого кольору замість білої плитки з контуром.
    func planeGlyph() -> some View {
        frame(width: 44, height: 44)
            .background(Theme.ink.opacity(0.09), in: .rect(cornerRadius: 10, style: .continuous))
            .contentShape(.rect)
    }
}

/// Ряд дій: гліф над підписом, у спільній плоскій поверхні, між діями - тонкі лінії.
struct ActionBar: View {
    struct Item: Identifiable {
        let title: String
        let symbol: String
        let action: () -> Void
        var id: String { title }
    }

    let items: [Item]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                if i > 0 { Rectangle().fill(Theme.line).frame(width: Theme.hairline).padding(.vertical, 14) }
                Button(action: item.action) {
                    VStack(spacing: 8) {
                        Image(systemName: item.symbol)
                            .font(Theme.ui(19, .regular))
                            .frame(height: 24)
                        Text(item.title).font(Theme.ui(style: .footnote, .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .glass(Theme.corner)
        .sensoryFeedback(.selection, trigger: items.count)
    }
}

/// Рядок у поверхні: назва, підпис, сума праворуч.
struct AmountRow: View {
    let title: String
    let subtitle: String
    let amount: String
    /// Надходження виділяємо вагою шрифту, списання - спокійніші.
    var positive = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).lineLimit(2)
                Text(subtitle)
                    .font(Theme.ui(style: .footnote))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(amount)
                .font(Theme.ui(style: .body, positive ? .bold : .regular))
                .monospacedDigit()
                .foregroundStyle(positive ? Theme.ink : Theme.ink.opacity(0.82))
                .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }
}

// MARK: Картка

/// Дизайни віртуальної картки - ті самі ідентифікатори, що приймає сервер (`PATCH /cards/{id}/design`).
/// Усі плоскі: заливка, колір тексту, знак-водяний на кутку.
enum CardDesign: String, CaseIterable, Identifiable {
    case dark, slate, navy, forest, gold, rose

    var id: String { rawValue }

    init(server: String?) { self = CardDesign(rawValue: server ?? "") ?? .dark }

    var title: String {
        switch self {
        case .dark: L("Чорний").s
        case .slate: L("Графіт").s
        case .navy: L("Сталь").s
        case .forest: L("Білий").s
        case .gold: L("Золото").s
        case .rose: L("Скло").s
        }
    }

    var fill: Color {
        switch self {
        case .dark: Color(white: 0)
        case .slate: Color(white: 0.17)
        case .navy: Color(white: 0.56)
        case .forest: Color(white: 0.85)
        case .gold: Theme.accent
        case .rose: .clear
        }
    }

    var text: Color {
        switch self {
        case .dark, .slate: .white
        case .navy, .forest, .gold: .black
        case .rose: Theme.ink
        }
    }

    /// Рамка потрібна там, де заливка зливається з тлом екрана.
    var border: Color? {
        switch self {
        case .dark: Color.white.opacity(0.25)
        case .rose: Theme.ink
        default: nil
        }
    }
}

/// Віртуальна картка: матеріал, колір і візерунок з `CardLook`, чип, безконтакт, власна назва.
struct VirtualCardView: View {
    let number: String
    let expiry: String?
    let holder: String?
    var design = CardDesign.dark
    /// Зібраний вигляд; без нього картка малюється зі старого дизайну.
    var look: CardLook?
    var frozen = false
    var compact = false

    private var resolved: CardLook { look ?? CardLook(legacy: design) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            CardSurface(look: resolved, corner: corner).equatable()
            if !compact && !flat { HoloSheen(look: resolved).clipShape(shape) }
            if !compact { face }
            CardFrost(on: frozen, compact: compact)
        }
        .aspectRatio(1.586, contentMode: .fit)
        .clipShape(shape)
        .background {
            if !flat {
                // торець пластику: нижче лицьового боку видно темну смужку завтовшки в картку
                shape.fill(resolved.color.base.mix(with: .black, by: resolved.color.isLight ? 0.38 : 0.55)).offset(y: compact ? 0.8 : 2)
            }
        }
        // однотонна картка стоїть на папері майже без тіні; метал і скло лишаються обʼємними
        .shadow(color: .black.opacity(flat ? 0.06 : (compact ? 0.3 : 0.45)), radius: flat ? 6 : (compact ? 1.2 : 2.5), y: flat ? 3 : (compact ? 1 : 2))
        .shadow(color: .black.opacity(flat ? 0 : (compact ? 0.14 : 0.34)), radius: compact ? 4 : 22, y: compact ? 2 : 16)
    }

    private var flat: Bool { resolved.material == .solid }
    private var corner: CGFloat { compact ? 6 : 14 }

    private var face: some View {
        let l = resolved
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l.name.isEmpty ? Brand.name : l.name)
                        .font(Theme.ui(20, flat ? .semibold : .heavy)).tracking(-0.3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if !l.name.isEmpty {
                        Text(Brand.name.uppercased()).font(Theme.ui(style: .caption2, .semibold)).tracking(1.4).opacity(0.6)
                    }
                }
                Spacer()
                CardEmblemView(emblem: l.emblem, ink: l.color == .olive ? Theme.accent : l.text)
            }
            Spacer(minLength: 6)
            HStack(spacing: 12) {
                CardChip(flat: flat)
                ContactlessMark().opacity(0.8)
            }
            Spacer(minLength: 6)
            // тиснений номер: світла кромка зверху-ліворуч і тінь знизу-праворуч
            Text(number)
                .font(Theme.ui(21, flat ? .semibold : .bold)).tracking(1.6).monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .shadow(color: .white.opacity(flat ? 0 : (l.color.isLight ? 0.55 : 0.28)), radius: 0, x: -0.6, y: -0.6)
                .shadow(color: .black.opacity(flat ? 0 : (l.color.isLight ? 0.28 : 0.5)), radius: 0.6, x: 0.7, y: 0.9)
            HStack(alignment: .lastTextBaseline) {
                Text(holder ?? "").lineLimit(1)
                Spacer()
                if let expiry { Text(expiry).monospacedDigit() }
                Text(L("ВІРТУАЛЬНА").s).font(Theme.ui(9, .bold)).tracking(1.4).opacity(0.7)
                // великий знак у візерунку вже є підписом банку: другий поруч був би зайвим
                if l.pattern != .mark || !flat { NetworkMark(tint: l.color.isLight ? l.text : Theme.accent).padding(.leading, 4) }
            }
            .font(Theme.ui(style: .caption1, .medium))
            .opacity(0.85)
            .shadow(color: .black.opacity(flat ? 0 : (l.color.isLight ? 0.18 : 0.4)), radius: 0.4, x: 0.5, y: 0.7)
            .padding(.top, 10)
        }
        .padding(20)
        .foregroundStyle(l.text)
    }
}

/// Заморожена картка: іній росте від країв, посередині лишається напис. Розморозка - іній відступає назад.
struct CardFrost: View {
    let on: Bool
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack {
            Color(red: 0.36, green: 0.46, blue: 0.52).opacity(on ? 0.45 : 0)
            if let ice = Self.ice {
                Image(uiImage: ice).resizable()
                    .mask {
                        // край до середини: обведення товщає, доки не закриє всю картку
                        GeometryReader { g in
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(lineWidth: on ? g.size.height * 1.3 : 0)
                                .blur(radius: compact ? 2 : 12)
                        }
                    }
                    .opacity(on ? 1 : 0)
            }
            Label(L("Заморожена").s, systemImage: "snowflake")
                .font(compact ? Theme.ui(style: .caption2, .bold) : Theme.ui(18, .bold))
                .labelStyle(compact ? AnyLabelStyle(.iconOnly) : AnyLabelStyle(.titleAndIcon))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 6)
                .scaleEffect(on || reduce ? 1 : 0.8).opacity(on ? 1 : 0)
        }
        .animation(reduce ? .easeOut(duration: 0.2) : .easeInOut(duration: on ? 1.0 : 0.6), value: on)
        .allowsHitTesting(false)
    }

    @MainActor static let ice = Bundle.main.url(forResource: "frost", withExtension: "webp").flatMap { UIImage(contentsOfFile: $0.path) }
}

/// Стиль підпису, обраний під час виконання.
struct AnyLabelStyle: LabelStyle {
    private let make: (Configuration) -> AnyView
    init<S: LabelStyle>(_ style: S) { make = { AnyView(Label($0).labelStyle(style)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}


/// Знак на картці: власний логотип у золоті.
struct NetworkMark: View {
    var tint: Color = Theme.accentText
    var body: some View {
        Image("Mark").renderingMode(.template).resizable().scaledToFit()
            .frame(height: 26)
            .foregroundStyle(tint)
    }
}


enum BackdropStyle { case logo, orbit, grid, hatch, clean }

/// Графіка у стилі логотипу за склом: у кожного розділу своя конструкція.
struct LogoBackdrop: View {
    var style: BackdropStyle = .logo
    private let gold = Theme.auraGold

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            switch style {
            case .clean:
                // головна: лише тонкі кільця в куті, без знаків - там говорять баланс і картка
                Canvas { ctx, size in
                    var r = ctx; r.opacity = 0.20
                    Engraving.rings(in: &r, center: CGPoint(x: size.width * 1.02, y: size.height * 0.16),
                                    from: 50, to: size.width * 0.9, count: 16, color: gold)
                }
            case .logo:
                Canvas { ctx, size in
                    var r = ctx; r.opacity = 0.26
                    Engraving.rings(in: &r, center: CGPoint(x: size.width * 0.95, y: size.height * 0.18),
                                    from: 40, to: size.width * 0.75, count: 14, color: gold)
                    var q = ctx; q.opacity = 0.18
                    Engraving.rosette(in: &q, center: CGPoint(x: size.width * 0.05, y: size.height * 0.78),
                                      radius: size.width * 0.62, curves: 36, lobes: 9, color: gold)
                }
                mark(w * 1.1, 0.05).rotationEffect(.degrees(-14)).position(x: w * 0.9, y: h * 0.72)
                mark(w * 0.42, 0.07, tint: gold).rotationEffect(.degrees(12)).position(x: w * 0.12, y: h * 0.2)
            case .orbit:
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width * 0.5, y: size.height * 0.34)
                    var r = ctx; r.opacity = 0.30
                    Engraving.rings(in: &r, center: c, from: 30, to: size.width * 0.95, count: 22, color: gold)
                    var q = ctx; q.opacity = 0.16
                    Engraving.rosette(in: &q, center: c, radius: size.width * 0.5, curves: 30, lobes: 12, color: gold)
                }
                mark(w * 0.55, 0.10, tint: gold).position(x: w * 0.5, y: h * 0.34)
            case .grid:
                let step: CGFloat = 64
                let cols = Int(w / step) + 2, rows = Int(h / step) + 2
                ForEach(0..<rows, id: \.self) { j in
                    ForEach(0..<cols, id: \.self) { i in
                        Image("Mark").renderingMode(.template).resizable().scaledToFit()
                            .frame(width: 22)
                            .foregroundStyle(Color.white.opacity(0.07))
                            .rotationEffect(.degrees((i + j) % 2 == 0 ? 0 : 90))
                            .position(x: CGFloat(i) * step + (j % 2 == 0 ? 0 : step / 2), y: CGFloat(j) * step)
                    }
                }
            case .hatch:
                Canvas { ctx, size in
                    var p = Path()
                    var x: CGFloat = -size.height
                    while x < size.width { p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + size.height, y: 0)); x += 14 }
                    ctx.stroke(p, with: .color(gold.opacity(0.10)), lineWidth: 0.5)
                    var r = ctx; r.opacity = 0.22
                    Engraving.rings(in: &r, center: CGPoint(x: size.width, y: size.height * 0.9), from: 30, to: size.width * 0.7, count: 12, color: gold)
                }
                mark(w * 0.9, 0.06).rotationEffect(.degrees(20)).position(x: w * 0.15, y: h * 0.62)
            }
        }
    }

    private func mark(_ size: CGFloat, _ opacity: Double, tint: Color = .white) -> some View {
        Image("Mark").renderingMode(.template).resizable().scaledToFit()
            .frame(width: size).foregroundStyle(tint.opacity(opacity))
    }
}


/// Панель зі скла. Коли в системі ввімкнено «Вищу контрастність», контур стає чітким і світлішим.
private struct GlassPanel: ViewModifier {
    let radius: CGFloat
    @Environment(\.colorSchemeContrast) private var contrast
    /// Панелі сайту майже прямокутні: радіус тут стиснуто до 12.
    private var r: CGFloat { min(radius, 12) }

    func body(content: Content) -> some View {
        content
            .background(Theme.plate, in: .rect(cornerRadius: r, style: .continuous))
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(Theme.ink.opacity(0.6), lineWidth: 1.2)
                } else {
                    RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(Theme.rim, lineWidth: 1)
                }
            }
    }
}
