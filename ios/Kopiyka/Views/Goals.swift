import SwiftUI

// Цілі накопичень. Гроші цілі - вежа з монет, Лупо тримається за її верх і росте разом із нею.

struct GoalsView: View {
    @Environment(AppModel.self) private var model
    @State private var items: [API.Goal] = []
    @State private var history: [API.Transaction] = []
    @State private var adding = false
    @State private var loaded = false
    @State private var opened: API.Goal?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if loaded && items.isEmpty {
                    BrandEmpty(title: L("Цілей ще немає").s, action: L("Поставити ціль").s) { adding = true }
                } else if !items.isEmpty {
                    let saved = items.reduce(0) { $0 + $1.currentAmount }, target = items.reduce(0) { $0 + $1.targetAmount }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Відкладено").s).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.muted)
                        HeroAmount(value: saved, size: 54)
                        Text(L("з \(Format.short(target))").s).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.muted)
                    }
                    .padding(.bottom, 4)
                    ForEach(items) { g in
                        Button { opened = g } label: { row(g) }.buttonStyle(PressScale())
                    }
                    Button(L("Нова ціль").s) { adding = true }.buttonStyle(LineButton())
                }
            }
            .padding(.horizontal, Theme.gutter).padding(.top, 6).padding(.bottom, 30)
        }
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .navigationTitle(L("Цілі").s)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { g in GoalView(goal: g, twin: items.filter { $0.title == g.title }.count > 1) { await load() } }
        .task {
            await load()
            #if DEBUG
            if let n = ProcessInfo.processInfo.environment["KOPIYKA_GOAL"].flatMap(Int.init), items.indices.contains(n) { opened = items[n] }
            if ProcessInfo.processInfo.environment["KOPIYKA_NEW"] != nil { adding = true }
            #endif
        }
        .refreshable { await load() }
        .sheet(isPresented: $adding) { NewGoalView { await load() } }
    }

    private func row(_ g: API.Goal) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(g.title).font(Theme.ui(20, .bold)).lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(Int(g.progress * 100))%").font(Theme.mono(20, .bold)).tracking(-0.8)
                }
                GeometryReader { b in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.ink.opacity(0.09))
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.accent).frame(width: g.progress > 0 ? max(10, b.size.width * g.progress) : 0)
                    }
                }
                .frame(height: 14)
                HStack {
                    Text("\(Format.amount(g.currentAmount)) / \(Format.amount(g.targetAmount))").monospacedDigit()
                    Spacer(minLength: 8)
                    if let d = g.deadline.flatMap(BankText.day) { Text(d.formatted(.dateTime.day().month(.abbreviated).year().locale(Lang.current.locale))) }
                }
                .font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Image(systemName: "chevron.right").font(Theme.ui(12, .bold)).foregroundStyle(.tertiary)
        }
        .padding(16).glass(12).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        if let g = try? await model.api.goals() { items = g }
        loaded = true
    }
}

