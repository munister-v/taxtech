import Charts
import SwiftUI

/// Огляд: привітання, інвертована панель балансу, круглі дії, картки, податки, динаміка, отримувачі, операції.
struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @State private var bank = BankModel()
    @State private var me: API.Me?
    @State private var unread = 0
    @State private var spark: [Double] = []
    @State private var sheet: Sheet?
    @State private var prefill = ""
    @State private var showProfile = false
    @State private var showTerminal = false
    @State private var showFX = false
    @State private var showScan = false
    @State private var selected: API.Transaction?
    @State private var hits: [API.Product] = []
    @State private var ringIn = false
    @State private var edge = ScrollEdge()
    /// На низькому екрані місту лишається менше неба: дії під карткою мають бути видні одразу.
    @State private var tall = true
    let open: (RootView.AppTab) -> Void

    enum Sheet: String, Identifiable {
        case topUp, byCard, byAccount
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    HomeShelf(days: dailySpend, gift: bank.history.first(where: Gift.waits)).padding(.top, 22).rise(4)
                    VStack(spacing: 12) {
                        activity.rise(4)
                        spending.redacted(reason: bank.loaded ? [] : .placeholder).rise(6)
                        HStack(spacing: 12) {
                            taxesCard
                            if Build.shop, let hit = hits.first { shopCard(hit) }
                        }
                        .frame(height: Build.shop && !hits.isEmpty ? 176 : 144)
                        .rise(5)
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 16)
                    .padding(.bottom, 32)
                }
            }
            .scrollIndicators(.hidden)
            .scrollsToTopOnRetap(.overview)
            .onGeometryChange(for: Bool.self) { $0.size.height > 700 } action: { tall = $0 }
            // термінал і валютні рахунки світлі: під ними годинник знову темний
            .onChange(of: edge.night && !showTerminal && !showFX, initial: true) { _, on in model.nightTop = on }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                // потягнули вниз: колода розсувається, Лупо визирає вище
                let pull = min(max(-y, 0), 160)
                if pull != edge.pull { edge.pull = pull }
                // крок 0.05: тіло головної не перераховується на кожен піксель прокрутки
                let e = (min(max(y / 70, 0), 1) * 20).rounded() / 20
                if e != edge.value { edge.value = e }
            }
            .screenBackground(.clean)
            .overlay(alignment: .top) { EdgeScrim(edge: edge) }
            .toolbar(.hidden, for: .navigationBar)
            .task { await load() }
            #if DEBUG
            .onAppear {
                let env = ProcessInfo.processInfo.environment
                if env["KOPIYKA_POS"] == "1" { showTerminal = true }
                if env["KOPIYKA_FX"] == "1" { showFX = true }
                if env["KOPIYKA_SCAN"] != nil { showScan = true }
                if let c = env["KOPIYKA_PAY"] { model.payCode = PayCode(code: c) }
            }
            #endif
            .refreshable { await load() }
            .sheet(item: $sheet) { s in
                switch s {
                case .topUp: TopUpView { await load() }
                case .byCard: TransferView(balance: bank.account?.balance ?? 0, startByCard: true) { await load() }
                case .byAccount: TransferView(balance: bank.account?.balance ?? 0, startRecipient: prefill) { await load() }
                }
            }
            .fullScreenCover(isPresented: $showFX) { NavigationStack { AccountsView() } }
            .fullScreenCover(isPresented: $showScan) {
                QRScanView { code in
                    showScan = false
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    // let the scanner close before the invoice sheet comes up
                    Task { try? await Task.sleep(for: .milliseconds(350)); model.accept(code) }
                }
            }
            .onChange(of: model.syncTick) { _, _ in Task { await load() } }
            .fullScreenCover(isPresented: $showTerminal, onDismiss: { Task { await load() } }) { PosTerminalView() }
            .sheet(isPresented: $showProfile) { ProfileView().presentationDragIndicator(.visible) }
            .sheet(item: $selected) { tx in TransactionDetailView(tx: tx) }
        }
    }

    private func load() async {
        if me == nil {
            me = model.api.cached("auth/me")
            spark = (model.api.cached("analytics/balance-history?days=30", as: [API.BalancePoint].self) ?? []).map(\.balance)
        }
        async let b: Void = bank.load(model.api)
        async let m = model.api.me()
        async let u = model.api.unreadCount()
        async let line = model.api.balanceHistory(days: 30)
        if let v = try? await m { me = v }
        if let v = try? await line { spark = v.map(\.balance) }
        if let v = try? await u { unread = v; PushCenter.shared.unread(v) }
        await b
        if !Task.isCancelled { model.serverTrouble = bank.error != nil }
        // «Решта» щодня: внесок іде сам, коли відкрили застосунок
        if bank.error == nil, let n = bank.account?.accountNumber, let put = await ChangeJar.sweep(model.api, account: n, history: bank.history) {
            model.showToast("\(L("Відкладено").s) \(Format.short(put))", symbol: "target")
            await bank.load(model.api)
        }
        if Build.shop, hits.isEmpty {
            hits = ((try? await model.api.catalog(search: "", page: 1, sort: "stock", perPage: 40))?.items ?? [])
                .filter { ["HOT", "TOP", "NEW"].contains($0.badge ?? "") }
        }
    }

    // MARK: Шапка з балансом

    /// Живе тло, привітання, великий баланс, картка-предмет, що нахиляється за телефоном, і круглі дії.
    private var hero: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
            HStack(spacing: 12) {
                // без кружка-аватарки: привітання й ім'я самі ведуть у профіль
                Button { showProfile = true } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Self.greeting).font(Theme.ui(style: .footnote, .medium)).foregroundStyle(.white.opacity(0.66))
                        HStack(spacing: 5) {
                            Text(firstName).font(Theme.ui(22, .bold)).tracking(-0.3).lineLimit(1).foregroundStyle(.white)
                            Image(systemName: "chevron.right").font(Theme.ui(12, .bold)).foregroundStyle(.white.opacity(0.5))
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Профіль").s)
                Spacer()
                Button { model.route = .search } label: {
                    Image(systemName: "magnifyingglass").font(Theme.ui(17, .semibold)).foregroundStyle(.white).nightGlyph()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Пошук").s)
                GearButton(night: true)
                NavigationLink { NoticesView() } label: {
                    Image(systemName: "bell").font(Theme.ui(17, .semibold)).foregroundStyle(.white)
                        .symbolEffect(.wiggle, value: unread)
                        .nightGlyph()
                        .overlay(alignment: .topTrailing) {
                            if unread > 0 {
                                Circle().fill(Theme.alert).frame(width: 11, height: 11)
                                    .overlay(Circle().strokeBorder(Theme.sky, lineWidth: 2))
                                    .offset(x: -1, y: 1)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: unread > 0)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(unread > 0 ? L("Сповіщення, нових: \(unread)").s : L("Сповіщення").s)
            }
            .padding(.top, 8)
            .rise(0)

            accountPanel
                .padding(.top, tall ? 22 : 12)
                .rise(1)
            }
            .padding(.bottom, (tall ? 62 : 8) + Self.cardOverlap)
            .nightPlane(horizon: Self.cardOverlap - HeroDeck.head + (tall ? 46 : 22))
            .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY >= 56 } action: { edge.night = $0 }

            // картка лежить на стику ночі й паперу
            heroCard.padding(.top, -Self.cardOverlap).rise(2)

            HStack(spacing: 0) {
                RoundAction(title: L("Переказ").s, symbol: "arrow.right", solid: true) { prefill = ""; sheet = .byAccount }
                RoundAction(title: L("Поповнити").s, symbol: "arrow.down.to.line") { sheet = .topUp }
                RoundAction(title: L("На картку").s, symbol: "creditcard") { sheet = .byCard }
                RoundAction(title: L("Термінал").s, symbol: "wave.3.right") { showTerminal = true }
            }
            .padding(.top, 20)
            .rise(3)
        }
        .padding(.horizontal, Theme.gutter)
    }

    /// Скільки колоди заходить на нічну площину: Лупо над карткою й дві третини самої картки.
    private static let cardOverlap: CGFloat = 230

    /// Рахунок просто на небі: номер і великий баланс. Без окремої панелі - площина сама є панеллю.
    private var accountPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button { if let n = bank.account?.accountNumber { model.copy(n) } } label: {
                    HStack(spacing: 6) {
                        Text(bank.account?.accountNumber ?? "KP-000000").monospacedDigit()
                        Image(systemName: "doc.on.doc").font(Theme.ui(12, .medium)).opacity(0.7)
                    }
                    .font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(.white.opacity(0.66))
                    .frame(minHeight: 30).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .redacted(reason: bank.loaded ? [] : .placeholder)
                .accessibilityLabel(L("Скопіювати номер рахунку").s)
                .accessibilityValue(bank.account?.accountNumber ?? "")
                Spacer(minLength: 12)
                // маленька лінія місяця: торкання відкриває баланс у часі
                if spark.count > 2, Set(spark).count > 1 {
                    Button { model.route = .balance } label: {
                        BalanceSpark(values: spark).frame(width: 92, height: 30).padding(.leading, 16).frame(height: 44).contentShape(.rect)
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(Tx("Баланс у часі", "Balance over time", "Баланс во времени"))
                    .transition(.opacity)
                }
            }
            .frame(height: 30)
            HeroBalance(balance: bank.account?.balance, loaded: bank.loaded)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Головна картка великою: решта колоди визирає з-за неї. Торкання відкриває «Carte».
    private var heroCard: some View {
        HeroDeck(cards: Array(CardOrder.shared.sorted(bank.cards.filter { !$0.isClosed }).prefix(3)),
                 balance: bank.account?.balance, edge: edge, loaded: bank.loaded) { open(.cards) }
            .sensoryFeedback(.impact(weight: .light), trigger: bank.cards.count)
    }

    private var firstName: String {
        DisplayName.of(me?.fullName).split(separator: " ").first.map(String.init) ?? Brand.name
    }

    static var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: L("Доброго ранку").s
        case 12..<18: L("Добрий день").s
        case 18..<23: L("Добрий вечір").s
        default: L("Доброї ночі").s
        }
    }

    // MARK: Картки під шапкою

    private var activity: some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text(L("Останні").s).caption()
                Spacer()
                Button { open(.operations) } label: {
                    HStack(spacing: 4) {
                        Text(L("Усі").s)
                        Image(systemName: "chevron.right").font(Theme.ui(10, .bold))
                    }
                    .font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.accentText)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 4)
            if !bank.loaded {
                ForEach(0..<3, id: \.self) { _ in SkeletonRow() }
                Spacer().frame(height: 6)
            } else if bank.history.isEmpty {
                VStack(spacing: 6) {
                    LupoView().frame(width: 116)
                    Text(L("Операцій ще немає").s).font(Theme.ui(style: .body, .semibold))
                    Text(L("Перша операція з'явиться тут").s).font(Theme.ui(style: .footnote, .regular)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity).padding(22)
            } else {
                ForEach(Array(bank.history.prefix(4).enumerated()), id: \.element.id) { i, tx in
                    Button { selected = tx } label: { ActivityRow(tx: tx).contentShape(.rect) }
                        .buttonStyle(RowPress())
                    if i < min(bank.history.count, 4) - 1 { Rule().padding(.leading, 68) }
                }
                Spacer().frame(height: 6)
            }
        }
    }

    /// Витрати місяця: сума, порівняння з минулим і стовпчики днів.
    private var spending: some View {
        let out = Spend.total(bank.history, month: .now), prev = Spend.before(bank.history, month: .now)
        let days = dailySpend
        let top = max(days.max() ?? 1, 1)
        // без витрат стовпчики лише позначають дні: нижчі, щоб порожня картка не займала пів екрана
        let quiet = out == 0 && (days.max() ?? 0) == 0
        let barHeight: CGFloat = quiet ? 10 : 70
        return Button { open(.operations) } label: {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Витрати цього місяця").s).font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Self.compact(out)).font(Theme.ui(28, .bold)).monospacedDigit()
                        if prev > 0 {
                            let d = (out - prev) / prev * 100
                            Text(L("\(d >= 0 ? "+" : "−")\(Int(abs(d).rounded()))% до минулого").s)
                                .font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(out > prev ? Theme.expense : Theme.income)
                        }
                    }
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, v in
                            Capsule()
                                .fill(i == days.count - 1 ? Theme.accent : (v > 0 ? Theme.column : Theme.ink.opacity(0.1)))
                                .frame(height: max(4, barHeight * CGFloat(ringIn ? v / top : 0.05)))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: barHeight + 2, alignment: .bottom)
                    .padding(.top, quiet ? 10 : 14)
                    .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.8).delay(0.2)) { ringIn = true } }
                }
                .padding(18)
            }
        }
        .buttonStyle(PressScale())
    }

    /// Витрати по днях поточного місяця з історії операцій.
    private var dailySpend: [Double] {
        let cal = Calendar.current
        let today = cal.component(.day, from: .now)
        var days = Array(repeating: 0.0, count: max(today, 1))
        let start = cal.date(from: cal.dateComponents([.year, .month], from: .now)) ?? .now
        for tx in bank.history where tx.isSpent && tx.date >= start {
            let d = cal.component(.day, from: tx.date) - 1
            if days.indices.contains(d) { days[d] += tx.amount }
        }
        return days
    }

    private var taxesCard: some View {
        let next = TaxDeadline.upcoming(group: nil).first
        let left = next.map { max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Calendar.current.startOfDay(for: $0.date)).day ?? 0) } ?? 0
        return Button { open(.taxes) } label: {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Податки").s).font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text(L("\(left) дн.").s).font(Theme.ui(28, .bold)).monospacedDigit()
                        .foregroundStyle(left <= 7 && next != nil ? Theme.accentText : Theme.ink)
                    Text(next?.title ?? L("Строків немає").s).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).lineLimit(2)
                    if let d = next?.date {
                        Text(d.formatted(.dateTime.day().month(.abbreviated).locale(Lang.current.locale)))
                            .font(Theme.ui(style: .caption1, .semibold)).foregroundStyle(Theme.accentText)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(PressScale())
    }

    private func shopCard(_ p: API.Product) -> some View {
        Button { open(.shop) } label: {
            Card {
                ZStack(alignment: .bottomLeading) {
                    ProductArt(product: p, size: 50, height: 176, showsLabel: false)
                    Text(Self.compact(p.price)).font(Theme.ui(style: .footnote, .bold)).monospacedDigit()
                        .padding(.horizontal, 10).frame(height: 28)
                        .background(Theme.frost, in: .rect(cornerRadius: 10, style: .continuous))
                        .padding(10)
                }
            }
        }
        .buttonStyle(PressScale())
    }

    /// Сума без копійок для вузьких місць.
    static func compact(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(0)).locale(Lang.current.locale)) + " TAX"
    }
}

