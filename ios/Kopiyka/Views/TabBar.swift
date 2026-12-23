import SwiftUI

// MARK: Нижня панель

/// Нижня панель, як на сайті: плоска смуга з тонкою лінією зверху, п'ять рівних вкладок з підписом,
/// вибрана темніша й має лаймову смужку над значком. Сканер QR - остання колонка.
struct FloatingTabBar: View {
    struct Item: Identifiable {
        let tab: RootView.AppTab
        let symbol: String
        var id: RootView.AppTab { tab }
    }

    let items: [Item]
    @Binding var selection: RootView.AppTab
    var onScan: (() -> Void)?
    var onPaste: (() -> Void)?
    var onRetap: ((RootView.AppTab) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in tabButton(item) }
            if let onScan {
                // торкання - сканер; довге утримання - вставити посилання на оплату з буфера
                Menu {
                    Button(Tx("Сканувати QR", "Scan QR", "Сканировать QR"), systemImage: "qrcode.viewfinder", action: onScan)
                    if let onPaste {
                        Button(L("Вставити посилання на оплату").s, systemImage: "doc.on.clipboard", action: onPaste)
                    }
                } label: {
                    column(symbol: "qrcode.viewfinder", title: "QR", on: false, tint: Theme.accentText)
                } primaryAction: { onScan() }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel(Tx("Сканувати QR", "Scan QR", "Сканировать QR"))
            }
        }
        .padding(.horizontal, 4)
        .background(Theme.plate.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Theme.line2).frame(height: 1) }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func column(symbol: String, title: String, on: Bool, tint: Color? = nil) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(Theme.ui(20, on ? .semibold : .regular))
                .symbolEffect(.bounce.up, options: .speed(1.4), value: on && !reduce)
                .frame(height: 24)
            Text(title)
                .font(Theme.ui(11, on ? .semibold : .regular))
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(on ? Theme.ink : (tint ?? Theme.muted))
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .overlay(alignment: .top) {
            if on {
                Capsule().fill(Theme.accent).frame(height: 3).padding(.horizontal, 12).offset(y: -1)
                    .matchedGeometryEffect(id: "mark", in: ns)
            }
        }
        .contentShape(.rect)
    }

    private func tabButton(_ item: Item) -> some View {
        let on = item.tab == selection
        return Button {
            guard !on else { onRetap?(item.tab); return }
            withAnimation(reduce ? .easeOut(duration: 0.12) : .spring(response: 0.34, dampingFraction: 0.72)) { selection = item.tab }
        } label: {
            column(symbol: item.symbol, title: item.tab.title, on: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.tab.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Раніше тут був градієнт під плаваючою панеллю; плоска смуга сама непрозора.
struct TabBarBackdrop: View {
    var body: some View { Color.clear.frame(height: 0).allowsHitTesting(false) }
}

/// Чи видно екранну клавіатуру: панель на цей час ховається.
struct KeyboardWatcher: ViewModifier {
    @Binding var shown: Bool

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in shown = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in shown = false }
    }
}

// MARK: Порядок карток

/// Порядок карток, який вибрав користувач. Без вибору - головна першою.
@MainActor @Observable
final class CardOrder {
    static let shared = CardOrder()
    private static let key = "cardOrder"

    private(set) var ids: [Int] = UserDefaults.standard.array(forKey: CardOrder.key) as? [Int] ?? []

    func set(_ new: [Int]) {
        ids = new
        UserDefaults.standard.set(new, forKey: Self.key)
    }

    func sorted(_ cards: [API.Card]) -> [API.Card] {
        guard !ids.isEmpty else { return cards.sorted { $0.isPrimary && !$1.isPrimary } }
        let rank = Dictionary(ids.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return cards.enumerated()
            .sorted { (rank[$0.element.id] ?? ids.count + $0.offset) < (rank[$1.element.id] ?? ids.count + $1.offset) }
            .map(\.element)
    }

    /// Кладе картку на `target` місце й запам'ятовує порядок усієї колоди.
    func move(_ id: Int, to target: Int, in cards: [API.Card]) {
        var list = cards.map(\.id)
        guard let from = list.firstIndex(of: id) else { return }
        list.remove(at: from)
        list.insert(id, at: min(max(target, 0), list.count))
        set(list)
    }
}

/// Лист «Порядок»: картки в рядок, тягни за ручку - порядок збережеться й на головній.
struct CardReorderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var cards: [API.Card]
    let onDone: ([API.Card]) -> Void

    init(cards: [API.Card], onDone: @escaping ([API.Card]) -> Void) {
        _cards = State(initialValue: cards)
        self.onDone = onDone
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(cards) { c in
                    HStack(spacing: 14) {
                        VirtualCardView(number: c.maskedNumber, expiry: nil, holder: nil, look: c.look, frozen: c.isBlocked, compact: true)
                            .frame(width: 92)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.look.name.isEmpty ? L("Картка •• \(c.maskedNumber.suffix(4))").s : c.look.name)
                                .font(Theme.ui(style: .body, .semibold)).lineLimit(1)
                            Text(c.isBlocked ? L("Заморожена").s : (c.isPrimary ? L("Головна").s : "•• \(c.maskedNumber.suffix(4))"))
                                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(Rectangle().fill(Theme.surface.opacity(0.7)))
                    .listRowSeparatorTint(Theme.line)
                }
                .onMove { from, to in
                    withAnimation(.smooth) { cards.move(fromOffsets: from, toOffset: to) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .environment(\.editMode, .constant(.active))
            .sensoryFeedback(.impact(weight: .light), trigger: cards.map(\.id))
            .navigationTitle(L("Порядок карток").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Скинути").s) {
                        CardOrder.shared.set([])
                        withAnimation(.smooth) { cards = CardOrder.shared.sorted(cards) }
                    }
                    .disabled(CardOrder.shared.ids.isEmpty && cards.first?.isPrimary != false)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Готово").s) {
                        CardOrder.shared.set(cards.map(\.id))
                        onDone(cards)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
