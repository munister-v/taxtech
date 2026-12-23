import SwiftUI

// «Решта»: кожна покупка округлюється вгору, різниця складається в банку й одним рухом іде на ціль.
// Рахує телефон з історії; гроші рухає звичайний внесок на ціль.

struct ChangeJar: Codable, Equatable {
    var goal: Int?
    var step = 50.0
    var since = Date.now
    /// Відкладати самій раз на день, без торкання.
    var auto = false

    struct Drop: Identifiable { let id: Int; let name: String; let date: Date; let amount: Double }

    private static func key(_ account: String) -> String { "changeJar." + account }

    static func load(_ account: String) -> ChangeJar? {
        UserDefaults.standard.data(forKey: key(account)).flatMap { try? JSONDecoder().decode(ChangeJar.self, from: $0) }
    }

    func save(_ account: String) { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key(account)) }

    /// Решта з кожної покупки після останнього внеску.
    @MainActor func drops(_ all: [API.Transaction]) -> [Drop] {
        all.filter { !$0.isIncome && $0.txType == "payment" && $0.date > since }.compactMap { t in
            let up = (t.amount / step).rounded(.up) * step - t.amount
            guard up >= 0.01 else { return nil }
            return Drop(id: t.id, name: TransactionRow(tx: t).title, date: t.date, amount: (up * 100).rounded() / 100)
        }
        .sorted { $0.date > $1.date }
    }

    @MainActor private static var working = false

    /// Самостійний внесок: раз на день, коли назбиралося хоча б пів кроку. Повертає суму.
    @MainActor static func sweep(_ api: API, account: String, history: [API.Transaction]) async -> Double? {
        guard !working, var jar = load(account), jar.auto, let goal = jar.goal,
              !Calendar.current.isDateInToday(UserDefaults.standard.object(forKey: key(account) + ".swept") as? Date ?? .distantPast) else { return nil }
        let drops = jar.drops(history), sum = drops.reduce(0) { $0 + $1.amount }
        guard sum >= jar.step / 2, let newest = drops.first?.date else { return nil }
        working = true
        defer { working = false }
        guard (try? await api.contribute(goal, sum)) != nil else { return nil }
        jar.since = newest
        jar.save(account)
        UserDefaults.standard.set(Date.now, forKey: key(account) + ".swept")
        return sum
    }
}

