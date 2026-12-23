import SwiftUI

/// Картки: стрічка карток угорі, під нею все про вибрану - статус, дизайн, баланс, активність і дії.
struct CardsTab: View {
    private struct Req: Identifiable { let card: API.Card; let revealed: API.Revealed; var id: Int { card.id } }
    @Environment(AppModel.self) private var model
    @State private var cards: [API.Card] = []
    @State private var account: API.Account?
    @State private var monthOut: Double?
    @State private var index = 0
    @State private var revealed: API.Revealed?
    @Environment(\.scenePhase) private var phase
    @State private var requisites: API.Revealed?
    @State private var issuing = false
    @State private var reordering = false
    @State private var designing: API.Card?
    @State private var topping: API.Card?
    @State private var confirmClose = false
    @State private var screen = Screen()
    @State private var loaded = false
    @State private var copied = false

    private var card: API.Card? { cards.indices.contains(index) ? cards[index] : nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if loaded && cards.isEmpty {
                        empty
                    } else {
                        carousel
                        if let card { details(card) }
                    }
                    ErrorSection(error: screen.error)
                }
                .background(alignment: .top) { glow }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 110)
            }
            .scrollsToTopOnRetap(.cards)
            .scrimOnScroll()
            .auroraBackground()
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(trigger: cards.map(\.isBlocked)) { old, new in
                // заморозка - попередження, розморозка - успіх; зміна порядку чи кількості нічого не чіпає
                let a = old.filter { $0 }.count, b = new.filter { $0 }.count
                return old.count != new.count || a == b ? nil : (b > a ? .warning : .success)
            }
            .onChange(of: cards.map(\.isBlocked)) { old, new in
                guard old.count == new.count, new.filter({ $0 }).count > old.filter({ $0 }).count else { return }
                Task { await crackle() }
            }
            .task { await load() }
            .refreshable { await load() }
            .onChange(of: index) { revealed = nil }
            // номер і CVV на екрані - не довше хвилини й не в тлі
            .onChange(of: phase) { _, p in if p != .active { revealed = nil; requisites = nil } }
            .task(id: revealed?.cardNumber) {
                guard revealed != nil else { return }
                try? await Task.sleep(for: .seconds(20))
                if !Task.isCancelled { withAnimation(.smooth) { revealed = nil } }
            }
            .sheet(isPresented: $issuing) { IssueCardView { await load() } }
            .sheet(isPresented: $reordering) {
                CardReorderSheet(cards: cards) { new in
                    let current = card?.id
                    withAnimation(.smooth) { cards = new; index = new.firstIndex { $0.id == current } ?? 0 }
                }
            }
            .sheet(item: Binding(get: { requisites.flatMap { r in card.map { Req(card: $0, revealed: r) } } }, set: { if $0 == nil { requisites = nil } })) { r in
                CardRequisitesView(card: r.card, revealed: r.revealed, accountNumber: account?.accountNumber).presentationDetents([.large])
            }
            .sheet(item: $designing) { c in CardDesignPicker(card: c) { await load() } }
            .sheet(item: $topping) { c in
                AmountSheet(title: L("На картку").s, action: L("Поповнити").s, hint: L("З головного рахунку на картку.").s, amount: 500) { a in
                    try await model.api.topUpCard(c.id, a)
                    Task { await load() }
                    return .credited("\(L("Картка").s) •• \(c.maskedNumber.suffix(4))", L("Поповнення картки").s, a, symbol: "creditcard.fill")
                }
            }
            .confirmationDialog(L("Закрити картку назавжди?").s, isPresented: $confirmClose, titleVisibility: .visible) {
                Button(L("Закрити картку").s, role: .destructive) {
                    if let card { act { try await model.api.closeCard(card.id) } }
                }
            }
        }
    }

    /// Яскраві відтінки під колір картки: темні кольори (графіт, чорний) тягнуть малиново-золоті, щоб панель не була сірою.
    static func tints(_ c: CardColor) -> (Color, Color) {
        switch c {
        case .graphite, .black: (Theme.auraGold, Theme.auraCool)
        case .white, .sand, .gold: (Theme.auraGold, Theme.auraBronze)
        default: (c.partner, c.base)
        }
    }

    /// Подложка: світіння кольору вибраної картки за стрічкою.
    private var glow: some View {
        // світіння кольору картки прибране: картка й так найяскравіша річ на екрані
        Color.clear.allowsHitTesting(false)
    }

    private func load() async {
        async let c = model.api.cards()
        async let a = model.api.account()
        async let h = model.api.history()
        cards = CardOrder.shared.sorted(((try? await c) ?? []).filter { !$0.isClosed })
        account = try? await a
        // той самий підрахунок, що на головній і в «Операціях»: гроші, відкладені собі, не є витратою
        monthOut = (try? await h).map { Spend.total($0, month: .now) }
        index = min(index, max(cards.count - 1, 0))
        loaded = true
    }

    private func act(_ work: @escaping () async throws -> Void) {
        Task {
            if await screen.run(work) { await load() }
        }
    }

    /// Іній хрустить: дрібні різкі поштовхи, поки він росте.
    private func crackle() async {
        let tap = UIImpactFeedbackGenerator(style: .rigid)
        for _ in 0..<7 {
            try? await Task.sleep(for: .milliseconds(Int.random(in: 60...150)))
            tap.impactOccurred(intensity: .random(in: 0.25...0.6))
        }
    }

    // MARK: Тло, шапка, стрічка

    private var header: some View {
        HStack(spacing: 10) {
            if let card { title(card) }
            Spacer(minLength: 8)
            if cards.count > 1 {
                Button { reordering = true } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(Theme.ui(style: .subheadline, .semibold))
                        .frame(width: 44, height: 44)
                        .glassCircle()
                        .foregroundStyle(Theme.ink)
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(L("Порядок карток").s)
            }
            Button { issuing = true } label: {
                Image(systemName: "plus")
                    .font(Theme.ui(style: .body, .semibold))
                    .frame(width: 44, height: 44)
                    .glassCircle()
                    .foregroundStyle(Theme.ink)
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("Випустити").s)
        }
        .padding(.top, 6)
    }

    /// Чия картка зараз угорі: назва й стан. Під самою карткою лишаються тільки дії.
    private func title(_ c: API.Card) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(c.look.name.isEmpty ? L("Картка •• \(c.maskedNumber.suffix(4))").s : c.look.name)
                .font(Theme.ui(22, .bold)).tracking(-0.4)
            Group {
                if c.isBlocked {
                    Label(L("Заморожена").s, systemImage: "snowflake").foregroundStyle(Theme.ink)
                } else if let e = c.expiryDisplay {
                    Text((c.isPrimary ? L("Головна").s + " · " : "") + L("до \(e)").s).foregroundStyle(Theme.muted)
                }
            }
            .font(Theme.ui(style: .footnote, .medium))
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .contentTransition(.opacity)
        .animation(.smooth(duration: 0.25), value: index)
        .accessibilityElement(children: .combine)
    }

    private var empty: some View {
        VStack(spacing: 18) {
            VirtualCardView(number: "•••• •••• •••• ••••", expiry: nil, holder: nil,
                            look: CardLook(material: .glass, color: .graphite, pattern: .waves))
                .opacity(0.6)
            Text(L("Карток ще немає").s).font(Theme.ui(style: .title3, .bold))
            Text(L("Випустіть віртуальну картку й зберіть її вигляд: матеріал, колір, візерунок.").s)
                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center).expertOnly()
            Button(L("Випустити картку").s) { issuing = true }.buttonStyle(InkButton())
        }
        .frame(maxWidth: .infinity)
    }

    private var carousel: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { i, c in
                        FlipCard(flipped: i == index && revealed != nil) {
                            VirtualCardView(number: c.maskedNumber, expiry: c.expiryDisplay, holder: c.holderName,
                                            look: c.look, frozen: c.isBlocked)
                        } back: {
                            CardBack(look: c.look, number: revealed?.cardNumber ?? c.maskedNumber,
                                     cvv: revealed?.cvv ?? "•••", expiry: c.expiryDisplay, holder: c.holderName)
                        }
                        .animation(.spring(response: 0.6, dampingFraction: 0.78), value: revealed?.cardNumber)
                        .tilt()
                        .onTapGesture { if i == index { toggleReveal(c) } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(spoken(c, at: i))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint(Tx("Показати реквізити", "Show details", "Показать реквизиты"))
                        .accessibilityAction { if i == index { toggleReveal(c) } }
                        .contextMenu {
                            if cards.count > 1 {
                                if i > 0 { Button(L("На початок").s, systemImage: "arrow.up.to.line") { moveCard(c, to: 0) } }
                                if i > 0 { Button(L("Лівіше").s, systemImage: "arrow.left") { moveCard(c, to: i - 1) } }
                                if i < cards.count - 1 { Button(L("Правіше").s, systemImage: "arrow.right") { moveCard(c, to: i + 1) } }
                                Button(L("Порядок карток").s, systemImage: "arrow.up.arrow.down") { reordering = true }
                            }
                            if i == index, let n = revealed?.cardNumber {
                                Button(L("Скопіювати номер картки").s, systemImage: "creditcard") { model.copy(n.filter(\.isNumber)) }
                            }
                            if let n = account?.accountNumber {
                                Button(L("Скопіювати номер рахунку").s, systemImage: "doc.on.doc") { model.copy(n) }
                            }
                        }
                        .containerRelativeFrame(.horizontal)
                        .scrollTransition(axis: .horizontal) { v, phase in
                            v.scaleEffect(phase.isIdentity ? 1 : 0.86)
                                .opacity(phase.isIdentity ? 1 : 0.5)
                                .rotation3DEffect(.degrees(phase.value * -28), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                                .blur(radius: phase.isIdentity ? 0 : 2)
                        }
                        .id(c.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: Binding<Int?>(get: { card?.id }, set: { v in if let v, let i = cards.firstIndex(where: { $0.id == v }) { index = i } }))
            .scrollClipDisabled()
            .animation(.smooth, value: card?.isBlocked)
            .sensoryFeedback(.selection, trigger: index)
            if cards.count > 1 {
                HStack(spacing: 0) {
                    ForEach(cards.indices, id: \.self) { i in
                        // точка - кнопка: торкнувся - карусель їде до картки
                        Button { withAnimation(.smooth) { index = i } } label: {
                            Capsule().fill(i == index ? Theme.ink : Theme.line).frame(width: i == index ? 26 : 8, height: 4)
                                .frame(width: i == index ? 34 : 16, height: 28)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Tx("Картка", "Card", "Карта") + " \(i + 1) / \(cards.count)")
                    }
                    Text("\(index + 1) / \(cards.count)")
                        .font(Theme.ui(style: .caption1, .semibold)).monospacedDigit().foregroundStyle(.secondary)
                        .contentTransition(.numericText(value: Double(index)))
                        .padding(.leading, 6)
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.7), value: index)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func moveCard(_ c: API.Card, to target: Int) {
        CardOrder.shared.move(c.id, to: target, in: cards)
        withAnimation(.smooth) {
            cards = CardOrder.shared.sorted(cards)
            index = cards.firstIndex { $0.id == c.id } ?? index
        }
    }

    /// Підпис картки для VoiceOver: назва, останні цифри, стан, місце в колоді.
    private func spoken(_ c: API.Card, at i: Int) -> String {
        var parts: [String] = [c.look.name.isEmpty ? L("Картка").s : c.look.name]
        parts.append("•• " + String(c.maskedNumber.suffix(4)))
        if c.isBlocked { parts.append(L("Заморожена").s) }
        if c.isPrimary { parts.append(L("Головна").s) }
        parts.append("\(i + 1) / \(cards.count)")
        return parts.joined(separator: ", ")
    }

    private func toggleReveal(_ c: API.Card) {
        if revealed != nil { revealed = nil } else { act { revealed = try await model.api.reveal(c.id) } }
    }

    // MARK: Вибрана картка

    private func details(_ c: API.Card) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 0) {
                RoundAction(title: L("Реквізити").s, symbol: "list.bullet.rectangle") {
                    act { requisites = try await model.api.reveal(c.id) }
                }
                RoundAction(title: c.isBlocked ? L("Розморозити").s : L("Заморозити").s, symbol: c.isBlocked ? "sun.max" : "snowflake",
                            on: c.isBlocked) {
                    act { try await model.api.toggleCardBlock(c.id) }
                }
                RoundAction(title: L("Вигляд").s, symbol: "paintpalette") { revealed = nil; designing = c }
                NavigationLink { SecurityView() } label: { RoundActionLabel(title: "PIN", symbol: "lock") }
                    .buttonStyle(PressScale())
            }
            Surface { LearnLink(.hold).padding(.horizontal, 16).padding(.vertical, 8) }.expertOnly()
            VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(c.isPrimary ? L("Баланс рахунку").s : L("Баланс картки").s).caption()
                        Spacer()
                        if c.isPrimary {
                            Text(L("Головна").s)
                                .font(Theme.ui(style: .caption1, .semibold))
                                .foregroundStyle(Theme.accentText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Theme.accent.opacity(0.14), in: .rect(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.accent.opacity(0.35), lineWidth: 0.6))
                        }
                    }
                    BigAmount(value: c.displayBalance ?? 0, size: 38)
                    if c.isPrimary {
                        // головна картка не має окремих грошей - вона платить з рахунку
                        Text(L("Головна картка списує з основного рахунку.").s).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                    }
                    // сума рахунку: під іншими картками вона видавала б чужі витрати за їхні
                    if c.isPrimary, let monthOut {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(L("За місяць витрачено").s).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                            Spacer()
                            BigAmount(value: monthOut, size: 17)
                        }
                    }
                    Button { topping = c } label: {
                        Label(L("Поповнити картку").s, systemImage: "plus")
                            .font(Theme.ui(style: .body, .semibold))
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Theme.accent, in: .rect(cornerRadius: 10, style: .continuous))
                            .foregroundStyle(Theme.onAccent)
                    }
                    .buttonStyle(PressScale())
                }
                .padding(16)
                .glass(26)
            Surface {
                VStack(alignment: .leading, spacing: 0) {
                    row(copied ? L("Номер рахунку скопійовано").s : L("Скопіювати номер рахунку").s,
                        symbol: copied ? "checkmark.circle.fill" : "doc.on.doc") { copyAccount() }
                    if !c.isPrimary {
                        Rule()
                        row(L("Зробити головною").s, symbol: "star") { act { try await model.api.setPrimary(c.id); CardOrder.shared.move(c.id, to: 0, in: cards) } }
                    }
                    Rule()
                    row(L("Закрити картку").s, symbol: "xmark.circle", destructive: true) { confirmClose = true }
                }
            }
            .sensoryFeedback(.success, trigger: copied) { _, v in v }
        }
        .disabled(screen.busy)
    }

    private func copyAccount() {
        guard let n = account?.accountNumber else { return }
        UIPasteboard.general.string = n
        withAnimation(.snappy) { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(.snappy) { copied = false }
        }
    }

    private func row(_ title: String, symbol: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 22).contentTransition(.symbolEffect(.replace))
                Text(title).contentTransition(.opacity)
                Spacer()
                if !destructive { Image(systemName: "chevron.right").font(Theme.ui(style: .footnote, .bold)).foregroundStyle(.tertiary) }
            }
            .foregroundStyle(destructive ? Theme.alert : Theme.ink)
            .padding(16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Кругла скляна дія під карткою, як у гаманці.
struct RoundAction: View {
    let title: String
    let symbol: String
    var on = false
    var solid = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { RoundActionLabel(title: title, symbol: symbol, on: on, solid: solid) }
            .buttonStyle(PressScale())
            .sensoryFeedback(.impact(weight: .light), trigger: on)
    }
}

