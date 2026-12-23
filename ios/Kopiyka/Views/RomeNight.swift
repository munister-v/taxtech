import SwiftUI

/// Нічний Рим за шапкою головної: той самий, над яким летить лендинг. Над дахами пролітають платежі.
/// Картинка квадратна, обрій на 46 % висоти, купол ліворуч, праворуч місце для Лупо.
struct RomeNight: View {
    /// Без дуг: для картинки «Поділитися».
    var still = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        Image(uiImage: Self.art).resizable()
            .aspectRatio(1, contentMode: .fit)
            .overlay { if !reduce && !still { PayArcs() } }
            .accessibilityHidden(true)
    }

    private static let art: UIImage = Bundle.main.url(forResource: "rome-night", withExtension: "webp")
        .flatMap { UIImage(contentsOfFile: $0.path) }.map { $0.preparingForDisplay() ?? $0 } ?? UIImage()
}

/// Лаймові дуги від вулиці до вулиці. Рухає їх Core Animation: застосунок на кадри не витрачається.
private struct PayArcs: UIViewRepresentable {
    func makeUIView(context: Context) -> Sky { Sky() }
    func updateUIView(_ v: Sky, context: Context) {}

    final class Sky: UIView {
        /// Звідки, куди, вершина (частки картинки), секунд на політ, затримка.
        private static let ways: [(CGPoint, CGPoint, CGPoint, Double, Double)] = [
            (.init(x: 0.02, y: 0.57), .init(x: 0.50, y: 0.51), .init(x: 0.24, y: 0.17), 1.7, 0.6),
            (.init(x: 0.76, y: 0.55), .init(x: 0.28, y: 0.60), .init(x: 0.55, y: 0.25), 1.9, 2.5),
            (.init(x: 0.66, y: 0.52), .init(x: 1.04, y: 0.50), .init(x: 0.86, y: 0.20), 1.5, 4.2),
            (.init(x: 0.12, y: 0.64), .init(x: 0.40, y: 0.53), .init(x: 0.24, y: 0.36), 1.3, 5.6),
        ]
        private static let round = 7.6
        private var lines: [CAShapeLayer] = []

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            for (_, _, _, fly, wait) in Self.ways {
                let l = CAShapeLayer()
                l.fillColor = nil
                l.strokeColor = UIColor(Theme.accent).cgColor
                l.lineWidth = 1.5
                l.lineCap = .round
                l.strokeStart = 0; l.strokeEnd = 0
                // голова летить першою, хвіст наздоганяє її вже на землі
                let head = CAKeyframeAnimation(keyPath: "strokeEnd"), tail = CAKeyframeAnimation(keyPath: "strokeStart")
                let t = { (s: Double) in NSNumber(value: s / Self.round) }
                head.values = [0, 0, 1, 1]; head.keyTimes = [0, t(wait), t(wait + fly), 1]
                tail.values = [0, 0, 1, 1]; tail.keyTimes = [0, t(wait + fly * 0.42), t(wait + fly * 1.45), 1]
                for a in [head, tail] {
                    a.timingFunctions = [.init(name: .linear), .init(name: .easeInEaseOut), .init(name: .linear)]
                    a.duration = Self.round; a.repeatCount = .infinity; a.isRemovedOnCompletion = false
                }
                l.add(head, forKey: "head"); l.add(tail, forKey: "tail")
                layer.addSublayer(l); lines.append(l)
            }
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            let s = bounds.size
            for (l, w) in zip(lines, Self.ways) {
                let p = { (q: CGPoint) in CGPoint(x: q.x * s.width, y: q.y * s.height) }
                let path = UIBezierPath()
                path.move(to: p(w.0)); path.addQuadCurve(to: p(w.1), controlPoint: p(w.2))
                l.frame = bounds; l.path = path.cgPath
            }
        }
    }
}

extension View {
    /// Нічна площина шапки: місто внизу, вище рівне небо, що йде під рядок стану й далі вгору.
    /// `horizon` - скільки від обрію до нижнього краю площини.
    func nightPlane(horizon: CGFloat) -> some View {
        background {
            Theme.sky
                .overlay(alignment: .bottom) {
                    RomeNight().visualEffect { c, g in c.offset(y: g.size.width * 0.54 - horizon) }
                }
                // темний вигляд: дахи тануть у тлі, а не обриваються лінією
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [Theme.dusk.opacity(0), Theme.dusk], startPoint: .top, endPoint: .bottom).frame(height: 130)
                }
                .clipped()
                .padding(.top, -900).padding(.horizontal, -Theme.gutter)
        }
    }

    /// Кнопка-значок на нічному тлі.
    func nightGlyph() -> some View {
        frame(width: 44, height: 44)
            .background(.white.opacity(0.10), in: .rect(cornerRadius: 10, style: .continuous))
            .contentShape(.rect)
    }
}

/// Світлий рядок стану над нічною шапкою. Тема застосунку лишається світлою, тож листи й поля не темніють.
@MainActor enum StatusBar {
    static var light = false {
        didSet { if light != oldValue { refresh() } }
    }
    private static var hooked = false

    private static func refresh() {
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return }
        if !hooked {
            hooked = true
            let style: @convention(block) (UIViewController) -> Int = { _ in
                MainActor.assumeIsolated { (StatusBar.light ? UIStatusBarStyle.lightContent : .darkContent).rawValue }
            }
            let child: @convention(block) (UIViewController) -> UIViewController? = { _ in nil }
            class_replaceMethod(type(of: root), #selector(getter: UIViewController.preferredStatusBarStyle), imp_implementationWithBlock(style), "q@:")
            class_replaceMethod(type(of: root), #selector(getter: UIViewController.childForStatusBarStyle), imp_implementationWithBlock(child), "@@:")
        }
        UIView.animate(withDuration: 0.25) { root.setNeedsStatusBarAppearanceUpdate() }
    }
}
