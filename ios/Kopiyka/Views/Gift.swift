import SwiftUI

// Подарунок: звичайний переказ, загорнутий у папір. Папір - це перший знак призначення (🎁 🎄 🎂 ❤️),
// тож сервер лишається тим самим, а на сайті видно той самий знак і слова.

enum GiftPaper: String, CaseIterable, Identifiable {
    case lime = "🎁", pine = "🎄", cake = "🎂", heart = "❤️"
    var id: String { rawValue }

    var base: Color {
        switch self {
        case .lime: Theme.accent
        case .pine: Color(red: 0.227, green: 0.278, blue: 0.176)
        case .cake: Color(red: 1, green: 0.996, blue: 0.976)
        case .heart: Color(red: 1, green: 0.996, blue: 0.976)
        }
    }

    var ribbon: Color {
        switch self {
        case .lime, .heart: Theme.bar
        case .pine, .cake: Theme.accent
        }
    }

    /// Тло, на якому видно і папір, і бант.
    var ground: Color {
        switch self {
        case .lime, .heart: Color(red: 0.875, green: 0.902, blue: 0.706)
        case .pine: Theme.accent
        case .cake: Theme.bar
        }
    }
    /// Розгортають над нічним Римом; темні банти там губляться.
    var night: Bool { self == .cake }

    var title: String {
        switch self {
        case .lime: Tx("Подарунок", "Gift", "Подарок")
        case .pine: Tx("Свято", "Holidays", "Праздник")
        case .cake: Tx("День народження", "Birthday", "День рождения")
        case .heart: Tx("З любов'ю", "With love", "С любовью")
        }
    }

    /// Готові слова: можна лишити, можна стерти.
    var words: String {
        switch self {
        case .lime: Tx("Дякую!", "Thank you!", "Спасибо!")
        case .pine: Tx("Зі святами!", "Happy holidays!", "С праздниками!")
        case .cake: Tx("З днем народження!", "Happy birthday!", "С днём рождения!")
        case .heart: Tx("З любов'ю", "With love", "С любовью")
        }
    }
}

extension API.Transaction {
    /// Слова відправника. Одержувачеві сервер дописує перед ними «Надходження: » мовою запиту.
    var said: String {
        let d = (description ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard isIncome, txType == "transfer", let p = ["Надходження: ", "Received: ", "Поступление: ", "Eingang: ", "Accredito: "].first(where: d.hasPrefix) else { return d }
        return String(d.dropFirst(p.count)).trimmingCharacters(in: .whitespaces)
    }
}

struct Gift {
    let paper: GiftPaper
    let words: String

    init?(_ tx: API.Transaction) {
        let d = tx.said
        guard tx.txType == "transfer", let c = d.first,
              let p = GiftPaper.allCases.first(where: { $0.rawValue.unicodeScalars.first == c.unicodeScalars.first }) else { return nil }
        paper = p
        words = d.dropFirst().trimmingCharacters(in: .whitespaces)
    }

    private static let key = "gift.opened"
    @MainActor static var opened: Set<Int> {
        get { Set(UserDefaults.standard.array(forKey: key) as? [Int] ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: key) }
    }

    /// Нерозгорнутий подарунок: прийшов, а коробка ще закрита.
    @MainActor static func waits(_ tx: API.Transaction) -> Bool { tx.isIncome && Gift(tx) != nil && !opened.contains(tx.id) }
}

// MARK: Коробка

/// Коробка з бантом. Відкрита: кришка відлітає, з неї визирає Лупо.
struct GiftBox: View {
    let paper: GiftPaper
    var open = false
    /// Час від часу здригається: усередині хтось є.
    var alive = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var tilt = 0.0

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            ZStack(alignment: .topLeading) {
                Ellipse().fill(.black.opacity(0.16)).frame(width: s * 0.86, height: s * 0.07).offset(x: s * 0.07, y: s * 0.925)
                if open {
                    // задня стінка: темне нутро коробки
                    UnevenRoundedRectangle(topLeadingRadius: s * 0.02, topTrailingRadius: s * 0.02).fill(Theme.night)
                        .frame(width: s * 0.68, height: s * 0.10).offset(x: s * 0.16, y: s * 0.475)
                }
                LupoView(pose: .bust, grin: open).frame(width: s * 0.78, height: s * 0.78)
                    .offset(x: s * 0.11, y: open ? -s * 0.115 : s * 0.40).opacity(open ? 1 : 0)
                    .animation(reduce ? nil : .spring(response: 0.55, dampingFraction: 0.58).delay(0.12), value: open)
                front(s).offset(x: s * 0.14, y: s * 0.52)
                lid(s)
                    .rotationEffect(.degrees(open ? 64 : 0))
                    .offset(x: open ? s * 0.52 : 0, y: open ? -s * 0.62 : 0)
                    .opacity(open ? 0 : 1)
                    .animation(reduce ? nil : .easeOut(duration: 0.6), value: open)
            }
            .frame(width: s, height: s, alignment: .topLeading)
            .rotationEffect(.degrees(tilt), anchor: .bottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
        .task(id: alive && !open) {
            guard alive, !open, !reduce else { return }
            while !Task.isCancelled {
                guard (try? await Task.sleep(for: .seconds(1.6))) != nil else { return }
                for t in [-3.4, 3, -2.2, 1.4, 0] {
                    withAnimation(.easeInOut(duration: 0.09)) { tilt = t }
                    guard (try? await Task.sleep(for: .seconds(0.09))) != nil else { return }
                }
            }
        }
    }

