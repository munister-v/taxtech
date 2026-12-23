import SwiftUI

/// Вкладка «Ще»: усе, що не лізе на панель, у вигляді плиток замість стандартного списку iOS.
struct MoreHub: View {
    @Environment(AppModel.self) private var model
    @State private var profile = false
    @State private var shop = false
    @State private var lab = false
    @State private var terminal = false
    @State private var sheet: Sheet?
    @State private var kyc = KYCState.load()
    @State private var name = ""

    enum Sheet: String, Identifiable { case money, receipt, assistant; var id: String { rawValue } }

    /// Зовнішній перехід (наприклад, «в магазин» з іншої вкладки).
    @Binding var jump: Jump?
    enum Jump: Equatable { case shop, lab }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    ScreenTitle(Tx("Ще", "More", "Ещё"))
                    profileCard
                    heroes
                    section(nil, [
                        action(L("Пошук").s, "magnifyingglass") { model.route = .search },
                        action(Tx("Рим", "Rome", "Рим"), "map") { model.route = .roma },
                        action(Tx("Мій місяць", "My month", "Мой месяц"), "calendar.badge.clock") { model.route = .month },
                        action(Tx("Мій рік", "My year", "Мой год"), "sparkles") { model.route = .year },
                        action(Tx("Баланс", "Balance", "Баланс"), "chart.xyaxis.line") { model.route = .balance },
                        action(Tx("Витрати", "Spending", "Траты"), "square.grid.2x2") { model.route = .spend },
                        action(Tx("Люди", "People", "Люди"), "bubble.left.and.bubble.right") { model.route = .people },
                        action(Tx("Подарунок", "Gift", "Подарок"), "gift") { model.route = .gift },
                        action(Tx("Гардероб", "Wardrobe", "Гардероб"), "tshirt") { model.route = .wardrobe },
                        action(Tx("Дощ із монет", "Coin rain", "Дождь из монет"), "gamecontroller") { model.route = .rain },
                    ])
                    section(Tx("Гроші", "Money", "Деньги"), [
                        tile(Tx("Рахунки й обмін", "Accounts & FX", "Счета и обмен"), "globe.europe.africa") { AccountsView() },
                        action(Tx("Конвертер", "Converter", "Конвертер"), "camera.viewfinder") { model.route = .converter },
                        tile(Tx("Довідки", "Certificates", "Справки"), "doc.badge.gearshape") { CertificatesLauncher() },
                        tile(L("Депозити").s, "banknote") { DepositsView() },
                        tile(L("Кредити").s, "percent") { CreditsView() },
                        tile(L("Цілі").s, "target") { GoalsView() },
                        action(Tx("Решта", "Spare change", "Сдача"), "circle.hexagongrid") { model.route = .change },
                        tile(L("Донати").s, "heart") { DonationsView() },
                        tile(L("Виплати").s, "arrow.down") { PayoutsView() },
                        tile(L("Борги").s, "person.2") { DebtsView() },
                    ])
                    section(Tx("Платежі", "Payments", "Платежи"), [
                        action(Tx("Отримати", "Get paid", "Получить"), "qrcode") { model.route = .receive },
                        tile(Tx("Календар", "Calendar", "Календарь"), "calendar") { UpcomingView() },
                        tile(Tx("Контакти", "Contacts", "Контакты"), "person.crop.rectangle.stack") { ContactsView() },
                        tile(Tx("Ліміти", "Limits", "Лимиты"), "gauge.with.needle") { LimitsView() },
                        tile(L("Виписки").s, "doc.text") { StatementsView() },
                        tile(L("Аналітика").s, "chart.bar") { AnalyticsView() },
                    ])
                    section(Tx("На телефоні", "On your phone", "На телефоне"), [
                        action(L("Облік витрат").s, "list.bullet.rectangle") { sheet = .money },
                        action(L("Розпізнати чек").s, "doc.text.viewfinder") { sheet = .receipt },
                        action(L("Помічник").s, "text.bubble") { sheet = .assistant },
                        tile(Tx("Приватність", "Privacy", "Приватность"), "hand.raised") { DataControlsView() },
                    ])
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 120)
            }
            .auroraBackground()
            .scrimOnScroll()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $profile, onDismiss: { kyc = KYCState.load() }) { ProfileView().presentationDragIndicator(.visible) }
            .sheet(item: $sheet) { s in
                Group {
                    switch s {
                    case .money: MoneyView()
                    case .receipt: ReceiptView(closable: true)
                    case .assistant: AssistantView()
                    }
                }
                .presentationDragIndicator(.visible)
            }
            .fullScreenCover(isPresented: $terminal) { PosTerminalView() }
            .fullScreenCover(isPresented: $shop) { closable { ShopView(topInset: 54) } }
            .fullScreenCover(isPresented: $lab) { closable { LabHome() } }
            .task { name = DisplayName.of((try? await model.api.me())?.fullName) }
            .onAppear { kyc = KYCState.load(); consume() }
            .onChange(of: jump) { _, _ in consume() }
        }
    }

    private func consume() {
        guard let j = jump else { return }
        jump = nil
        switch j {
        case .shop: shop = true
        case .lab: lab = true
        }
    }

    private func closable<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ZStack(alignment: .topLeading) {
            content()
            Button { shop = false; lab = false } label: {
                Image(systemName: "xmark").font(Theme.ui(15, .semibold)).frame(width: 40, height: 40).glassCircle()
            }
            .buttonStyle(PressScale())
            .padding(.leading, 16).padding(.top, 6)
        }
    }

    // MARK: Профіль

    private var profileCard: some View {
        Button { profile = true } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(name.isEmpty ? "TaxTech" : name).font(Theme.ui(style: .title3, .bold)).lineLimit(1)
                    KYCBadge(verified: kyc.level == .verified)
                }
                Spacer()
                Image(systemName: "chevron.right").font(Theme.ui(style: .footnote, .bold)).foregroundStyle(.secondary)
            }
            .padding(16)
            .safeAreaInset(edge: .bottom, spacing: 0) { limitStrip }
            .glass(24)
            .foregroundStyle(Theme.ink)
        }
        .buttonStyle(PressScale())
    }

    private var limitStrip: some View {
        let verified = kyc.level == .verified
        return HStack {
            Text(verified ? Tx("Ліміт на переказ", "Transfer limit", "Лимит на перевод")
                          : Tx("Ліміт на переказ", "Transfer limit", "Лимит на перевод"))
                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            Text(Format.short(KYCLimits.transfer)).font(Theme.mono(14, .bold)).foregroundStyle(Theme.accentText)
            if !verified {
                Image(systemName: "arrow.right").font(Theme.ui(style: .caption1, .bold)).foregroundStyle(Theme.accentText)
                Text(Format.short(KYCLimits.verified)).font(Theme.mono(14, .bold)).foregroundStyle(Theme.accentText)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: Theme.hairline) }
    }

    // MARK: Великі плитки

    @ViewBuilder private var heroes: some View {
        VStack(spacing: 12) {
            if Build.shop {
                hero(title: "SAINT AGNES", sub: Tx("Магазин · оплата в TAX", "Shop · pay in TAX", "Магазин · оплата в TAX"), symbol: "bag.fill",
                     colors: [Theme.bar, Color(red: 0.17, green: 0.21, blue: 0.13)]) { shop = true }
            }
            HStack(spacing: 12) {
                hero(title: Tx("Термінал", "Terminal", "Терминал"), sub: "3‑D Secure", symbol: "wave.3.right", compact: true,
                     colors: [Theme.accent, Theme.accent], dark: true) { terminal = true }
                if model.expert {
                    hero(title: "Studio", sub: Tx("Лабораторія", "Lab", "Лаборатория"), symbol: "flask.fill", compact: true,
                         colors: [Theme.bar, Color(red: 0.17, green: 0.21, blue: 0.13)]) { lab = true }
                }
            }
        }
    }

    private func hero(title: String, sub: String, symbol: String, compact: Bool = false, colors: [Color], dark: Bool = false,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Theme.ui(compact ? 17 : 20, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(sub).font(Theme.ui(style: .footnote, .regular)).opacity(0.72).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4)
                Image(systemName: symbol)
                    .font(Theme.ui(compact ? 20 : 24, .regular))
                    .foregroundStyle(dark ? Theme.onAccent : Theme.accent)
            }
            .foregroundStyle(dark ? Theme.onAccent : Color.white)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .frame(height: compact ? 76 : 88)
            .background(dark ? Theme.accent : Theme.bar, in: .rect(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressScale())
    }

    // MARK: Сітка

    /// Розділ - один перелік рядків на спільній поверхні, а не сітка однакових плиток зі значками.
    private func section(_ title: String?, _ tiles: [AnyView]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(.secondary).padding(.leading, 4) }
            VStack(spacing: 0) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { i, t in
                    if i > 0 { Rectangle().fill(Theme.line).frame(height: Theme.hairline).padding(.leading, 56) }
                    t
                }
            }
            .glass(20)
        }
    }

    private func tileBody(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(Theme.ui(17, .regular))
                .foregroundStyle(Theme.ink.opacity(0.8))
                .frame(width: 26)
            Text(title).font(Theme.ui(style: .body, .medium)).lineLimit(1)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(Theme.ui(13, .semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(.rect)
        .foregroundStyle(Theme.ink)
    }

    private func tile<D: View>(_ title: String, _ symbol: String, @ViewBuilder _ destination: @escaping () -> D) -> AnyView {
        AnyView(NavigationLink { destination() } label: { tileBody(title, symbol) }.buttonStyle(.plain))
    }

    private func action(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> AnyView {
        AnyView(Button(action: run) { tileBody(title, symbol) }.buttonStyle(.plain))
    }
}

/// Довідки без попереднього екрана рахунків: сама підтягує рахунки.
struct CertificatesLauncher: View {
    @Environment(AppModel.self) private var model
    @State private var accounts: [API.FXAccount] = []

    var body: some View {
        Group {
            if accounts.isEmpty { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground() }
            else { CertificatesView(accounts: accounts) }
        }
        .task { accounts = (try? await model.api.fxAccounts().accounts) ?? [] }
    }
}
