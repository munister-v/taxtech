import SwiftUI

// MARK: Нижня панель

/// Плавуча нічна панель: чотири вкладки й лаймова кнопка сканера посередині. Вибрана світиться білим
/// на м'якій плямі, яка переїжджає за пальцем.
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
    /// Телефон із кнопкою «Додому»: низ екрана без відступу.
    var grounded = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var ns

    var body: some View {
        let half = onScan == nil ? items.count : (items.count + 1) / 2
        HStack(spacing: 2) {
            ForEach(items.prefix(half)) { tabButton($0) }
            if let onScan { scan(onScan) }
            ForEach(items.dropFirst(half)) { tabButton($0) }
        }
        .padding(6)
        .background(Theme.night, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.8))
        .shadow(color: Theme.night.opacity(0.28), radius: 18, y: 8)
        .padding(.horizontal, 12)
        // над смужкою «додому» панель сидить нижче, ніж просить система: під нею не лишається порожнечі
        .padding(.bottom, grounded ? 10 : -10)
        .padding(.top, 8)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: selection)
    }

    /// Торкання - сканер; довге утримання - вставити посилання на оплату з буфера.
    private func scan(_ go: @escaping () -> Void) -> some View {
        Menu {
            Button(Tx("Сканувати QR", "Scan QR", "Сканировать QR"), systemImage: "qrcode.viewfinder", action: go)
            if let onPaste {
                Button(L("Вставити посилання на оплату").s, systemImage: "doc.on.clipboard", action: onPaste)
            }
        } label: {
            Image(systemName: "qrcode.viewfinder").font(Theme.ui(23, .semibold))
                .foregroundStyle(Theme.onAccent)
                .frame(width: 56, height: 52)
                .background(Theme.accent, in: .rect(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 6)
                .contentShape(.rect)
        } primaryAction: { go() }
        .menuStyle(.button)
        .buttonStyle(PressScale())
        .accessibilityLabel(Tx("Сканувати QR", "Scan QR", "Сканировать QR"))
    }

    private func tabButton(_ item: Item) -> some View {
        let on = item.tab == selection
        return Button {
            guard !on else { onRetap?(item.tab); return }
            withAnimation(reduce ? .easeOut(duration: 0.12) : .spring(response: 0.34, dampingFraction: 0.76)) { selection = item.tab }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: item.symbol)
                    .symbolVariant(on ? .fill : .none)
                    .font(Theme.ui(19, on ? .semibold : .regular))
                    .symbolEffect(.bounce.up, options: .speed(1.4), value: on && !reduce)
                    .frame(height: 23)
                Text(item.tab.title)
                    .font(Theme.ui(11, on ? .bold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundStyle(.white.opacity(on ? 1 : 0.62))
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.12))
                        .matchedGeometryEffect(id: "mark", in: ns)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.tab.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Папір під плавучою панеллю густішає донизу: рядки списку не сперечаються з підписами вкладок.
struct TabBarBackdrop: View {
    var body: some View {
        LinearGradient(stops: [.init(color: Theme.bg.opacity(0), location: 0), .init(color: Theme.bg.opacity(0.92), location: 0.55), .init(color: Theme.bg, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .padding(.top, -22)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
    }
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
