import SwiftUI

/// Вигляд застосунку: світлий, темний чи як у телефона. Типово світлий.
enum Look: String, CaseIterable, Identifiable {
    case light, dark, auto
    var id: String { rawValue }

    static let key = "look"

    static var current: Look {
        #if DEBUG
        if let v = ProcessInfo.processInfo.environment["KOPIYKA_LOOK"].flatMap(Look.init) { return v }
        #endif
        return UserDefaults.standard.string(forKey: key).flatMap(Look.init) ?? .light
    }

    var title: String {
        switch self {
        case .light: Tx("Світлий", "Light", "Светлый")
        case .dark: Tx("Темний", "Dark", "Тёмный")
        case .auto: Tx("Як у телефона", "Match phone", "Как в телефоне")
        }
    }

    private var style: UIUserInterfaceStyle { self == .auto ? .unspecified : self == .dark ? .dark : .light }

    /// Для листа над нічною сценою: сцена завжди темна, тож лист сам каже, яким йому бути.
    static var sheet: ColorScheme {
        switch current {
        case .light: .light
        case .dark: .dark
        case .auto: UIScreen.main.traitCollection.userInterfaceStyle == .dark ? .dark : .light
        }
    }

    func use() {
        UserDefaults.standard.set(rawValue, forKey: Self.key)
        Self.sync()
        // вигляд ставиться вікну, а не кореню SwiftUI: так разом із ним міняється і відкритий лист
        for w in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap({ $0.windows }) {
            UIView.transition(with: w, duration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.35, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                w.overrideUserInterfaceStyle = self.style
            }
        }
    }

    /// Стоїть у корені й ставить вигляд вікну ще до першого кадру.
    struct Window: UIViewRepresentable {
        func makeUIView(context: Context) -> Probe { Probe() }
        func updateUIView(_ v: Probe, context: Context) {}
        final class Probe: UIView {
            override func didMoveToWindow() { window?.overrideUserInterfaceStyle = Look.current.style }
        }
    }

    /// Поки вигляд світлий, темні пари не вмикаються ніде, навіть на сценах, що завжди темні.
    static func sync() { Pair.dusk = current != .light }
}

/// Пара кольорів, світлий і темний. Питає не лише систему, а й вибір людини.
nonisolated enum Pair {
    nonisolated(unsafe) static var dusk = false

    static func color(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(uiColor: UIColor { @Sendable t in dusk && t.userInterfaceStyle == .dark ? dark : light })
    }
}

extension View {
    /// Папір лишається папером: чек, історія на лаймі, картка магазину не темніють.
    func daylight() -> some View { environment(\.colorScheme, .light) }
}

/// Сторінка з пошуку: вигляд і значок поруч.
struct LookView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                LookPicker().padding(.horizontal, Theme.gutter)
                IconPicker()
            }
            .padding(.vertical, Theme.gutter)
        }
        .screenBackground()
        .navigationTitle(Tx("Вигляд", "Appearance", "Оформление"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Три маленькі екрани: видно, що вибираєш.
struct LookPicker: View {
    @State private var now = Look.current

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Look.allCases) { l in
                let on = now == l
                Button { now = l; Task { l.use() } } label: {
                    VStack(spacing: 10) {
                        Group {
                            switch l {
                            case .light: Mini(dark: false)
                            case .dark: Mini(dark: true)
                            case .auto: ZStack { Mini(dark: false); Mini(dark: true).mask { Slant() } }
                            }
                        }
                        .frame(height: 132)
                        .clipShape(.rect(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Theme.accentText : Theme.line2, lineWidth: on ? 2.5 : 1))
                        Text(l.title).font(Theme.ui(14, on ? .bold : .semibold)).foregroundStyle(on ? Theme.ink : Theme.muted).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity).contentShape(.rect)
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(l.title).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: now)
    }

    private struct Slant: Shape {
        nonisolated func path(in r: CGRect) -> Path {
            Path { p in p.move(to: .init(x: r.maxX, y: 0)); p.addLine(to: .init(x: r.maxX, y: r.maxY)); p.addLine(to: .init(x: 0, y: r.maxY)); p.closeSubpath() }
        }
    }

    /// Головна в мініатюрі: нічна шапка, картка, рядки.
    private struct Mini: View {
        let dark: Bool
        var body: some View {
            let row = dark ? Color.white.opacity(0.16) : Color.black.opacity(0.13)
            VStack(spacing: 7) {
                ZStack(alignment: .bottom) {
                    Theme.sky
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.accent).frame(height: 30).padding(.horizontal, 10).offset(y: 9)
                }
                .frame(height: 52).padding(.bottom, 10)
                ForEach(0..<3, id: \.self) { i in
                    HStack(spacing: 5) {
                        Circle().fill(i == 0 ? Theme.accent : row).frame(width: 9, height: 9)
                        Capsule().fill(row).frame(width: [34, 26, 30][i], height: 5)
                        Spacer(minLength: 0)
                        Capsule().fill(row).frame(width: 13, height: 5)
                    }
                    .padding(.horizontal, 10)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(dark ? Color(red: 0.063, green: 0.078, blue: 0.051) : Color(red: 0.957, green: 0.953, blue: 0.925))
        }
    }
}