/// Наскільки прокручено головну. Окремий об'єкт: його читає лише затемнення під годинником, тож прокрутка
/// не перераховує весь екран.
@MainActor @Observable
final class ScrollEdge {
    var value: CGFloat = 0
    /// Наскільки екран відтягнуто донизу понад край.
    var pull: CGFloat = 0
    /// Під годинником нічна шапка. На інших екранах її немає, там завжди папір.
    var night = false
}

struct EdgeScrim: View {
    let edge: ScrollEdge
    var body: some View { Color.clear.frame(height: 0).frame(maxWidth: .infinity).statusScrim(edge.value, night: edge.night) }
}

/// Колода карток, за якою стоїть Лупо: тримає її лапами, затуляє очі, коли баланс сховано, і радіє, коли прийшли гроші.
private struct HeroDeck: View {
    let cards: [API.Card]
    let balance: Double?
    let edge: ScrollEdge
    /// Поки карток не отримано, «Випустити картку» не пропонуємо: вони можуть просто ще не прийти.
    var loaded = true
    let open: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("balanceHidden") private var hidden = false
    @State private var dealt = false
    @State private var joy = false
    @State private var seen: Double?

    /// Сторона кадру Лупо; над карткою видно його до щік.
    private static let lupo: CGFloat = 168, seen: CGFloat = 0.565, step: CGFloat = 13
    static let head = lupo * seen - 12