struct ChangeJarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var done: () async -> Void = {}

    @State private var account = ""
    @State private var jar = ChangeJar()
    @State private var history: [API.Transaction] = []
    @State private var goals: [API.Goal] = []
    @State private var loaded = false
    @State private var adding = false
    @State private var screen = Screen()
    @State private var slip: Slip?

    private var drops: [ChangeJar.Drop] { jar.drops(history) }
    private var sum: Double { drops.reduce(0) { $0 + $1.amount } }
    private var goal: API.Goal? { goals.first { $0.id == jar.goal } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    scene
                    if loaded {
                        if goals.isEmpty {
                            Button(L("Поставити ціль").s) { adding = true }.buttonStyle(LineButton())
                        } else { settings }
                        if !drops.isEmpty { list }
                    }
                }
                .padding(.horizontal, Theme.gutter).padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if let e = screen.error { Text(e).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.alert) }
                    Button(sum > 0 ? "\(L("Відкласти").s) \(Format.short(sum))" : L("Відкласти").s) { Task { await put() } }
                        .buttonStyle(InkButton()).disabled(sum <= 0 || goal == nil || screen.busy)
                }
                .padding(.horizontal, Theme.gutter).padding(.vertical, 12).background(Theme.bg)
            }
            .navigationTitle(Tx("Решта", "Spare change", "Сдача"))
            .navigationBarTitleDisplayMode(.inline)
            .closable()
        }
        .lupoReceipt(slip) { dismiss() }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sheet(isPresented: $adding) { NewGoalView { await load() } }
        .task { await load() }
        .onChange(of: jar) { _, j in if loaded { j.save(account) } }
        .sensoryFeedback(.selection, trigger: jar.step)
    }

    /// Банка з монетами й Лупо поруч.
    private var scene: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bar)
                // Лупо лежить під банкою і ширини панелі не додає: на вузькому телефоні вона його трохи прикриває
                .overlay(alignment: .bottomLeading) {
                    LupoView(pose: .bust, joy: slip != nil, dusk: true, look: .init(x: 2, y: 0)).frame(width: 190, height: 190).offset(x: 2, y: 52)
                }
            HStack(alignment: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Digits.tight(Format.amount(sum), size: 54, tracking: -2)).font(Theme.mono(54)).lineLimit(1).minimumScaleFactor(0.5)
                        .contentTransition(.numericText(value: sum)).animation(.smooth, value: sum)
                    Text("TAX").font(Theme.ui(17, .bold)).tracking(1.5).foregroundStyle(Theme.accent)
                    Spacer(minLength: 0)
                }
                .padding(.top, 20).padding(.leading, 20)
                Spacer(minLength: 0)
                Jar(coins: min(drops.count, 21)).frame(width: 150, height: 214).padding(.trailing, 22).padding(.bottom, 22)
            }
        }
        .foregroundStyle(.white)
        .frame(height: 280)
        .clipShape(.rect(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Format.short(sum))
    }

    private var settings: some View {
        VStack(spacing: 0) {
            Menu {
                ForEach(goals) { g in Button(g.title) { jar.goal = g.id } }
                Divider()
                Button(L("Нова ціль").s, systemImage: "plus") { adding = true }
            } label: {
                HStack(spacing: 10) {
                    Text(L("Ціль").s).foregroundStyle(Theme.ink)
                    Spacer(minLength: 8)
                    Text(goal?.title ?? "").foregroundStyle(Theme.accentText).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(Theme.ui(12, .bold)).foregroundStyle(Theme.muted)
                }
                .font(Theme.ui(style: .body, .semibold)).padding(.horizontal, 16).frame(minHeight: 54).contentShape(.rect)
            }
            if let goal {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.ink.opacity(0.08))
                        Capsule().fill(Theme.accent.opacity(0.5)).frame(width: g.size.width * min(1, (goal.currentAmount + sum) / max(goal.targetAmount, 1)))
                        Capsule().fill(Theme.accent).frame(width: g.size.width * goal.progress)
                    }
                }
                .frame(height: 8).padding(.horizontal, 16).padding(.bottom, 16)
            }
            Rule()
            HStack(spacing: 10) {
                Text(Tx("Округлювати до", "Round up to", "Округлять до")).font(Theme.ui(style: .body, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                HStack(spacing: 0) {
                    ForEach([10.0, 50, 100, 500], id: \.self) { v in
                        let on = jar.step == v
                        Button { withAnimation(.snappy) { jar.step = v } } label: {
                            Text(Format.amount(v)).font(Theme.mono(15, on ? .bold : .regular)).foregroundStyle(on ? Theme.onInk : Theme.ink)
                                .frame(minWidth: 44, minHeight: 40).background(on ? AnyShapeStyle(Theme.ink) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8, style: .continuous))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .background(Theme.frost, in: .rect(cornerRadius: 10, style: .continuous))
            }
            .padding(.leading, 16).padding(.trailing, 8).frame(minHeight: 58)
            Rule()
            Toggle(Tx("Відкладати щодня", "Put aside every day", "Откладывать каждый день"), isOn: $jar.auto)
                .font(Theme.ui(style: .body, .semibold)).tint(Theme.accentText).padding(.horizontal, 16).frame(minHeight: 58)
        }
        .glass(12)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Array(drops.prefix(12).enumerated()), id: \.element.id) { i, d in
                if i > 0 { Rule() }
                HStack(spacing: 12) {
                    SlipBadge(initials: Slip.initials(d.name), symbol: "bag.fill", size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(d.name).font(Theme.ui(style: .body, .semibold)).lineLimit(1)
                        Text(BankText.dayTitle(d.date)).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 8)
                    Text("+" + Format.amount(d.amount)).font(Theme.mono(17)).foregroundStyle(Theme.income)
                }
                .padding(.horizontal, 16).padding(.vertical, 11)
            }
        }
        .glass(12)
    }

    private func load() async {
        account = (try? await model.api.account().accountNumber) ?? account
        async let h = model.api.history()
        async let g = model.api.goals()
        history = (try? await h) ?? history
        goals = ((try? await g) ?? goals).filter { $0.status == "active" }
        if var saved = ChangeJar.load(account) {
            if !goals.contains(where: { $0.id == saved.goal }) { saved.goal = goals.first?.id }
            jar = saved
        } else {
            // перше відкриття: банка не порожня, у ній решта за тиждень
            jar = ChangeJar(goal: goals.first?.id, since: Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now)
        }
        loaded = true
        jar.save(account)
    }

    private func put() async {
        guard let goal, let newest = drops.first?.date else { return }
        let a = (sum * 100).rounded() / 100, n = drops.count
        guard await screen.run({ try await model.api.contribute(goal.id, a) }) else { return }
        withAnimation(.smooth(duration: 0.3)) {
            slip = Slip(title: goal.title, sub: Tx("Решта", "Spare change", "Сдача"), symbol: "target", sign: "+", amount: a, status: L("Відкладено").s,
                        lines: [Slip.when(.now), .init(title: Tx("Покупок", "Purchases", "Покупок"), value: "\(n)"),
                                .init(title: Tx("Накопичено", "Saved so far", "Накоплено"), value: "\(Format.amount(goal.currentAmount + a)) / \(Format.amount(goal.targetAmount))")])
        }
        jar.since = newest
        jar.save(account)
        await done()
    }
}

