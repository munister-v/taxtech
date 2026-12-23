import MapKit
import SwiftUI

// Свій заклад у Римі: ліцензія, вид, ціни, каса й виплата на рахунок. Правила ті самі, що на карті сайту.

private let licence = 2000.0

private enum ShopPrice {
    static let all = ["low", "fair", "high"]
    static func title(_ p: String) -> String {
        switch p {
        case "low": Tx("Дешево", "Cheap", "Дёшево")
        case "high": Tx("Дорого", "Pricey", "Дорого")
        default: Tx("Звичайно", "Regular", "Обычно")
        }
    }
}

struct RomaOpenShop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let site: Rome.Site
    let done: (API.CityShop?) async -> Void

    @State private var name = ""
    @State private var cat = "cafe"
    @State private var price = "fair"
    @State private var scene: MKLookAroundScene?
    @State private var screen = Screen()
    @State private var slip: Slip?
    @FocusState private var focused: Bool

    /// Порожнє поле - назва з прикладу.
    private var clean: String { let n = name.trimmingCharacters(in: .whitespacesAndNewlines); return n.isEmpty ? Self.example(cat) : n }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(site.rione).font(Theme.ui(24, .bold)).tracking(-0.4)
                if let scene {
                    LookAroundPreview(initialScene: scene, allowsNavigation: true, showsRoadLabels: false)
                        .frame(height: 176).clipShape(.rect(cornerRadius: 12, style: .continuous))
                }
                HStack(spacing: 8) {
                    ForEach(["cafe", "food", "bar", "shop"], id: \.self) { c in
                        let on = c == cat
                        Button { cat = c } label: {
                            VStack(spacing: 7) {
                                Image(systemName: Rome.symbol(c)).font(Theme.ui(20, .semibold)).frame(height: 24)
                                Text(Rome.title(c)).font(Theme.ui(style: .footnote, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .foregroundStyle(on ? .white : Theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 76)
                            .background(on ? Theme.bar : Theme.surface, in: .rect(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? .clear : Theme.line2, lineWidth: 1))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                AuthField(title: L("Назва").s, placeholder: Self.example(cat), text: $name, submit: .done)
                VStack(alignment: .leading, spacing: 8) {
                    Text(Tx("Ціни", "Prices", "Цены")).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.muted)
                    PriceSwitch(price: $price)
                }
                if let e = screen.error { Text(e).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.alert) }
            }
            .padding(.horizontal, Theme.gutter).padding(.top, 30).padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .safeAreaInset(edge: .bottom) {
            Button("\(Tx("Відкрити", "Open", "Открыть")) · \(Format.short(licence))") { Task { await open() } }
                .buttonStyle(InkButton()).disabled(clean.count < 2 || clean.count > 40 || screen.busy)
                .padding(.horizontal, Theme.gutter).padding(.vertical, 12).background(Theme.bg)
        }
        .lupoReceipt(slip) { dismiss() }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: cat)
        .task { scene = try? await MKLookAroundSceneRequest(coordinate: site.at).scene }
    }

    private func open() async {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        var made: API.CityShop?
        guard await screen.run({ made = try await model.api.openShop(site: site, name: clean, cat: cat, price: price) }) else { return }
        withAnimation(.smooth(duration: 0.3)) {
            slip = Slip(title: clean, sub: "\(Rome.title(cat)) · \(site.rione)", symbol: "storefront.fill", sign: "−", amount: licence,
                        status: Tx("Відкрито", "Open", "Открыто"),
                        lines: [Slip.when(.now), .init(title: Tx("Ліцензія", "Licence", "Лицензия"), value: Format.short(licence)),
                                .init(title: Tx("Ціни", "Prices", "Цены"), value: ShopPrice.title(price))])
        }
        await done(made)
    }

    private static func example(_ c: String) -> String {
        switch c {
        case "food": "Trattoria da Lupo"
        case "bar": "Bar Lupo"
        case "shop": "Bottega Lupo"
        default: "Caffè Lupo"
        }
    }
}

private struct PriceSwitch: View {
    @Binding var price: String
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ShopPrice.all, id: \.self) { p in
                let on = p == price
                Button { withAnimation(.snappy(duration: 0.25)) { price = p } } label: {
                    Text(ShopPrice.title(p)).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(on ? Theme.onInk : Theme.ink)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background { if on { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.ink).matchedGeometryEffect(id: "p", in: ns) } }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .background(Theme.frost, in: .rect(cornerRadius: 10, style: .continuous))
        .sensoryFeedback(.selection, trigger: price)
    }
}