    var body: some View {
        let pull = reduce ? 0 : edge.pull
        let side = Self.lupo, head = Self.head
        let top = max(head, CGFloat(max(cards.count - 1, 0)) * Self.step)
        ZStack(alignment: .top) {
            ForEach(Array(cards.enumerated().dropFirst().reversed()), id: \.element.id) { i, c in
                card(c).padding(.horizontal, Double(i) * 14).brightness(Double(i) * -0.05)
                    .padding(.top, top)
                    .offset(y: dealt ? CGFloat(i) * -(Self.step + pull * 0.16) : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            LupoView(pose: .bust, hide: hidden, joy: joy, dusk: true)
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 18)
                .offset(y: -12 + (dealt ? 0 : head) - pull * 0.10)
            Button(action: open) {
                if let first = cards.first { card(first) }
                else if loaded { empty }
                else { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panel2).aspectRatio(1.586, contentMode: .fit) }
            }
            .buttonStyle(PressScale())
            .padding(.top, top)
            HStack(spacing: side * 0.42) { paw(-1); paw(1) }
                .frame(width: side)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 18 + side * 0.025)
                .offset(y: top - side * 0.035 + (hidden || !dealt ? 14 : 0))
                .opacity(hidden || !dealt ? 0 : 1)
                .allowsHitTesting(false)
        }
        .animation(reduce ? nil : .spring(response: 0.4, dampingFraction: 0.75), value: hidden)
        .task(id: cards.isEmpty) {
            guard !cards.isEmpty, !dealt else { return }
            try? await Task.sleep(for: .milliseconds(reduce ? 0 : 420))
            withAnimation(reduce ? nil : .spring(response: 0.55, dampingFraction: 0.68)) { dealt = true }
        }
        .onChange(of: balance, initial: true) { _, now in
            defer { seen = now ?? seen }
            guard let now, let seen, now > seen + 0.005, !hidden else { return }
            joy = true
            Task { try? await Task.sleep(for: .seconds(2.4)); joy = false }
        }
    }

    private func card(_ c: API.Card) -> some View {
        VirtualCardView(number: c.maskedNumber, expiry: c.expiryDisplay, holder: nil, look: c.look, frozen: c.isBlocked)
    }

    private func paw(_ side: CGFloat) -> some View {
        Image(uiImage: LupoArt.image("dusk-grip")).resizable()
            .frame(width: Self.lupo * 0.19, height: Self.lupo * 0.13)
            .scaleEffect(x: side, y: 1)
            .accessibilityHidden(true)
    }

    private var empty: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Theme.panel2)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.line2, style: StrokeStyle(lineWidth: 1, dash: [6, 6])))
            .aspectRatio(1.586, contentMode: .fit)
            .overlay {
                VStack(spacing: 12) {
                    Image(systemName: "plus").font(Theme.ui(20, .semibold)).foregroundStyle(Theme.onAccent)
                        .frame(width: 52, height: 52)
                        .background(Theme.accent, in: .circle)
                    Text(L("Випустити картку").s).font(Theme.ui(17, .semibold))
                }
            }
    }
}