struct GoalView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var goal: API.Goal
    /// Є ще одна ціль із такою ж назвою: внески за назвою не розділити.
    var twin = false
    var done: () async -> Void = {}

    @State private var deposits: [API.Transaction] = []
    @State private var plan = 0.0
    @State private var funding = false
    @State private var change = false
    @State private var jar: ChangeJar?
    @State private var removing = false
    @State private var joy = false
    @State private var screen = Screen()

    private var left: Double { max(goal.targetAmount - goal.currentAmount, 0) }
    private var stops: [Double] { PlanSlider.round(min(100, max(left, 1)), max(left, 100)) }
    private var due: Date? { goal.deadline.flatMap(BankText.day) }

    /// Місяців до строку: щонайменше один.
    private var term: Int? {
        due.map { max(1, Int((Calendar.current.dateComponents([.day], from: .now, to: $0).day.map(Double.init) ?? 30) / 30.4 + 0.5)) }
    }
    private var need: Double? { term.map { (left / Double($0)).rounded(.up) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                CoinTower(goal: goal, joy: joy)
                if let e = screen.error { Text(e).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.alert) }
                if left > 0 { pace }
                Button { change = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "circle.hexagongrid").font(Theme.ui(19, .semibold)).foregroundStyle(Theme.accentText).frame(width: 28)
                        Text(Tx("Решта з покупок", "Spare change from purchases", "Сдача с покупок")).font(Theme.ui(style: .body, .semibold))
                        Spacer(minLength: 8)
                        if jar?.goal == goal.id, jar?.auto == true { Text(Tx("Щодня", "Every day", "Каждый день")).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.accentText) }
                        Image(systemName: "chevron.right").font(Theme.ui(12, .bold)).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 56).glass(12).contentShape(.rect)
                }
                .buttonStyle(PressScale())
                if !deposits.isEmpty { list }
                Button(L("Видалити ціль").s) { removing = true }
                    .font(Theme.ui(style: .body, .semibold)).foregroundStyle(Theme.alert).buttonStyle(.plain)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .padding(.horizontal, Theme.gutter).padding(.top, 4).padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .safeAreaInset(edge: .bottom) {
            if left > 0 {
                Button("\(L("Відкласти").s) \(Format.short(plan))") { funding = true }.buttonStyle(InkButton())
                    .padding(.horizontal, Theme.gutter).padding(.vertical, 12).background(Theme.bg)
            }
        }
        .navigationTitle(goal.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load(); if plan == 0 { plan = start } }
        .sheet(isPresented: $change) { ChangeJarView { await reload() } }
        .sheet(isPresented: $funding) {
            AmountSheet(title: goal.title, action: L("Відкласти").s, amount: plan) { a in
                try await model.api.contribute(goal.id, a)
                let was = goal.currentAmount
                Task { await reload() }
                return Slip(title: goal.title, sub: L("Накопичення").s, symbol: "target", sign: "+", amount: a, status: L("Відкладено").s,
                            lines: [Slip.when(.now), .init(title: Tx("Накопичено", "Saved so far", "Накоплено"), value: "\(Format.amount(was + a)) / \(Format.amount(goal.targetAmount))")])
            }
        }
        .confirmationDialog(L("Видалити ціль").s + "?", isPresented: $removing, titleVisibility: .visible) {
            Button(L("Видалити ціль").s, role: .destructive) { Task { await remove() } }
        } message: { if goal.currentAmount > 0 { Text("\(L("Відкладено").s): \(Format.short(goal.currentAmount))") } }
    }

    /// Стільки ж, скільки треба до строку, а без строку - щоб зібрати за півроку.
    private var start: Double {
        let want = need ?? left / 6
        return stops.first { $0 >= want } ?? stops.last ?? 100
    }

    /// Скільки на місяць - і коли це буде.
    private var pace: some View {
        let months = plan > 0 ? Int((left / plan).rounded(.up)) : 0
        let at = Calendar.current.date(byAdding: .month, value: months, to: .now) ?? .now
        let late = due.map { months > 0 && at > (Calendar.current.date(byAdding: .day, value: 15, to: $0) ?? $0) } ?? false
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom) {
                figure(Tx("Щомісяця", "Every month", "Каждый месяц"), Digits.tight(Format.amount(plan), size: 28, tracking: -1.1), Theme.ink)
                Spacer(minLength: 12)
                figure(Tx("Збереться", "Ready by", "Соберётся"), Text(at.formatted(.dateTime.month(.wide).year().locale(Lang.current.locale)).capitalizedFirst), late ? Theme.alert : Theme.accentText, trailing: true)
            }
            PlanSlider(value: $plan, stops: stops, label: Tx("Щомісяця", "Every month", "Каждый месяц"))
            if let need, let due {
                HStack {
                    Text(L("Щоб до \(due.formatted(.dateTime.day().month(.wide).locale(Lang.current.locale)))").s).foregroundStyle(Theme.muted)
                    Spacer(minLength: 8)
                    Button { withAnimation(.snappy) { plan = start } } label: { Text(Format.amount(need)).monospacedDigit().foregroundStyle(Theme.accentText).frame(minHeight: 30).contentShape(.rect) }.buttonStyle(.plain)
                }
                .font(Theme.ui(style: .subheadline, .semibold))
            }
        }
        .padding(16).glass(12)
    }

    private func figure(_ t: String, _ v: Text, _ c: Color, trailing: Bool = false) -> some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 3) {
            Text(t).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.muted)
            v.font(trailing ? Theme.ui(20, .bold) : Theme.mono(28, .regular)).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
        }
        .frame(minHeight: 52, alignment: .bottom)
    }
    private func figure(_ t: String, _ v: AttributedString, _ c: Color) -> some View { figure(t, Text(v), c) }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Array(deposits.prefix(12).enumerated()), id: \.element.id) { i, t in
                if i > 0 { Rule() }
                HStack {
                    Text(BankText.dayTitle(t.date)).font(Theme.ui(style: .body, .medium))
                    Spacer()
                    Text((t.isIncome ? "−" : "+") + Format.amount(t.amount)).font(Theme.ui(18, .semibold)).monospacedDigit().foregroundStyle(t.isIncome ? Theme.ink : Theme.income)
                }
                .padding(.horizontal, 16).padding(.vertical, 13)
            }
        }
        .glass(12)
    }

    private func load() async {
        jar = ChangeJar.load((try? await model.api.account().accountNumber) ?? "")
        guard !twin else { return }
        let h = (try? await model.api.history()) ?? []
        deposits = h.filter { $0.txType == "savings" && ($0.description?.hasSuffix(": " + goal.title) ?? false) }
    }

    private func reload() async {
        await done()
        if let g = try? await model.api.goals().first(where: { $0.id == goal.id }) {
            let up = g.currentAmount > goal.currentAmount
            // чек закривається, і тоді видно, як вежа росте
            withAnimation(.spring(response: 0.8, dampingFraction: 0.72)) { goal = g; joy = up }
            if !stops.contains(plan) { plan = start }
        }
        await load()
        try? await Task.sleep(for: .seconds(2.4))
        joy = false
    }

    private func remove() async {
        if await screen.run({ try await model.api.deleteGoal(goal.id) }) { await done(); model.syncTick += 1; dismiss() }
    }
}