struct RomaMyShop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var shop: API.CityShop
    let changed: (API.CityShop?) async -> Void
    @State private var venue: API.CityVenue?
    @State private var price = "fair"
    @State private var screen = Screen()
    @State private var slip: Slip?
    @State private var closing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    SlipBadge(symbol: Rome.symbol(shop.cat), size: 54)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(shop.name).font(Theme.ui(22, .bold)).tracking(-0.3).lineLimit(2)
                        Text("\(Rome.title(shop.cat)) · \(shop.rione)").font(Theme.ui(style: .subheadline)).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                    Menu {
                        Button(Tx("Закрити заклад", "Close the place", "Закрыть заведение"), systemImage: "xmark.circle", role: .destructive) { closing = true }
                    } label: { RoundGlyph(symbol: "ellipsis") }
                }
                .padding(.bottom, 4)
                HeroPanel(olive: true) {
                    HeroCaption(Tx("Каса", "Till", "Касса"))
                    BigAmount(value: shop.till, size: 42).padding(.top, 4)
                    Rectangle().fill(.white.opacity(0.16)).frame(height: 1).padding(.vertical, 14)
                    HStack(spacing: 0) {
                        Stat(value: Format.amount(shop.payable ?? 0), label: Tx("Можна забрати", "Ready to pay out", "Можно забрать"))
                        Stat(value: Format.amount(shop.paidTotal ?? 0), label: Tx("Уже виплачено", "Paid out", "Уже выплачено"))
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(Tx("Ціни", "Prices", "Цены")).font(Theme.ui(17, .bold))
                    PriceSwitch(price: $price).disabled(screen.busy)
                }
                .padding(16).glass(12)
                if let v = venue {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(Tx("Сьогодні", "Today", "Сегодня")).font(Theme.ui(17, .bold))
                            Spacer()
                            if v.rank > 0 { Text(L("№ \(v.rank) з \(v.of)").s).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.accentText) }
                        }
                        HStack(spacing: 0) {
                            Stat(value: Format.amount(v.rev), label: Tx("Виторг", "Takings", "Выручка"))
                            Stat(value: "\(v.n)", label: Tx("Оплат", "Payments", "Оплат"))
                            Stat(value: v.n > 0 ? Format.amount((v.rev / Double(v.n)).rounded()) : "0", label: Tx("Середній чек", "Average", "Средний чек"))
                        }
                        RomaHours(hours: v.hours)
                    }
                    .padding(16).glass(12)
                }
                if let e = screen.error { Text(e).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.alert) }
            }
            .padding(.horizontal, Theme.gutter).padding(.top, 28).padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .safeAreaInset(edge: .bottom) {
            Button((shop.payable ?? 0) > 0 ? "\(Tx("Забрати на рахунок", "Move to the account", "Забрать на счёт")) · \(Format.short(shop.payable ?? 0))" : Tx("Забрати на рахунок", "Move to the account", "Забрать на счёт")) { Task { await payout() } }
                .buttonStyle(InkButton()).disabled((shop.payable ?? 0) <= 0 || screen.busy)
                .padding(.horizontal, Theme.gutter).padding(.vertical, 12).background(Theme.bg)
        }
        .lupoReceipt(slip) { dismiss() }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .task {
            price = shop.price
            if let s = try? await model.api.myShop() { shop = s; await changed(s) }
            venue = try? await model.api.cityVenue(shop.id)
        }
        .onChange(of: price) { _, p in
            guard p != shop.price else { return }
            Task {
                var s: API.CityShop?
                if await screen.run({ s = try await model.api.priceShop(p) }), let s { shop = s; await changed(s) } else { price = shop.price }
            }
        }
        .confirmationDialog(L("Закрити «\(shop.name)»?").s, isPresented: $closing, titleVisibility: .visible) {
            Button(Tx("Закрити заклад", "Close the place", "Закрыть заведение"), role: .destructive) { Task { await close() } }
        }
    }

    private func payout() async {
        var got = 0.0
        var next: API.CityShop?
        guard await screen.run({ (got, next) = try await model.api.payoutShop() }) else { return }
        withAnimation(.smooth(duration: 0.3)) { slip = Self.credited(shop, got) }
        if let next { shop = next }
        await changed(next ?? shop)
    }

    private func close() async {
        var got = 0.0
        guard await screen.run({ got = try await model.api.closeShop() }) else { return }
        await changed(nil)
        if got > 0 { withAnimation(.smooth(duration: 0.3)) { slip = Self.credited(shop, got) } } else { dismiss() }
    }

    private static func credited(_ s: API.CityShop, _ sum: Double) -> Slip {
        Slip(title: s.name, sub: Tx("Виторг", "Takings", "Выручка"), symbol: "storefront.fill", sign: "+", amount: sum,
             status: Tx("Зараховано", "Received", "Зачислено"), lines: [Slip.when(.now), .init(title: "Roma", value: s.rione)])
    }
}