    private func front(_ s: CGFloat) -> some View {
        ZStack {
            GiftWrap(paper: paper)
            band(s * 0.11)
            LinearGradient(colors: [.white.opacity(0.10), .clear, .black.opacity(0.13)], startPoint: .leading, endPoint: .trailing)
            // тінь від кришки
            VStack { Rectangle().fill(.black.opacity(0.16)).frame(height: open ? 0 : s * 0.022); Spacer(minLength: 0) }
        }
        .frame(width: s * 0.72, height: s * 0.44)
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: s * 0.03, bottomTrailingRadius: s * 0.03))
    }

    private func lid(_ s: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ZStack {
                GiftWrap(paper: paper)
                band(s * 0.115)
                LinearGradient(colors: [.white.opacity(0.18), .clear, .black.opacity(0.10)], startPoint: .leading, endPoint: .trailing)
            }
            .frame(width: s * 0.80, height: s * 0.135)
            .clipShape(.rect(cornerRadius: s * 0.022))
            .offset(x: s * 0.10, y: s * 0.40)
            bow(s).offset(x: s * 0.24, y: s * 0.215)
        }
        .frame(width: s, height: s, alignment: .topLeading)
    }

    private func band(_ w: CGFloat) -> some View {
        Rectangle().fill(paper.ribbon).frame(width: w)
            .overlay { HStack { Rectangle().fill(.white.opacity(0.16)).frame(width: w * 0.07); Spacer(); Rectangle().fill(.black.opacity(0.14)).frame(width: w * 0.07) }.padding(.horizontal, w * 0.12) }
    }

    private func bow(_ s: CGFloat) -> some View {
        ZStack {
            ForEach([-1.0, 1], id: \.self) { side in
                BowTail().fill(paper.ribbon).brightness(-0.04).frame(width: s * 0.16, height: s * 0.13).scaleEffect(x: side).offset(x: side * s * 0.075, y: s * 0.075)
                BowLoop().fill(paper.ribbon).overlay { BowLoop().fill(.black.opacity(0.22)).scaleEffect(0.56, anchor: .init(x: 0.42, y: 0.52)) }
                    .frame(width: s * 0.235, height: s * 0.19).scaleEffect(x: side).offset(x: side * s * 0.13, y: -s * 0.005)
            }
            RoundedRectangle(cornerRadius: s * 0.022).fill(paper.ribbon).brightness(0.05).frame(width: s * 0.088, height: s * 0.092)
                .overlay(RoundedRectangle(cornerRadius: s * 0.022).strokeBorder(.black.opacity(0.14), lineWidth: max(0.6, s * 0.004)))
        }
        .frame(width: s * 0.52, height: s * 0.20)
    }
}

/// Петля банта: від вузла вгору й назовні.
private struct BowLoop: Shape {
    nonisolated func path(in r: CGRect) -> Path {
        Path { p in
            let at = { (x: Double, y: Double) in CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
            p.move(to: at(0, 0.58))
            p.addCurve(to: at(0.98, 0.30), control1: at(0.22, 0.10), control2: at(0.80, -0.22))
            p.addCurve(to: at(0, 0.70), control1: at(1.10, 0.86), control2: at(0.42, 1.06))
            p.closeSubpath()
        }
    }
}

private struct BowTail: Shape {
    nonisolated func path(in r: CGRect) -> Path {
        Path { p in
            let at = { (x: Double, y: Double) in CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
            p.move(to: at(0, 0)); p.addLine(to: at(0.30, 0)); p.addLine(to: at(1, 0.80)); p.addLine(to: at(0.72, 0.78)); p.addLine(to: at(0.62, 1)); p.closeSubpath()
        }
    }
}

/// Малюнок паперу. Місця знаків сталі: коробка й кришка з одного рулону.
struct GiftWrap: View {
    let paper: GiftPaper

