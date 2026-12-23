import SwiftUI

// Гардероб Лупо. Річ відкривається за справу в банку й далі сидить на ньому в усьому застосунку.

enum Gear: String, CaseIterable, Identifiable {
    case scarf, boater, phones, glasses, bow, medal, chef, wreath
    var id: String { rawValue }

    enum Slot { case hat, eyes, neck }
    var slot: Slot {
        switch self {
        case .scarf, .bow, .medal: .neck
        case .glasses: .eyes
        case .boater, .phones, .chef, .wreath: .hat
        }
    }

    var title: String {
        switch self {
        case .scarf: Tx("Шарф", "Scarf", "Шарф")
        case .boater: Tx("Канотьє", "Boater", "Канотье")
        case .phones: Tx("Навушники", "Headphones", "Наушники")
        case .glasses: Tx("Окуляри", "Sunglasses", "Очки")
        case .bow: Tx("Метелик", "Bow tie", "Бабочка")
        case .medal: Tx("Медаль", "Medal", "Медаль")
        case .chef: Tx("Ковпак", "Chef's hat", "Колпак")
        case .wreath: Tx("Лавр", "Laurel", "Лавр")
        }
    }

    /// За що дають.
    var deed: String {
        switch self {
        case .scarf: Tx("Перша оплата", "First payment", "Первая оплата")
        case .boater: Tx("Оплата в Римі", "A payment in Rome", "Оплата в Риме")
        case .phones: Tx("Регулярний платіж", "Recurring payment", "Регулярный платёж")
        case .glasses: Tx("5 районів Рима", "5 districts of Rome", "5 районов Рима")
        case .bow: Tx("Відкритий депозит", "An open deposit", "Открытый депозит")
        case .medal: Tx("Досягнута ціль", "A goal reached", "Достигнутая цель")
        case .chef: Tx("Свій заклад у Римі", "Your own place in Rome", "Своё заведение в Риме")
        case .wreath: Tx("12 районів Рима", "12 districts of Rome", "12 районов Рима")
        }
    }

    /// Куди йти, щоб відкрити.
    @MainActor func go(_ model: AppModel) {
        switch self {
        case .scarf: model.route = .scan
        case .boater, .glasses, .chef, .wreath: model.route = .roma
        case .phones, .bow, .medal: break
        }
    }

    // MARK: Що вдягнуто

    static let key = "lupo.wear"
    static func parse(_ s: String) -> [Gear] { s.split(separator: ",").compactMap { Gear(rawValue: String($0)) } }
    /// Одна річ на місце: новий капелюх знімає старий.
    static func toggled(_ g: Gear, in s: String) -> String {
        var on = parse(s)
        if on.contains(g) { on.removeAll { $0 == g } } else { on.removeAll { $0.slot == g.slot }; on.append(g) }
        return on.map(\.rawValue).joined(separator: ",")
    }

    // MARK: Що відкрито

    struct Mark: Equatable { var have = 0, need = 1; var done: Bool { have >= need } }

    private static func openKey(_ account: String) -> String { "lupo.open." + account }
    static func opened(_ account: String) -> Set<Gear> { Set(parse(UserDefaults.standard.string(forKey: openKey(account)) ?? "")) }
    static func keep(_ set: Set<Gear>, _ account: String) {
        UserDefaults.standard.set(set.map(\.rawValue).sorted().joined(separator: ","), forKey: openKey(account))
    }

