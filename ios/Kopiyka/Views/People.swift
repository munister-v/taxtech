import SwiftUI

// «Люди»: з ким ходять гроші. Перекази з однією людиною стрічкою, як листування.

struct Person: Identifiable, Hashable {
    let account: String
    let name: String
    var known = true
    var last: Date?
    /// Скільки прийшло від людини мінус скільки пішло до неї.
    var net = 0.0
    /// Останні слова з переказу.
    var words: String?
    var id: String { account }

    @MainActor static func load(_ api: API) async -> [Person] {
        async let c = api.contacts()
        async let h = api.history()
        let mine = await api.number()
        let book = ((try? await c) ?? []).filter { !($0.accountNumber ?? "").isEmpty }
        if !book.isEmpty { Names.fill(book) }
        let moves = Dictionary(grouping: ((try? await h) ?? []).filter { $0.txType == "transfer" && ($0.relatedAccount ?? "").hasPrefix("KP-") && $0.relatedAccount != mine }) { $0.relatedAccount ?? "" }
        var out = book.reduce(into: [String: Person]()) { d, x in
            let n = (x.accountNumber ?? "").uppercased()
            d[n] = Person(account: n, name: x.contactName)
        }
        for (n, list) in moves {
            var p = out[n] ?? Person(account: n, name: n, known: false)
            let latest = list.max { $0.date < $1.date }
            p.last = latest?.date
            p.words = latest.flatMap { words($0, p) }
            p.net = list.reduce(0) { $0 + ($1.isIncome ? $1.amount : -$1.amount) }
            out[n] = p
        }
        return out.values.sorted { ($0.last ?? .distantPast, $1.name) > ($1.last ?? .distantPast, $0.name) }
    }
}

/// Імена з контактів для історії й чеків: «Sofia Greco» замість «Швидкий переказ».
@MainActor @Observable final class Names {
    private static let shared = Names()
    private var people: [String: String] = [:]
    /// Читає екран - і перемалюється, щойно імена приїдуть.
    static var book: [String: String] {
        get { shared.people }
        set { if shared.people != newValue { shared.people = newValue } }
    }
    static func fill(_ list: [API.Contact]) {
        book = list.reduce(into: [:]) { d, c in if let n = c.accountNumber, !n.isEmpty { d[n.uppercased()] = c.contactName } }
    }
}

extension API.Transaction {
    /// Підписи сервера без призначення всіма мовами: у кеші вони лежать мовою минулого запиту.
    @MainActor private static let plain: Set<String> = ["Швидкий переказ", "Переказ по картці", "Переказ"].reduce(into: []) { s, k in s.insert(k); s.formUnion(Translator.table[k].map { Array($0.values) } ?? []) }
    /// Кому чи від кого переказ, якщо людина є в контактах.
    @MainActor var person: String? { txType == "transfer" ? Names.book[(relatedAccount ?? "").uppercased()] : nil }
    /// Слова людини до переказу. Службовий підпис сервера без призначення - не слова.
    @MainActor var words: String? {
        guard txType == "transfer" else { return nil }
        if let g = Gift(self) { return g.words.isEmpty ? nil : g.words }
        let d = said
        guard !d.isEmpty, !Self.plain.contains(d), d != person, d != relatedAccount else { return nil }
        return Translator.server(d)
    }
}

extension Person {
    @MainActor static func words(_ tx: API.Transaction, _ p: Person) -> String? { tx.words.flatMap { $0 == p.name ? nil : $0 } }
}