    var body: some View {
        Canvas { c, size in
            c.fill(Path(CGRect(origin: .zero, size: size)), with: .color(paper.base))
            let step = max(size.width / 7, 7)
            switch paper {
            case .lime:
                break
            case .pine:
                // сніг
                for (i, p) in spots(size, step) { let d = step * (i % 3 == 0 ? 0.26 : 0.16); c.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(.white.opacity(i % 3 == 0 ? 0.9 : 0.55))) }
            case .cake:
                // конфеті
                for (i, p) in spots(size, step) {
                    var k = c; k.translateBy(x: p.x, y: p.y); k.rotate(by: .degrees(Double(i * 53 % 180)))
                    k.fill(Path(roundedRect: CGRect(x: -step * 0.17, y: -step * 0.065, width: step * 0.34, height: step * 0.13), cornerRadius: step * 0.06), with: .color([Theme.accent, Theme.moss, Theme.gold][i % 3]))
                }
            case .heart:
                var x = -size.height
                while x < size.width {
                    c.fill(Path { p in p.move(to: .init(x: x, y: size.height)); p.addLine(to: .init(x: x + size.height, y: 0)); p.addLine(to: .init(x: x + size.height + step * 0.36, y: 0)); p.addLine(to: .init(x: x + step * 0.36, y: size.height)); p.closeSubpath() }, with: .color(Theme.accent))
                    x += step
                }
            }
        }
    }

    private func spots(_ size: CGSize, _ step: CGFloat) -> [(Int, CGPoint)] {
        var out: [(Int, CGPoint)] = [], i = 0, y = step * 0.45, odd = false
        while y < size.height + step {
            var x = odd ? step * 0.95 : step * 0.4
            while x < size.width { out.append((i, .init(x: x, y: y + (i % 2 == 0 ? step * 0.12 : 0)))); i += 1; x += step * 1.1 }
            y += step * 0.72; odd.toggle()
        }
        return out
    }
}

// MARK: Подарувати

struct GiftView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let balance: Double
    var to = ""
    let done: () async -> Void

    @State private var paper = Calendar.current.component(.month, from: .now) == 12 ? GiftPaper.pine : .lime
    @State private var people: [Person] = []
    @State private var account = ""
    @State private var amount: Double? = 250
    @State private var words = ""
    /// Слова ще не чіпали: вони йдуть за папером.
    @State private var own = false
    @State private var asking = false
    @State private var busy = false
    @State private var error: String?
    @State private var slip: Slip?