/// Скляна банка: монети падають одна за одною й лягають рядами.
private struct Jar: View {
    let coins: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var fallen = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, d = w * 0.27
            ZStack(alignment: .topLeading) {
                // шийка й тіло
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.white.opacity(0.22)).frame(width: w * 0.66, height: 14).offset(x: w * 0.17)
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.white.opacity(0.07)).frame(width: w, height: h - 18).offset(y: 18)
                ForEach(0..<coins, id: \.self) { i in
                    let row = i / 3, col = i % 3
                    let odd = row % 2 == 1
                    let x = w * 0.06 + CGFloat(col) * (w * 0.88 - d) / 2 * (odd ? 0.86 : 1) + (odd ? w * 0.045 : 0)
                    let y = h - 10 - d - CGFloat(row) * d * 0.70
                    coin(d, turn: Double((i * 47) % 50) - 25)
                        .offset(x: x, y: fallen || reduce ? y : -d * 2.4)
                        .opacity(fallen || reduce ? 1 : 0)
                        .animation(reduce ? nil : .spring(response: 0.46, dampingFraction: 0.62).delay(0.15 + Double(i) * 0.06), value: fallen)
                }
                RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.34), lineWidth: 1.5).frame(width: w, height: h - 18).offset(y: 18)
                Capsule().fill(.white.opacity(0.22)).frame(width: 5, height: h * 0.42).offset(x: w * 0.09, y: h * 0.2)
            }
        }
        .onAppear { fallen = true }
        .accessibilityHidden(true)
    }

    private func coin(_ d: CGFloat, turn: Double) -> some View {
        Circle().fill(Theme.accent)
            .overlay(Circle().strokeBorder(Theme.onAccent.opacity(0.28), lineWidth: 1.5).padding(d * 0.10))
            .overlay(MarkView(height: d * 0.42, color: Theme.onAccent.opacity(0.75)))
            .overlay(Circle().strokeBorder(Theme.onAccent.opacity(0.35), lineWidth: 0.8))
            .frame(width: d, height: d).rotationEffect(.degrees(turn))
    }
}