/// Баланс у шапці з власним станом: лічильник біжить сам і не чіпає решту головної.
private struct HeroBalance: View {
    let balance: Double?
    let loaded: Bool
    @Environment(AppModel.self) private var model
    @State private var shown: Double = 0
    @AppStorage("balanceHidden") private var hidden = false

    var body: some View {
        Button { withAnimation(.snappy) { hidden.toggle() } } label: {
            HeroAmount(value: shown, hidden: hidden, size: 60, unit: Theme.accent, ink: .white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let balance, !hidden {
                Button(L("Скопіювати баланс").s, systemImage: "doc.on.doc") { model.copy(Format.amount(balance)) }
            }
        }
        .accessibilityLabel(Tx("Баланс", "Balance", "Баланс"))
        .accessibilityValue(hidden ? Tx("Сховано", "Hidden", "Скрыто") : Format.money(balance ?? 0))
        .accessibilityHint(hidden ? L("Показати баланс").s : L("Сховати баланс").s)
        .redacted(reason: loaded ? [] : .placeholder)
        .onChange(of: balance, initial: true) { _, v in
            guard let v else { return }
            withAnimation(.smooth(duration: 0.9)) { shown = v }
        }
        .sensoryFeedback(.success, trigger: shown > 0)
    }
}

/// Біла картка на сірому тлі, як у Revolut: великий радіус, без рамок і тіней.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            .glass(12)
            .contentShape(.rect(cornerRadius: 12, style: .continuous))
    }
}