    /// Рахує справи за даними банку. Чого сервер не віддав, лишається нулем: відкрите раніше не закривається.
    @MainActor static func marks(_ api: API) async -> [Gear: Mark] {
        async let h = api.history()
        async let r = api.recurring()
        async let d = api.deposits()
        async let g = api.goals()
        async let s = api.myShop()
        let account = await api.number()
        let history = (try? await h) ?? api.cached("transactions/history") ?? []
        let paid = Rioni.paid(await Rome.book.value.places, history, account)
        let places = await Rome.book.value.places
        let districts = Set(paid.keys.filter { places.indices.contains($0) }.map { places[$0].rione }).count
        let spent = history.contains { !$0.isIncome }
        let goals = (try? await g) ?? []
        return [
            .scarf: Mark(have: spent ? 1 : 0),
            .boater: Mark(have: paid.isEmpty ? 0 : 1),
            .phones: Mark(have: ((try? await r) ?? []).isEmpty ? 0 : 1),
            .glasses: Mark(have: min(districts, 5), need: 5),
            .bow: Mark(have: ((try? await d) ?? []).isEmpty ? 0 : 1),
            .medal: Mark(have: goals.contains { $0.progress >= 1 } ? 1 : 0),
            .chef: Mark(have: ((try? await s) ?? nil) == nil ? 0 : 1),
            .wreath: Mark(have: min(districts, 12), need: 12),
        ]
    }
}

/// Значок застосунку на початковому екрані.
struct IconPicker: View {
    static let all: [String?] = ["IconLupo", "IconGrin", "IconNight", nil, "IconLime", "IconOlive"]
    @State private var now = UIApplication.shared.alternateIconName

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Tx("Значок", "App icon", "Значок")).font(Theme.ui(19, .bold)).padding(.horizontal, Theme.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Array(Self.all.enumerated()), id: \.offset) { i, n in
                        let on = now == n
                        Button { Task { if (try? await UIApplication.shared.setAlternateIconName(n)) != nil { now = n } } } label: {
                            Image("Pick" + (n ?? "AppIcon")).resizable().frame(width: 68, height: 68)
                                .clipShape(.rect(cornerRadius: 15.5, style: .continuous))
                                .padding(5).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(on ? Theme.ink : .clear, lineWidth: 2.5))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityLabel("\(Tx("Значок", "App icon", "Значок")) \(i + 1)").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Theme.gutter - 5)
            }
        }
        .sensoryFeedback(.selection, trigger: now)
    }
}

