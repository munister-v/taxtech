import SwiftUI

/// Чек виїжджає зі щілини термінала кроками, як із термодруку, відривається; папір нахиляється за пальцем.
struct PosPrintedReceipt: View {
    let slip: Slip
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var reveal: CGFloat = 0
    @State private var step = 0
    @State private var height: CGFloat = 520
    @State private var torn = false
    @State private var marked = false
    @State private var drag = CGSize.zero

    private let steps = 22

    var body: some View {
        VStack(spacing: 0) {
            slot.zIndex(1)
            SlipPaper(slip: slip, top: 26, marked: marked)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + 20 }
                .offset(y: -height * (1 - reveal))
                .offset(y: torn ? 6 : 0)
                .rotation3DEffect(.degrees(Double(drag.width) / 14), axis: (0, 1, 0), perspective: 0.6)
                .rotation3DEffect(.degrees(Double(-drag.height) / 18), axis: (1, 0, 0), perspective: 0.6)
                .padding(.bottom, 24)
                // папір ховається лише за щілиною; тінь з боків і знизу вільна
                .mask { Rectangle().padding(.horizontal, -40).padding(.bottom, -40) }
                .frame(maxWidth: 340)
                .padding(.top, -7)
                .contentShape(.rect)
                .gesture(DragGesture().onChanged { drag = $0.translation }.onEnded { _ in withAnimation(.spring(duration: 0.6, bounce: 0.5)) { drag = .zero } })
        }
        .task { await printOut() }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: step)
    }

    private var slot: some View {
        Capsule().fill(Theme.night).frame(height: 14)
            .overlay { Capsule().fill(Theme.accent.opacity(step > 0 && !torn ? 1 : 0.35)).frame(height: 2).padding(.horizontal, 12) }
            .animation(.easeInOut(duration: 0.2), value: torn)
            .frame(maxWidth: 372)
    }

    /// Друк кроками з паузами, як голівка термопринтера; наприкінці відрив і статус.
    private func printOut() async {
        if reduce {
            withAnimation(.easeOut(duration: 0.2)) { reveal = 1; torn = true; marked = true }
            return
        }
        try? await Task.sleep(for: .milliseconds(250))
        for i in 1...steps {
            try? await Task.sleep(for: .milliseconds(i % 5 == 0 ? 110 : 45))
            withAnimation(.linear(duration: 0.07)) { reveal = CGFloat(i) / CGFloat(steps) }
            step = i
        }
        try? await Task.sleep(for: .milliseconds(150))
        withAnimation(.spring(duration: 0.4, bounce: 0.3)) { torn = true }
        try? await Task.sleep(for: .milliseconds(320))
        await SlipStatus.land { marked = true }
    }
}