/// Значок виду операції: тонований круг. Надходження зелені, покупки жовті, перекази сині.
struct TxGlyph: View {
    let tx: API.Transaction
    var size: CGFloat = 46

    static func symbol(_ tx: API.Transaction) -> String {
        switch tx.txType {
        case "payment": "bag.fill"
        case "topup": "plus"
        case "savings": "target"
        case "transfer": Gift(tx) != nil ? "gift.fill" : tx.isIncome ? "arrow.down.left" : "arrow.up.right"
        default: tx.isIncome ? "arrow.down" : "arrow.up"
        }
    }

    /// Чи описує операцію ім'я людини або закладу.
    static func named(_ tx: API.Transaction) -> Bool {
        tx.txType == "transfer" ? tx.person != nil && Gift(tx) == nil : ["payment", "refund", "donation", "marketplace"].contains(tx.txType)
    }

    var body: some View {
        SlipBadge(initials: Self.named(tx) ? Slip.initials(TransactionRow(tx: tx).title) : nil, symbol: Self.symbol(tx), size: size,
                  tint: tx.isIncome ? Theme.income.opacity(0.2) : Theme.accent.opacity(0.34))
    }
}

/// Рядок операції: значок, назва у два рядки, час, сума праворуч з підписом TAX.
struct ActivityRow: View {
    let tx: API.Transaction

