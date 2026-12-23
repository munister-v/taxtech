import SwiftUI

// Пошук по всьому застосунку: функції, операції, люди, заклади Рима.

struct Feature: Identifiable {
    enum Go { case route(AppRoute), page(@MainActor () -> AnyView) }
    let title: String, symbol: String
    /// Слова, якими це шукають усіма мовами.
    let words: String
    let go: Go
    var id: String { title }

    @MainActor static var all: [Feature] {
        func p<V: View>(_ t: String, _ s: String, _ w: String, @ViewBuilder _ v: @escaping @MainActor () -> V) -> Feature { .init(title: t, symbol: s, words: w, go: .page { AnyView(v()) }) }
        func r(_ t: String, _ s: String, _ w: String, _ x: AppRoute) -> Feature { .init(title: t, symbol: s, words: w, go: .route(x)) }
        return [
            r(L("Переказ").s, "arrow.right", "send money transfer invia inviare bonifico überweisen geld відправити гроші отправить", .transfer),
            r(L("Поповнити").s, "arrow.down.to.line", "top up add ricarica aufladen внести", .topup),
            r(Tx("Отримати", "Get paid", "Получить"), "qrcode", "receive request qr link ricevi chiedi empfangen anfordern запросити реквізити рахунок ссылка", .receive),
            r(Tx("Сканувати QR", "Scan QR", "Сканировать QR"), "qrcode.viewfinder", "camera pay invoice paga scansiona scannen оплатити камера", .scan),
            r(Tx("Рим", "Rome", "Рим"), "map", "roma map city places karte mappa карта місто заклади город", .roma),
            r(Tx("Мій місяць", "My month", "Мой месяц"), "calendar.badge.clock", "story stories summary recap mese monat історії підсумок итоги", .month),
            r(Tx("Мій рік", "My year", "Мой год"), "sparkles", "year recap wrapped 2026 anno jahr рік підсумок год итоги", .year),
            r(Tx("Решта", "Spare change", "Сдача"), "circle.hexagongrid", "round up jar savings resto wechselgeld округлення банка копилка скарбничка", .change),
            r(Tx("Календар", "Calendar", "Календарь"), "calendar", "upcoming planned payments scadenze termine платежі заплановані", .upcoming),
            r(Tx("Баланс", "Balance", "Баланс"), "chart.xyaxis.line", "history forecast chart saldo andamento previsione verlauf prognose прогноз графік график история", .balance),
            r(Tx("Витрати", "Spending", "Траты"), "square.grid.2x2", "budget limit category categories expenses spese categorie ausgaben kategorien категорії ліміт расходы", .spend),
            r(Tx("Люди", "People", "Люди"), "bubble.left.and.bubble.right", "chat contacts friends persone amici personen freunde друзі контакти переписка листування", .people),
            r(Tx("Подарунок", "Gift", "Подарок"), "gift", "present birthday regalo geschenk compleanno geburtstag свято день народження подарить праздник", .gift),
            r(Tx("Конвертер", "Converter", "Конвертер"), "arrow.left.arrow.right", "rate currency camera price menu euro dollar convertitore cambio prezzo umrechner kurs preis курс валюта ціна меню цена", .converter),
            r(Tx("Дощ із монет", "Coin rain", "Дождь из монет"), "gamecontroller", "game play gioco spiel гра игра lupo лупо", .rain),
            r(Tx("Гардероб", "Wardrobe", "Гардероб"), "tshirt", "lupo wolf лупо вовк волк outfit clothes hat glasses guardaroba lupo kleiderschrank garderobe одяг одежда шарф очки окуляри", .wardrobe),
            p(Tx("Рахунки й обмін", "Accounts & FX", "Счета и обмен"), "globe.europe.africa", "currency exchange euro dollar eur usd uah cambio währung валюта курс євро долар") { AccountsView() },
            p(Tx("Довідки", "Certificates", "Справки"), "doc.badge.gearshape", "certificate document certificato bescheinigung документ") { CertificatesLauncher() },
            p(L("Депозити").s, "banknote", "deposit interest savings deposito zinsen відсотки проценты вклад") { DepositsView() },
            p(L("Кредити").s, "percent", "loan credit prestito kredit позика заём") { CreditsView() },
            p(L("Цілі").s, "target", "goal save obiettivo ziel накопичення копить") { GoalsView() },
            p(L("Донати").s, "heart", "donate charity dona spenden благодійність") { DonationsView() },
            p(L("Виплати").s, "arrow.down", "salary payout stipendio gehalt зарплата") { PayoutsView() },
            p(L("Борги").s, "person.2", "debt owe split debiti schulden винні долги") { DebtsView() },
            p(Tx("Контакти", "Contacts", "Контакты"), "person.crop.rectangle.stack", "people contatti kontakte люди") { ContactsView() },
            p(Tx("Ліміти", "Limits", "Лимиты"), "gauge.with.needle", "budget recurring subscription limiti регулярні бюджет подписки") { LimitsView() },
            p(L("Виписки").s, "doc.text", "statement pdf csv estratto auszug") { StatementsView() },
            p(L("Аналітика").s, "chart.bar", "analytics spending stats statistiche statistik статистика витрати") { AnalyticsView() },
            p(L("Сповіщення").s, "bell", "notifications push notifiche benachrichtigungen уведомления") { NoticesView() },
            p(L("Безпека").s, "lock", "pin face id touch password device security lock hide sicurezza codice sicherheit gerät пін пароль замок пристрої пин устройства сховати скрыть") { SecurityView() },
            p(Tx("Вигляд", "Appearance", "Оформление"), "circle.lefthalf.filled", "dark light theme mode icon тема темна світла значок тёмная светлая scuro chiaro aspetto dunkel hell") { LookView() },
            p(Tx("Приватність", "Privacy", "Приватность"), "hand.raised", "privacy data delete dati datenschutz дані") { DataControlsView() },
        ]
    }
}

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var history: [API.Transaction] = []
    @State private var contacts: [API.Contact] = []
    @State private var places: [Rome.Place] = []
    @State private var selected: API.Transaction?
    #if DEBUG
    @State private var debugPage: Feature?
    #endif

    private var q: String { text.trimmingCharacters(in: .whitespaces) }
    private func hit(_ s: String?) -> Bool { s?.localizedStandardContains(q) ?? false }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if q.isEmpty { group(nil, Array(Feature.all.prefix(8))) { feature($0) } } else { results }
                }
                .padding(Theme.gutter).padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.immediately)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Tx("Функція, операція, місце", "Feature, payment, place", "Функция, операция, место"))
            .navigationTitle(L("Пошук").s)
            .navigationBarTitleDisplayMode(.inline)
            .closable()
            #if DEBUG
            .navigationDestination(isPresented: Binding(get: { debugPage != nil }, set: { if !$0 { debugPage = nil } })) {
                if case .page(let v)? = debugPage?.go { v() }
            }
            #endif
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sheet(item: $selected) { TransactionDetailView(tx: $0) }
        .task {
            history = model.api.cached("transactions/history") ?? []
            async let h = model.api.history()
            async let c = model.api.contacts()
            places = await Rome.book.value.places
            if let v = try? await h { history = v }
            contacts = (try? await c) ?? []
            #if DEBUG
            if let t = ProcessInfo.processInfo.environment["KOPIYKA_FIND"] { text = t }
            if let t = ProcessInfo.processInfo.environment["KOPIYKA_PAGE"] { debugPage = Feature.all.first { $0.symbol == t } }
            #endif
        }
    }

    @ViewBuilder private var results: some View {
        let f = Feature.all.filter { hit($0.title) || hit($0.words) }
        let people = contacts.filter { hit($0.contactName) || hit($0.accountNumber) }
        let sum = Double(q.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: " ", with: ""))
        let ops = Array(history.filter { hit(TransactionRow(tx: $0).title) || hit($0.note) || hit($0.relatedAccount) || (sum != nil && $0.amount.rounded(.down) == sum?.rounded(.down)) }.prefix(6))
        let spots = q.count > 1 ? Array(places.filter { hit($0.name) }.prefix(8)) : []
        let quick = asks
        if f.isEmpty && people.isEmpty && ops.isEmpty && spots.isEmpty && quick.isEmpty {
            VStack(spacing: 10) {
                LupoView(pose: .bust, look: .init(x: 0, y: -2)).frame(width: 150, height: 150)
                Text(L("Нічого не знайдено").s).font(Theme.ui(18, .bold))
            }
            .frame(maxWidth: .infinity).padding(.top, 50)
        }
        group(nil, quick) { a in Button { run(a) } label: { ask(a) } }
        group(nil, f) { feature($0) }
        group(Tx("Контакти", "Contacts", "Контакты"), people) { c in
            NavigationLink { PersonView(person: Person(account: (c.accountNumber ?? "").uppercased(), name: c.contactName)) {} } label: {
                line(badge: SlipBadge(initials: Slip.initials(c.contactName), symbol: "person.fill", size: 36), c.contactName, c.accountNumber ?? "")
            }
            .disabled(c.accountNumber?.isEmpty ?? true)
        }
        group(L("Операції").s, ops) { t in
            Button { selected = t } label: { ActivityRow(tx: t).contentShape(.rect) }
        }
        group("Roma", spots) { p in
            Button { model.romaPlace = p.id; model.route = .roma } label: { line(badge: SlipBadge(symbol: Rome.symbol(p.cat), size: 36), p.name, p.rione) }
        }
    }

    // MARK: Слова, які одразу щось роблять: «50 Marco», «100 eur», «200»

    private struct Ask: Identifiable { let id: String; let symbol: String; let sum: String; let to: String; let act: Act }
    private enum Act { case pay(PayRequest), convert }

    private static let money: [(String, [String])] = [
        ("EUR", ["eur", "€", "euro", "євро", "евро"]), ("USD", ["usd", "$", "dollar", "долар", "доллар"]), ("GBP", ["gbp", "£", "pound", "фунт", "sterlin", "pfund"]),
        ("CHF", ["chf", "franc", "франк"]), ("PLN", ["pln", "zł", "zloty", "злот"]),
    ]

    private var asks: [Ask] {
        guard let m = q.firstMatch(of: /(\d[\d ]*(?:[.,]\d{1,2})?)/), let sum = Double(String(m.1).replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")), sum > 0, sum < 10_000_000 else { return [] }
        let rest = q.replacingCharacters(in: m.range, with: " ").trimmingCharacters(in: .whitespaces).lowercased()
        if let cur = Self.money.first(where: { $0.1.contains { rest.hasPrefix($0) } })?.0 {
            guard let v = RateBook.saved.turn(sum, cur, "TAX") else { return [] }
            return [Ask(id: cur, symbol: "arrow.left.arrow.right", sum: "\(Format.amount(sum)) \(cur)", to: "≈ \(RateBook.brief(v)) TAX", act: .convert)]
        }
        // «50 Marco», «Marco 50», «переказати 50 Marco»
        let words = rest.split(separator: " ").map(String.init).filter { $0.count > 1 }
        let known = contacts.filter { $0.accountNumber?.isEmpty == false }
        let who = words.isEmpty ? Array(known.prefix(3)) : known.filter { c in words.contains { w in c.contactName.split(separator: " ").contains { $0.localizedLowercase.hasPrefix(w) } } }
        var out = who.map { c in Ask(id: c.accountNumber ?? "", symbol: "arrow.up.right", sum: Format.short(sum), to: c.contactName, act: .pay(PayRequest(account: c.accountNumber ?? "", amount: sum))) }
        if words.isEmpty, let v = RateBook.saved.turn(sum, "TAX", "EUR") { out.append(Ask(id: "fx", symbol: "arrow.left.arrow.right", sum: Format.short(sum), to: "≈ \(RateBook.brief(v)) EUR", act: .convert)) }
        return out
    }

    private func run(_ a: Ask) {
        switch a.act {
        case .pay(let r): model.payRequest = r
        case .convert: model.route = .converter
        }
    }

    private func ask(_ a: Ask) -> some View {
        HStack(spacing: 14) {
            Image(systemName: a.symbol).font(Theme.ui(15, .bold)).foregroundStyle(Theme.onAccent).frame(width: 34, height: 34).background(Theme.accent, in: .rect(cornerRadius: 9, style: .continuous))
            Text(a.sum).font(Theme.ui(style: .body, .bold)).monospacedDigit().layoutPriority(1)
            Spacer(minLength: 8)
            Text(a.to).font(Theme.ui(style: .body, .medium)).foregroundStyle(Theme.muted)
        }
        .lineLimit(1).padding(.horizontal, 14).frame(minHeight: 54).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func group<T: Identifiable, V: View>(_ title: String?, _ items: [T], @ViewBuilder _ row: @escaping (T) -> V) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if let title { Text(title).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.muted).padding(.leading, 4) }
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, x in
                        if i > 0 { Rule() }
                        row(x)
                    }
                }
                .buttonStyle(RowPress())
                .glass(12)
            }
        }
    }

    @ViewBuilder private func feature(_ f: Feature) -> some View {
        switch f.go {
        case .route(let r): Button { model.route = r } label: { name(f) }
        case .page(let v): NavigationLink { v() } label: { name(f) }
        }
    }

    private func name(_ f: Feature) -> some View {
        HStack(spacing: 14) {
            Image(systemName: f.symbol).font(Theme.ui(17, .semibold)).foregroundStyle(Theme.accentText).frame(width: 28)
            Text(f.title).font(Theme.ui(style: .body, .semibold)).lineLimit(1)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(Theme.ui(12, .bold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16).frame(minHeight: 52).contentShape(.rect)
    }

    private func line(badge: SlipBadge, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            badge
            Text(title).font(Theme.ui(style: .body, .semibold)).lineLimit(1)
            Spacer(minLength: 8)
            Text(sub).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .padding(.horizontal, 14).padding(.vertical, 9).contentShape(.rect)
    }
}