struct WardrobeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage(Gear.key) private var wear = ""
    @State private var marks: [Gear: Gear.Mark] = [:]
    @State private var open: Set<Gear> = []
    /// Щойно відкриті: плитка спалахує лаймом.
    @State private var fresh: Set<Gear> = []
    @State private var picked: Gear?
    @State private var pet: Double?
    @State private var strokes = 0
    @State private var photo: UIImage?

    private var on: [Gear] { Gear.parse(wear) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                stage
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(Gear.allCases) { tile($0) }
                    }
                    .padding(Theme.gutter)
                    IconPicker().padding(.bottom, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .foregroundStyle(Theme.ink)
            .background(alignment: .top) { Self.ground.frame(height: 260).ignoresSafeArea() }
            .screenBackground()
            .navigationTitle("Lupo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Закрити").s) { dismiss() } }
                if let photo {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: Image(uiImage: photo), preview: SharePreview("Lupo", image: Image(uiImage: photo))) { Image(systemName: "square.and.arrow.up") }
                            .accessibilityLabel(L("Поділитися").s)
                    }
                }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: wear)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: strokes)
        .task { await load() }
        .task(id: wear) { shoot() }
    }

    static let ground = Pair.color(UIColor(red: 0.875, green: 0.902, blue: 0.706, alpha: 1), UIColor(red: 0.173, green: 0.204, blue: 0.141, alpha: 1))

    // MARK: Лупо

    private var stage: some View {
        VStack(spacing: 0) {
            LupoView(pose: .card, joy: pet != nil, lean: pet)
                .frame(maxWidth: 380)
                .padding(.horizontal, 6)
                .gesture(DragGesture(minimumDistance: 6)
                    .onChanged { v in
                        pet = max(-1, min(1, v.translation.width / 90))
                        let n = Int(hypot(v.translation.width, v.translation.height) / 26)
                        if n != strokes { strokes = n }
                    }
                    .onEnded { _ in withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { pet = nil } })
            caption
        }
        .frame(maxWidth: .infinity)
        .background(Self.ground)
        .clipShape(.rect(bottomLeadingRadius: 12, bottomTrailingRadius: 12))
    }

    /// Рядок під ним: що це за річ і за що її дають.
    private var caption: some View {
        HStack(spacing: 12) {
            if let g = picked {
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.title).font(Theme.ui(19, .bold))
                    Text(g.deed).font(Theme.ui(style: .footnote, .medium)).foregroundStyle(Theme.ink2)
                }
                Spacer(minLength: 8)
                if open.contains(g) {
                    Image(systemName: "checkmark").font(Theme.ui(17, .bold)).accessibilityLabel(Tx("Відкрито", "Unlocked", "Открыто"))
                } else if let m = marks[g], m.need > 1 {
                    Text("\(m.have)/\(m.need)").font(Theme.mono(19, .bold))
                } else {
                    Image(systemName: "lock.fill").font(Theme.ui(15, .bold)).foregroundStyle(Theme.ink2)
                }
            } else {
                Text(Tx("Гардероб", "Wardrobe", "Гардероб")).font(Theme.ui(19, .bold))
                Spacer(minLength: 8)
                Text("\(open.count)/\(Gear.allCases.count)").font(Theme.mono(19, .bold))
            }
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(Theme.surface.opacity(0.62))
        .contentTransition(.opacity)
        .animation(.easeOut(duration: 0.18), value: picked)
        .accessibilityElement(children: .combine)
    }

    // MARK: Речі

    private func tile(_ g: Gear) -> some View {
        let worn = on.contains(g), has = worn || open.contains(g), m = marks[g]
        return Button {
            picked = g
            if has { withAnimation(reduce ? nil : .spring(response: 0.36, dampingFraction: 0.62)) { wear = Gear.toggled(g, in: wear); fresh.remove(g) } }
        } label: {
            VStack(spacing: 6) {
                Image(uiImage: LupoArt.image("gear-\(g.rawValue)"))
                    .renderingMode(has ? .original : .template).resizable().scaledToFit()
                    .foregroundStyle(Theme.ink.opacity(0.16))
                    .frame(maxWidth: .infinity).frame(height: 60)
                    .scaleEffect(worn ? 1.06 : 1)
                Text(g.title).font(Theme.ui(12, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(worn ? .white : has ? Theme.ink : Theme.muted)
            }
            .padding(.horizontal, 8).padding(.top, 14).padding(.bottom, 10)
            .background(worn ? Theme.bar : has ? Theme.surface : Theme.panel2, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .bottom) {
                if !has, let m, m.need > 1, m.have > 0 {
                    GeometryReader { r in Capsule().fill(Theme.accent).frame(width: r.size.width * Double(m.have) / Double(m.need)) }
                        .frame(height: 3).background(Theme.line, in: .capsule).padding(.horizontal, 10).padding(.bottom, 4)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(fresh.contains(g) ? Theme.accent : picked == g ? Theme.ink : worn ? .clear : Theme.line, lineWidth: fresh.contains(g) ? 3 : picked == g ? 1.5 : 1)
            }
        }
        .buttonStyle(PressScale())
        .accessibilityLabel("\(g.title), \(g.deed)")
        .accessibilityAddTraits(worn ? .isSelected : [])
    }

    private func load() async {
        let account = await model.api.number()
        open = Gear.opened(account)
        marks = await Gear.marks(model.api)
        let now = open.union(marks.filter(\.value.done).keys)
        let new = now.subtracting(open)
        Gear.keep(now, account)
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if let w = env["KOPIYKA_WEAR"] { open = Set(Gear.allCases); wear = w; picked = Gear.parse(w).last; return }
        #endif
        // нові відкриваються по одній
        for g in Gear.allCases where new.contains(g) {
            withAnimation(reduce ? nil : .spring(response: 0.4, dampingFraction: 0.6)) { open.insert(g); fresh.insert(g); picked = g }
            strokes += 1
            try? await Task.sleep(for: .milliseconds(reduce ? 0 : 260))
        }
    }

    /// Портрет для «Поділитися»: на своєму тлі, з речами.
    private func shoot() {
        let r = ImageRenderer(content: LupoView(pose: .card).frame(width: 360, height: 360).padding(20).background(Self.ground))
        r.scale = 3
        photo = r.uiImage
    }
}