/// Вежа: шістнадцять монет - це вся ціль. Лупо визирає з-за верхньої.
struct CoinTower: View {
    let goal: API.Goal
    var joy = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var up = false

    private let all = 16, step: CGFloat = 12, wide: CGFloat = 148
    private var filled: Int { goal.progress <= 0 ? 0 : max(1, Int((goal.progress * Double(all)).rounded(.down))) }

    var body: some View {
        let n = up || reduce ? filled : 0, h = CGFloat(n) * step
        ZStack(alignment: .bottomTrailing) {
            Theme.bar
            VStack(alignment: .leading, spacing: 0) {
                Text("\(Int(goal.progress * 100))%\u{2009}").font(Theme.mono(64)).tracking(-2).foregroundStyle(.white).contentTransition(.numericText(value: goal.progress))
                Text(Format.amount(goal.currentAmount)).font(Theme.mono(22, .bold)).tracking(-0.8).foregroundStyle(Theme.accent).padding(.top, 8)
                Text(L("з \(Format.short(goal.targetAmount))").s).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(.white.opacity(0.72)).padding(.top, 2)
                Spacer(minLength: 0)
                if goal.progress >= 1 {
                    Text(Tx("Зібрано", "Done", "Собрано")).font(Theme.ui(19, .bold)).foregroundStyle(Theme.accent)
                }
            }
            .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            ZStack(alignment: .bottom) {
                // місце, куди вежа ще виросте
                ForEach(0..<all, id: \.self) { i in
                    if i >= n { Ellipse().stroke(.white.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [3, 4])).frame(width: wide, height: 26).offset(y: -CGFloat(i) * step - 6) }
                }
                LupoView(pose: .bust, joy: joy || goal.progress >= 1, dusk: true, look: joy ? nil : .init(x: -1, y: 0))
                    .frame(width: 208, height: 208).offset(x: -8).frame(height: 172, alignment: .top).clipped()
                    .offset(y: -h - 12)
                if n == 0 { Capsule().fill(.white.opacity(0.3)).frame(width: wide, height: 2).offset(y: -11) }
                ForEach(0..<n, id: \.self) { i in
                    Coin(top: i == n - 1).frame(width: wide, height: 26 + step).offset(y: -CGFloat(i) * step)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(width: 208, alignment: .bottom)
            .padding(.trailing, 4).padding(.bottom, 14)
        }
        .frame(height: 380)
        .clipShape(.rect(cornerRadius: 12, style: .continuous))
        .animation(reduce ? nil : .spring(response: 0.9, dampingFraction: 0.74), value: n)
        .onAppear { up = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(goal.title)
        .accessibilityValue("\(Int(goal.progress * 100))%, \(Format.short(goal.currentAmount))")
    }

    /// Монета збоку: ребро й верх.
    private struct Coin: View {
        let top: Bool
        var body: some View {
            GeometryReader { g in
                let e: CGFloat = 26, w = g.size.width, t = g.size.height - e
                ZStack(alignment: .top) {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: e / 2))
                        p.addLine(to: CGPoint(x: 0, y: e / 2 + t))
                        p.addCurve(to: CGPoint(x: w, y: e / 2 + t), control1: CGPoint(x: 0, y: e / 2 + t + e * 0.66), control2: CGPoint(x: w, y: e / 2 + t + e * 0.66))
                        p.addLine(to: CGPoint(x: w, y: e / 2))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(stops: [.init(color: Theme.edgeDark, location: 0), .init(color: Theme.gold, location: 0.35), .init(color: Theme.accent, location: 0.62), .init(color: Theme.edgeDark, location: 1)], startPoint: .leading, endPoint: .trailing))
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: e / 2 + t))
                        p.addCurve(to: CGPoint(x: w, y: e / 2 + t), control1: CGPoint(x: 0, y: e / 2 + t + e * 0.66), control2: CGPoint(x: w, y: e / 2 + t + e * 0.66))
                    }
                    .stroke(Theme.onAccent.opacity(0.42), lineWidth: 1.2)
                    Ellipse().fill(Theme.accent).overlay(Ellipse().strokeBorder(Theme.onAccent.opacity(0.35), lineWidth: 1)).frame(height: e)
                    if top { Ellipse().strokeBorder(Theme.onAccent.opacity(0.22), lineWidth: 1.5).frame(width: w * 0.82, height: e * 0.76).offset(y: e * 0.12) }
                }
            }
        }
    }
}