struct RoundActionLabel: View {
    let title: String
    let symbol: String
    var on = false
    /// Головна дія ряду: темна плитка.
    var solid = false

    var body: some View {
        let fill = on ? Theme.accent : solid ? Theme.bar : Theme.surface
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(Theme.ui(21, .semibold))
                .frame(width: 58, height: 58)
                .foregroundStyle(on ? Theme.onAccent : solid ? .white : Theme.ink)
                .background(fill, in: .rect(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on || solid ? fill : Theme.line2, lineWidth: 0.9))
            Text(title).font(Theme.ui(style: .caption1, .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(Theme.ink)
    }
}

/// Рядок «назва - значення» всередині поверхні.
struct Line2: View {
    let title: String
    let value: String

    init(_ title: String, _ value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
        .padding(16)
    }
}

/// Вигляд плитки без власної дії - для NavigationLink.
struct TileLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol)
                .font(Theme.ui(17, .medium))
                .frame(width: 42, height: 42)
                .background(Theme.ink, in: .rect(cornerRadius: 12, style: .continuous))
                .foregroundStyle(Theme.onInk)
            Spacer(minLength: 18)
            Text(title).font(Theme.ui(style: .subheadline, .semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
        .padding(14)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.corner, style: .continuous))
        .contentShape(.rect)
    }
}