struct PeopleView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var people: [Person]?
    @State private var adding = false
    @State private var path: [Person] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if let people {
                    if people.isEmpty {
                        VStack(spacing: 14) {
                            LupoView().frame(width: 190)
                            Button(L("Додати контакт").s) { adding = true }.buttonStyle(InkButton())
                        }
                        .padding(.horizontal, Theme.gutter).padding(.top, 60)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(people.enumerated()), id: \.element.id) { i, p in
                                if i > 0 { Rule().padding(.leading, 76) }
                                NavigationLink(value: p) { row(p) }.buttonStyle(RowPress())
                            }
                        }
                        .glass(12).padding(Theme.gutter)
                    }
                } else {
                    ProgressView().padding(60)
                }
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .navigationTitle(Tx("Люди", "People", "Люди"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Person.self) { PersonView(person: $0) { await load() } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Закрити").s) { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel(L("Додати контакт").s)
                }
            }
            .sheet(isPresented: $adding) { NewContactView { await load() } }
            .task {
                await load()
                #if DEBUG
                if let a = ProcessInfo.processInfo.environment["KOPIYKA_PERSON"], let p = people?.first(where: { $0.account == a }) { path = [p] }
                #endif
            }
            .refreshable { await load() }
        }
    }

    private func load() async { people = await Person.load(model.api) }

    private func row(_ p: Person) -> some View {
        HStack(spacing: 14) {
            PersonBadge(person: p)
            VStack(alignment: .leading, spacing: 3) {
                Text(p.name).font(Theme.ui(style: .body, .semibold)).lineLimit(1)
                Text([p.last.map { BankText.dayTitle($0) } ?? p.account, p.words].compactMap { $0 }.joined(separator: " · ")).lineLimit(1).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            if p.net != 0 {
                Text((p.net > 0 ? "+" : "−") + Format.amount(abs(p.net))).font(Theme.ui(18, .semibold)).monospacedDigit()
                    .foregroundStyle(p.net > 0 ? Theme.income : Theme.ink)
            }
            Image(systemName: "chevron.right").font(Theme.ui(12, .bold)).foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 16).padding(.vertical, 13).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct PersonBadge: View {
    let person: Person
    var size: CGFloat = 46
    var body: some View {
        SlipBadge(initials: person.known ? Slip.initials(person.name) : nil, symbol: "person.fill", size: size, tint: Theme.accent.opacity(0.34))
    }
}

/// Люди, з якими вже ходили гроші: одне торкання замість номера рахунку.
struct PeopleStrip: View {
    let people: [Person]
    @Binding var account: String
    /// Поле зайняте іншим (номером картки): нікого не вибрано.
    var off = false
    var pick: () -> Void = {}

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 6) {
                ForEach(people.prefix(12)) { p in
                    let on = !off && account == p.account
                    Button { withAnimation(.snappy(duration: 0.2)) { pick(); account = on ? "" : p.account } } label: {
                        VStack(spacing: 7) {
                            PersonBadge(person: p, size: 56)
                                .padding(4).overlay(Circle().strokeBorder(on ? Theme.ink : .clear, lineWidth: 2.5))
                            Text(p.known ? String(p.name.split(separator: " ").first ?? "") : "•• \(p.account.suffix(4))")
                                .font(Theme.ui(style: .footnote, on ? .bold : .medium)).foregroundStyle(on ? Theme.ink : Theme.muted).lineLimit(1)
                        }
                        .frame(width: 74).contentShape(.rect)
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(p.name).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, Theme.gutter - 9)
        }
        .padding(.horizontal, -Theme.gutter)
        .sensoryFeedback(.selection, trigger: account)
    }
}

struct PersonView: View {
    @Environment(AppModel.self) private var model
    let person: Person
    var closable = false
    let changed: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var list: [API.Transaction]?
    @State private var balance: Double?
    @State private var asking = false
    @State private var opened: API.Transaction?
    @State private var gifting: Double?
    @State private var unwrapping: API.Transaction?

    private var sent: Double { (list ?? []).filter { !$0.isIncome }.reduce(0) { $0 + $1.amount } }
    private var got: Double { (list ?? []).filter(\.isIncome).reduce(0) { $0 + $1.amount } }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                head
                if let list {
                    let items = Array(list.reversed())
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, tx in
                        if i == 0 || !Calendar.current.isDate(items[i - 1].date, inSameDayAs: tx.date) {
                            Text(BankText.dayTitle(tx.date)).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.muted).padding(.top, 14).padding(.bottom, 2)
                        }
                        if let g = Gift(tx) { parcel(tx, g) } else { bubble(tx) }
                    }
                } else {
                    ProgressView().padding(40)
                }
            }
            .padding(.horizontal, Theme.gutter).padding(.bottom, 16)
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.top, for: .alignment)
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                Button(Tx("Попросити", "Ask", "Попросить")) { asking = true }.buttonStyle(LineButton())
                Button { Task { gifting = (try? await model.api.account().balance) ?? 0 } } label: { Image(systemName: "gift").font(Theme.ui(19, .semibold)) }
                    .buttonStyle(LineButton()).frame(width: 56).accessibilityLabel(Tx("Подарунок", "Gift", "Подарок"))
                Button(Tx("Надіслати", "Send", "Отправить")) { Task { balance = (try? await model.api.account().balance) ?? 0 } }.buttonStyle(InkButton())
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, Theme.gutter).padding(.vertical, 10).background(Theme.bg)
        }
        .navigationTitle(person.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if closable { ToolbarItem(placement: .cancellationAction) { Button(L("Закрити").s) { dismiss() } } } }
        .sheet(isPresented: Binding(get: { balance != nil }, set: { if !$0 { balance = nil } })) {
            TransferView(balance: balance ?? 0, startRecipient: person.account) { await load(); await changed(); model.syncTick += 1 }
        }
        .sheet(isPresented: Binding(get: { gifting != nil }, set: { if !$0 { gifting = nil } })) {
            GiftView(balance: gifting ?? 0, to: person.account) { await load(); await changed(); model.syncTick += 1 }
        }
        .fullScreenCover(item: $unwrapping) { GiftOpenView(tx: $0, from: person.name) }
        .sheet(isPresented: $asking) { ReceiveView() }
        .sheet(item: $opened) { TransactionDetailView(tx: $0) }
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        if let l = try? await model.api.thread(person.account) { withAnimation(.smooth(duration: 0.3)) { list = l } } else if list == nil { list = [] }
    }

    private var head: some View {
        VStack(spacing: 10) {
            PersonBadge(person: person, size: 72).padding(.top, 8)
            Button { model.copy(person.account) } label: {
                HStack(spacing: 6) { Text(person.account).monospacedDigit(); Image(systemName: "doc.on.doc").font(Theme.ui(12, .medium)) }
                    .font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(Theme.muted).frame(minHeight: 32).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel(L("Скопіювати номер рахунку").s).accessibilityValue(person.account)
            if sent + got > 0 {
                HStack(spacing: 0) {
                    side(Tx("Ви надіслали", "You sent", "Вы отправили"), sent)
                    Rectangle().fill(Theme.line).frame(width: 1, height: 38)
                    side(Tx("Ви отримали", "You got", "Вы получили"), got)
                }
                .padding(.vertical, 12).glass(12)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func side(_ t: String, _ v: Double) -> some View {
        VStack(spacing: 3) {
            Text(t).font(Theme.ui(style: .footnote, .medium)).foregroundStyle(Theme.muted)
            Text(Format.amount(v)).font(Theme.mono(20, .bold)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 8).accessibilityElement(children: .combine)
    }

    /// Подарунок у розмові: коробка, а нерозгорнутий ще й без суми.
    private func parcel(_ tx: API.Transaction, _ g: Gift) -> some View {
        let mine = !tx.isIncome, waits = unwrapping == nil && Gift.waits(tx)
        return Button { if waits { unwrapping = tx } else { opened = tx } } label: {
            VStack(spacing: 0) {
                GiftBox(paper: g.paper, alive: waits).frame(width: 148, height: 148).padding(.top, 2)
                    .frame(maxWidth: .infinity).background(g.paper.ground)
                VStack(alignment: .leading, spacing: 3) {
                    if waits {
                        Text(Tx("Відкрити", "Open", "Открыть")).font(Theme.ui(style: .body, .bold)).foregroundStyle(Theme.accentText).frame(maxWidth: .infinity)
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text((mine ? "" : "+") + Format.amount(tx.amount)).font(Theme.mono(25, .bold)).tracking(-0.9)
                            Text("TAX").font(Theme.ui(12, .bold)).tracking(0.8).opacity(0.7)
                        }
                        if !g.words.isEmpty { Text(g.words).font(Theme.ui(style: .body)).multilineTextAlignment(.leading) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 15).padding(.vertical, 11)
            }
            .frame(width: 214).foregroundStyle(Theme.ink).background(Theme.surface)
            .clipShape(shape(mine)).overlay(shape(mine).strokeBorder(Theme.line2, lineWidth: 0.9)).contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([Tx("Подарунок", "Gift", "Подарок"), waits ? nil : tx.spokenAmount, waits ? nil : g.words, BankText.dayTitle(tx.date)].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    private func bubble(_ tx: API.Transaction) -> some View {
        let mine = !tx.isIncome, text = Person.words(tx, person)
        return Button { opened = tx } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text((mine ? "" : "+") + Format.amount(tx.amount)).font(Theme.mono(25, .bold)).tracking(-0.9)
                    Text("TAX").font(Theme.ui(12, .bold)).tracking(0.8).opacity(0.7)
                    Text(tx.date.formatted(.dateTime.hour().minute().locale(Lang.current.locale))).font(Theme.ui(style: .caption1, .medium)).opacity(0.62).padding(.leading, 10)
                }
                if let text { Text(text).font(Theme.ui(style: .body)).multilineTextAlignment(.leading) }
            }
            .foregroundStyle(mine ? .white : Theme.ink)
            .padding(.horizontal, 15).padding(.vertical, 11)
            .background(mine ? Theme.bar : Theme.surface, in: shape(mine))
            .overlay(shape(mine).strokeBorder(mine ? .clear : Theme.line2, lineWidth: 0.9))
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .frame(maxWidth: 290, alignment: mine ? .trailing : .leading)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([tx.spokenAmount, text, BankText.dayTitle(tx.date)].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    private func shape(_ mine: Bool) -> UnevenRoundedRectangle {
        .rect(topLeadingRadius: 16, bottomLeadingRadius: mine ? 16 : 4, bottomTrailingRadius: mine ? 4 : 16, topTrailingRadius: 16, style: .continuous)
    }
}