    private var who: Person? { people.first { $0.account == account } }
    private var name: String { who.flatMap { $0.known ? $0.name : nil } ?? account }
    private var short: Bool { (amount ?? 0) > balance + 0.004 }
    private var valid: Bool { (amount ?? 0) > 0 && !short && (amount ?? 0) <= KYCLimits.transfer && RecipientCheck.check(account, byCard: false) == .ok }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    stage
                    Group {
                        if !people.isEmpty { PeopleStrip(people: people, account: $account) }
                        if who == nil { AuthField(title: L("Рахунок").s, placeholder: "KP-100003", text: $account, keyboard: .asciiCapable, plain: true) }
                        sum
                        AuthField(title: Tx("Слова", "Words", "Слова"), placeholder: "", text: Binding(get: { words }, set: { if $0 != words { words = $0; own = true } }), submit: .done)
                    }
                    .padding(.horizontal, Theme.gutter)
                }
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .safeAreaInset(edge: .bottom) { action }
            .navigationTitle(Tx("Подарунок", "Gift", "Подарок"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
            .alert(L("Подарувати \(Format.money(amount ?? 0))?").s, isPresented: $asking) {
                Button(Tx("Подарувати", "Give", "Подарить")) { Task { await send() } }
                Button(Tx("Скасувати", "Cancel", "Отмена"), role: .cancel) {}
            } message: { Text(name) }
            .task {
                words = paper.words
                account = to
                let p = await Person.load(model.api)
                withAnimation(.smooth(duration: 0.25)) { people = p; if account.isEmpty, let f = p.first(where: \.known) { account = f.account } }
            }
        }
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: paper)
        .sensoryFeedback(.success, trigger: slip != nil)
        .sensoryFeedback(.error, trigger: error) { _, new in new != nil }
        .lupoReceipt(slip) { dismiss() }
    }

    /// Лупо за коробкою; під нею чотири папери.
    private var stage: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottom) {
                LupoView(pose: .bust, look: .init(x: 0, y: 1)).frame(width: 172, height: 172).offset(y: -74)
                GiftBox(paper: paper).frame(width: 182, height: 182)
                    .id(paper).transition(.asymmetric(insertion: .scale(scale: 0.86, anchor: .bottom).combined(with: .opacity), removal: .opacity))
            }
            .frame(height: 250, alignment: .bottom)
            HStack(spacing: 12) {
                ForEach(GiftPaper.allCases) { p in
                    let on = p == paper
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { paper = p }
                        if !own { words = p.words }
                    } label: {
                        ZStack { GiftWrap(paper: p); Rectangle().fill(p.ribbon).frame(width: 7); Rectangle().fill(p.ribbon).frame(height: 7) }
                            .frame(width: 50, height: 50).clipShape(.rect(cornerRadius: 9, style: .continuous))
                            .padding(4).overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(on ? Theme.ink : .clear, lineWidth: 2.5))
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(p.title).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .background(WardrobeView.ground)
        .daylight()
    }

    private var sum: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("0", value: $amount, format: .number).keyboardType(.decimalPad).font(Theme.balance(52)).monospacedDigit()
                    .foregroundStyle(short ? Theme.alert : Theme.ink).fixedSize().accessibilityLabel(L("Сума, TAX").s)
                Text("TAX").font(Theme.ui(17, .bold)).tracking(1.5).foregroundStyle(Theme.accentText)
            }
            if short { Text(Tx("Недостатньо коштів", "Not enough funds", "Недостаточно средств")).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.alert) }
            HStack(spacing: 8) {
                ForEach([100.0, 250, 500, 1000], id: \.self) { v in
                    let on = amount == v
                    Button { amount = v } label: {
                        Text(Format.amount(v)).font(Theme.mono(16, on ? .bold : .regular)).foregroundStyle(on ? Theme.onInk : Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 44).background(on ? Theme.ink : Theme.frost, in: .rect(cornerRadius: 10, style: .continuous)).contentShape(.rect)
                    }
                    .buttonStyle(PressScale()).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: amount)
        }
    }

    private var action: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let error {
                Label(error, systemImage: "exclamationmark.circle").font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.alert).fixedSize(horizontal: false, vertical: true)
            }
            Button(L("Подарувати \(Format.money(amount ?? 0))").s) {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                asking = true
            }
            .buttonStyle(InkButton()).disabled(!valid || busy)
        }
        .padding(.horizontal, Theme.gutter).padding(.vertical, 12).background(Theme.bg)
    }

    /// Ті самі перевірки, що й у переказу: спершу оцінка ризику, потім гроші.
    private func send() async {
        guard !busy, let sum = amount else { return }
        busy = true; error = nil
        defer { busy = false }
        let text = (paper.rawValue + " " + words.trimmingCharacters(in: .whitespacesAndNewlines)).trimmingCharacters(in: .whitespaces)
        do {
            let risk = try await model.run(FraudTask.profile, input: FraudTask.Input(amount: sum, balance: balance, description: text, recipient: account), executors: FraudTask.executors(api: model.api))
            guard risk.output.level != "critical" else { error = L("Переказ із критичним ризиком не надсилається.").s; return }
            _ = try await model.api.transfer(sum, to: account, description: text)
            var lines = [Slip.when(.now), Slip.Line(title: L("Одержувач").s, value: account, personal: true)]
            if !words.isEmpty { lines.append(.init(title: Tx("Слова", "Words", "Слова"), value: words)) }
            withAnimation(.smooth(duration: 0.3)) {
                slip = Slip(title: name, sub: Tx("Подарунок", "Gift", "Подарок"), symbol: "gift.fill", sign: "−", amount: sum, status: Tx("Надіслано", "Sent", "Отправлено"), lines: lines, named: who?.known == true)
            }
            await model.feedback(risk.record.id, correct: true)
            await done()
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: Розгорнути

struct GiftOpenView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    let tx: API.Transaction
    var from: String?
    @State private var name = ""
    @State private var open = false
    @State private var sum = 0.0

    var body: some View {
        let gift = Gift(tx), paper = gift?.paper ?? .lime, ink = paper.night ? Color.white : Theme.onAccent
        ZStack {
            if paper.night {
                Theme.sky.ignoresSafeArea()
                GeometryReader { g in
                    RomeNight().frame(width: g.size.height * 0.62, height: g.size.height * 0.62).frame(width: g.size.width).frame(maxHeight: .infinity, alignment: .bottom).clipped()
                }
                .ignoresSafeArea()
            } else { paper.ground.ignoresSafeArea() }
            VStack(spacing: 0) {
                VStack(spacing: 4) {
                    if open {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            RollingAmount(value: sum, size: 76)
                            Text("TAX").font(Theme.ui(22, .bold)).tracking(1.5).opacity(0.8)
                        }
                        .foregroundStyle(paper.night ? Theme.accent : Theme.onAccent)
                        if let w = gift?.words, !w.isEmpty { Text(w).font(Theme.ui(26, .bold)).tracking(-0.4).multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.6) }
                        Text(name).font(Theme.ui(18, .semibold)).opacity(0.75).padding(.top, 4)
                    } else {
                        Text(Tx("Подарунок", "A gift", "Подарок")).font(Theme.ui(22, .semibold)).opacity(0.8)
                        Text(name).font(Theme.ui(46, .bold)).tracking(-1.4).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5)
                    }
                }
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, minHeight: 190, alignment: .top)
                .padding(.top, 74)
                Spacer(minLength: 0)
                ZStack {
                    GiftBox(paper: paper, open: open, alive: true).frame(maxWidth: 330)
                    if open { CoinBurst() }
                }
                .contentShape(.rect).onTapGesture { unwrap() }
                Spacer(minLength: 12)
                Button(open ? L("Готово").s : Tx("Відкрити", "Open", "Открыть")) { open ? dismiss() : unwrap() }
                    .buttonStyle(GiftButton(lime: paper.night))
            }
            .padding(.horizontal, 24).padding(.bottom, 12)
        }
        .overlay(alignment: .topTrailing) {
            if !open {
                Button { dismiss() } label: { Image(systemName: "xmark").font(Theme.ui(20, .bold)).foregroundStyle(ink).frame(width: 48, height: 48).contentShape(.rect) }
                    .padding(.trailing, 10).accessibilityLabel(L("Закрити").s)
            }
        }
        .preferredColorScheme(paper.night ? .dark : .light)
        .onAppear { model.coverNight = paper.night }
        .onDisappear { model.coverNight = nil }
        .sensoryFeedback(.success, trigger: open)
        .task {
            name = from ?? tx.relatedAccount ?? ""
            if from == nil, let p = await Person.load(model.api).first(where: { $0.account == tx.relatedAccount }) { name = p.name }
            #if DEBUG
            if ProcessInfo.processInfo.environment["KOPIYKA_GIFT"] == "open" { try? await Task.sleep(for: .seconds(1)); unwrap() }
            #endif
        }
    }

    private func unwrap() {
        guard !open else { return }
        Gift.opened.insert(tx.id)
        withAnimation(reduce ? .easeOut(duration: 0.2) : .smooth(duration: 0.4)) { open = true }
        withAnimation(reduce ? nil : .easeOut(duration: 1.1).delay(0.25)) { sum = tx.amount }
    }
}