    var body: some View {
        let row = TransactionRow(tx: tx)
        HStack(spacing: 14) {
            TxGlyph(tx: tx)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title).font(Theme.ui(style: .body, .medium)).lineLimit(1).minimumScaleFactor(0.9)
                Text([tx.date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Lang.current.locale)), tx.person == nil ? nil : tx.words].compactMap { $0 }.joined(separator: " · "))
                    .font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text((tx.isIncome ? "+" : "−") + Format.amount(tx.amount))
                    .font(Theme.ui(18, .semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(tx.isIncome ? Theme.income : Theme.ink)
                Text("TAX").font(Theme.ui(style: .caption2, .semibold)).foregroundStyle(Theme.muted)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title), \(tx.spokenAmount), " + tx.date.formatted(.dateTime.day().month(.wide).hour().minute().locale(Lang.current.locale)))
    }
}

extension OverviewView {
    /// Сума з копійками лише коли вони є.
    static func compactCents(_ v: Double) -> String {
        Format.short(v)
    }
}

/// Рядок під пальцем: тихе підсвічування замість стискання - список не «дихає» від кожного дотику.
struct RowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Theme.ink.opacity(configuration.isPressed ? 0.05 : 0))
            .animation(.easeOut(duration: configuration.isPressed ? 0.05 : 0.25), value: configuration.isPressed)
    }
}

/// Заглушка рядка операції, поки дані в дорозі: ті самі розміри, що в справжнього рядка, тож список не стрибає.
struct SkeletonRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var dim = false

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.accent.opacity(0.11)).frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 8) {
                Capsule().fill(Theme.accent.opacity(0.11)).frame(width: 150, height: 12)
                Capsule().fill(Theme.accent.opacity(0.07)).frame(width: 96, height: 10)
            }
            Spacer()
            Capsule().fill(Theme.accent.opacity(0.11)).frame(width: 60, height: 14)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .opacity(dim ? 0.45 : 1)
        .onAppear {
            guard !reduce else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { dim = true }
        }
        .accessibilityHidden(true)
    }
}

/// Баланс у шапці: цілі великим, копійки й TAX дрібніше.
struct HeroAmount: View {
    let value: Double
    var hidden = false
    var size: CGFloat = 56
    var unit = Theme.accentText
    var ink = Theme.ink

    var body: some View {
        let s = value.formatted(.number.precision(.fractionLength(2)).locale(Lang.current.locale))
        let sep = Lang.current.locale.decimalSeparator ?? ","
        let parts = s.split(separator: Character(sep), maxSplits: 1).map(String.init)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if hidden {
                Text("••••••").font(Theme.mono(size * 0.8))
                Text(verbatim: "0").font(Theme.mono(size)).frame(width: 0).hidden()   // висота рядка та сама: екран не стрибає
            } else {
                Text(Digits.tight(parts.first ?? s, size: size, tracking: -2)).font(Theme.mono(size, .regular))
                if parts.count > 1, parts[1] != "00" {
                    Text("\(sep)\(parts[1])").font(Theme.mono(24, .regular)).opacity(0.45)
                }
            }
            Text(" TAX").font(Theme.ui(17, .bold)).tracking(1.5).foregroundStyle(unit)
        }
        .monospacedDigit()
        .foregroundStyle(ink)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .contentTransition(.numericText(value: value))
    }
}