struct NewGoalView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: () async -> Void
    @State private var title = ""
    @State private var target: Double? = 12_000
    @State private var months = 6
    @State private var screen = Screen()

    private static var ideas: [(String, String)] { [
        ("Vespa", "scooter"), (Tx("Море", "The sea", "Море"), "beach.umbrella.fill"), (Tx("Ноутбук", "Laptop", "Ноутбук"), "laptopcomputer"),
        (Tx("Подарунок", "A gift", "Подарок"), "gift.fill"), (Tx("Ремонт", "Renovation", "Ремонт"), "paintbrush.fill"), (Tx("Чорний день", "Rainy day", "Чёрный день"), "umbrella.fill"),
    ] }

    private var due: Date { Calendar.current.date(byAdding: .month, value: months, to: .now) ?? .now }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("", text: $title, prompt: Text(L("Назва").s)).font(Theme.ui(24, .bold)).padding(.horizontal, 16).frame(height: 60).glass(12)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Self.ideas, id: \.0) { name, symbol in
                                    let on = title == name
                                    Button { title = name } label: {
                                        Label(name, systemImage: symbol).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(on ? Theme.onInk : Theme.ink)
                                            .padding(.horizontal, 14).frame(height: 44).background(on ? Theme.ink : Theme.frost, in: .rect(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(PressScale()).accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                            .padding(.horizontal, Theme.gutter)
                        }
                        .padding(.horizontal, -Theme.gutter)
                    }
                    PlanAmount(amount: $target, stops: PlanSlider.round(500, 500_000), label: L("Скільки потрібно, TAX").s)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(due.formatted(.dateTime.month(.wide).year().locale(Lang.current.locale)).capitalizedFirst).font(Theme.ui(20, .bold)).contentTransition(.numericText())
                            Spacer()
                            Text(L("\(months) міс.").s).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.muted).monospacedDigit()
                        }
                        PlanSlider(value: Binding(get: { Double(months) }, set: { months = Int($0) }), stops: (1...36).map(Double.init), label: L("Строк").s)
                    }
                    if let t = target, t > 0 {
                        HStack {
                            Text(Tx("Щомісяця", "Every month", "Каждый месяц")).font(Theme.ui(style: .body, .semibold)).foregroundStyle(.white.opacity(0.8))
                            Spacer()
                            Text(Digits.tight(Format.amount((t / Double(months)).rounded(.up)), size: 28, tracking: -1.1)).font(Theme.mono(28)).foregroundStyle(Theme.accent)
                        }
                        .padding(.horizontal, 18).frame(height: 68).background(Theme.bar, in: .rect(cornerRadius: 12, style: .continuous))
                    }
                    if let e = screen.error { Text(e).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.alert) }
                }
                .padding(Theme.gutter)
            }
            .scrollDismissesKeyboard(.immediately)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .keyboardDone()
            .safeAreaInset(edge: .bottom) {
                Button(L("Створити ціль").s) {
                    Task {
                        if await screen.run({ try await model.api.addGoal(title: title.trimmingCharacters(in: .whitespaces), target: target ?? 0, deadline: BankText.isoDay(due)) }) {
                            await done()
                            dismiss()
                        }
                    }
                }
                .buttonStyle(InkButton()).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || (target ?? 0) <= 0 || screen.busy)
                .padding(.horizontal, Theme.gutter).padding(.vertical, 12).background(Theme.bg)
            }
            .navigationTitle(L("Нова ціль").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
        }
    }
}
