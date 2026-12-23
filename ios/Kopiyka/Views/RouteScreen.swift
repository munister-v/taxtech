import SwiftUI

/// Екран за маршрутом. Відкривається поверх будь-якої вкладки.
struct RouteScreen: View {
    @Environment(AppModel.self) private var model
    let route: AppRoute

    private func refresh() async { model.syncTick += 1 }

    var body: some View {
        switch route {
        case .roma: RomaView(done: refresh)
        case .month: MonthStory()
        case .receive: ReceiveView()
        case .change: ChangeJarView(done: refresh)
        case .upcoming: NavigationStack { UpcomingView().closable() }
        case .search: SearchView()
        case .transfer: BalanceGate { TransferView(balance: $0, done: refresh) }
        case .topup: TopUpView(done: refresh)
        case .wardrobe: WardrobeView()
        case .converter: ConverterView()
        case .balance: BalanceView()
        case .people: PeopleView()
        case .spend: SpendView()
        case .rain: CoinRainView()
        case .year: YearStory()
        case .gift: BalanceGate { GiftView(balance: $0, done: refresh) }
        case .scan: EmptyView()
        }
    }
}

/// Переказ за чужим QR «Отримати».
struct RequestedTransfer: View {
    @Environment(AppModel.self) private var model
    let request: PayRequest
    var body: some View {
        BalanceGate { TransferView(balance: $0, startRecipient: request.account, startAmount: request.amount) { model.syncTick += 1 } }
    }
}

/// Переказу потрібен баланс: спершу з кешу, далі з мережі.
private struct BalanceGate<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder let content: (Double) -> Content
    @State private var balance: Double?

    var body: some View {
        Group {
            if let balance { content(balance) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground() }
        }
        .task { balance = (try? await model.api.account().balance) ?? (model.api.cached("accounts/main", as: API.Account.self)?.balance ?? 0) }
    }
}

private struct Closable: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    func body(content: Content) -> some View {
        content.toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрити").s) { dismiss() } } }
    }
}

extension View {
    /// Кнопка «Закрити» в шапці аркуша.
    func closable() -> some View { modifier(Closable()) }
}