/// Великі числа моноширинним шрифтом: роздільник розрядів займає цілу клітинку й рве число навпіл.
/// Тут він підтягується до сусідніх цифр, а самі цифри лишаються рівними колонками.
enum Digits {
    static func tight(_ s: String, size: CGFloat, tracking: CGFloat = 0) -> AttributedString {
        var out = AttributedString()
        let chars = Array(s)
        for (i, ch) in chars.enumerated() {
            var run = AttributedString(String(ch))
            let between: (Int) -> Bool = { j in
                j > 0 && j + 1 < chars.count && chars[j - 1].isNumber && chars[j + 1].isNumber
                    && (chars[j].isWhitespace || ",.'’".contains(chars[j]))
            }
            let isSep = between(i)
            let beforeSep = between(i + 1)
            let pull = ch.isWhitespace ? 0 : size * 0.10   // пробіл у нашому Cousine вже вузький
            if isSep { run.kern = tracking - pull }
            else if beforeSep { run.kern = tracking - (chars[i + 1].isWhitespace ? size * 0.10 : size * 0.09) }
            else { run.kern = tracking }
            out.append(run)
        }
        return out
    }
}

// MARK: Дрібні елементи в стилі TaxTech

/// Велика сума: цілі великим, дробова частина й позначка токена TAX дрібніше.
struct BigAmount: View {
    let value: Double
    var hidden = false
    var size: CGFloat = 46

    var body: some View {
        let s = Format.money(value).replacingOccurrences(of: " TAX", with: "")
        let sep = Lang.current.locale.decimalSeparator ?? ","
        let parts = s.split(separator: Character(sep), maxSplits: 1).map(String.init)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if hidden {
                Text("••••••").font(Theme.ui(size, .semibold))
            } else {
                Text(Digits.tight(parts.first ?? s, size: size, tracking: -size * 0.025)).font(Theme.mono(size, .regular))
                if parts.count > 1, parts[1] != "00" {
                    Text("\(sep)\(parts[1])").font(Theme.ui(size * 0.5, .regular)).foregroundStyle(.secondary)
                }
            }
            Text(" TAX").font(Theme.ui(size * 0.36, .semibold)).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .contentTransition(.numericText())
    }
}

/// Кругла плашка з ініціалами - замість фото.
struct Initials: View {
    let name: String
    var size: CGFloat = 44

    var body: some View {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        Group {
            if letters.contains(where: \.isLetter) || letters.isEmpty {
                Text(letters.isEmpty ? "TT" : letters).font(Theme.ui(size * 0.36, .semibold))
            } else {
                Image(systemName: "person.fill").font(Theme.ui(size * 0.4, .medium)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
            .background(Theme.surface, in: .circle)
            .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
    }
}

/// Значок дії в шапці: без підкладки, лише гліф і зона дотику.
struct RoundGlyph: View {
    let symbol: String

    var body: some View {
        // кнопка шапки: нейтральний круг, як налаштування й дзвоник на головній
        Image(systemName: symbol)
            .font(Theme.ui(16, .medium))
            .foregroundStyle(Theme.ink)
            .frame(width: 40, height: 40)
            .background(Theme.surface, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line2, lineWidth: 1))
            .contentShape(.rect(cornerRadius: 10, style: .continuous))
    }
}

struct RoundIcon: View {
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { RoundGlyph(symbol: symbol) }.buttonStyle(.plain)
    }
}

/// Плитка швидкої дії: значок угорі, підпис унизу.
struct QuickTile: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { TileLabel(title: title, symbol: symbol) }
        .buttonStyle(.plain)
    }
}

/// Підпис і значок праворуч від нього.
struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.title
            configuration.icon.font(Theme.ui(style: .caption2))
        }
    }
}