private struct GiftButton: ButtonStyle {
    let lime: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Theme.ui(style: .body, .bold)).foregroundStyle(lime ? Theme.onAccent : .white)
            .frame(maxWidth: .infinity).padding(.vertical, 17)
            .background(lime ? Theme.accent : Theme.bar, in: .rect(cornerRadius: 10, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.975 : 1).animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Монети вистрибують із коробки й падають.
private struct CoinBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var start = Date.now
    private static let coins: [(vx: Double, vy: Double, d: Double, spin: Double)] = (0..<22).map { i in
        let k = Double(i)
        return (sin(k * 2.4) * 240, -560 - abs(cos(k * 1.7)) * 330, 22 + Double(i * 7 % 17), sin(k) * 4)
    }

    var body: some View {
        if !reduce {
            TimelineView(.animation) { t in
                Canvas { c, size in
                    let s = t.date.timeIntervalSince(start)
                    guard s < 3, let mark = c.resolveSymbol(id: 0) else { return }
                    for k in Self.coins {
                        let x = size.width / 2 + k.vx * s, y = size.height * 0.5 + k.vy * s + 640 * s * s
                        var n = c
                        n.opacity = min(1, max(0, (2.4 - s) * 2))
                        n.translateBy(x: x, y: y); n.rotate(by: .radians(k.spin * s)); n.scaleBy(x: k.d / 60 * max(0.18, abs(cos(s * 5 + k.vx))), y: k.d / 60)
                        n.draw(mark, at: .zero)
                    }
                } symbols: {
                    Circle().fill(Theme.accent).overlay(Circle().strokeBorder(Theme.onAccent.opacity(0.35), lineWidth: 2.5))
                        .overlay(MarkView(height: 27, color: Theme.onAccent.opacity(0.8))).frame(width: 60, height: 60).tag(0)
                }
            }
            .padding(-160).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
