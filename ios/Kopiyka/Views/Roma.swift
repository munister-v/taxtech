import MapKit
import SwiftUI

// Рим на карті: нічне 3D-місто, у якому приймають TAX. Живі платежі спалахують над закладами, у кожному можна заплатити,
// а в порожній будівлі - відкрити свій заклад.

@MainActor @Observable
final class RomaModel {
    struct Flash: Identifiable, Equatable { let id: Int; let place: Rome.Place; let amount: Double
        static func == (a: Self, b: Self) -> Bool { a.id == b.id } }

    var places: [Rome.Place] = []
    var sites: [Rome.Site] = []
    var revenue: [Int: Double] = [:]
    var live: API.CityLive?
    var flashes: [Flash] = []
    var last: Flash?
    var shop: API.CityShop?
    var shops: [API.CityShop] = []
    /// Де вже платили і скільки разів: значки лаймові, райони в паспорті закриті.
    var paidHere: [Int: Int] = [:]
    var account = ""
    var pins: [Rome.Place] = []
    var spots: [Rome.Site] = []
    var cat: String?
    /// Камера зрушила: значки перераховують свої місця.
    var tick = 0
    private(set) var region: MKCoordinateRegion?
    private var queue: [Flash] = []
    private var lastId = 0
    private var beat = 0
    private var shownAt = Date.distantPast

    func open(_ api: API) async {
        let b = await Rome.book.value
        places = b.places
        sites = b.sites
        settle()
        async let r = api.cityRevenue()
        async let s = api.myShop()
        async let all = api.cityShops()
        if let v = try? await r { revenue = v; settle() }
        shop = try? await s
        shops = (try? await all) ?? []
        account = api.cached("accounts/main", as: API.Account.self)?.accountNumber ?? ""
        paidHere = Rioni.paid(places, (try? await api.history()) ?? api.cached("transactions/history") ?? [], account)
        settle()
    }

    func place(_ id: Int) -> Rome.Place? {
        if places.indices.contains(id) { return places[id] }
        return shops.first { $0.id == id }.map(Self.place)
    }

    static func place(_ s: API.CityShop) -> Rome.Place { .init(id: s.id, x: s.x, y: s.y, cat: s.cat, rione: s.rione, name: s.name) }

    func moved(_ r: MKCoordinateRegion) { region = r; settle() }

    /// Найпомітніші заклади в кадрі, рознесені так, щоб значки не налазили один на одного.
    func settle() {
        guard let r = region else { return }
        let dx = r.span.longitudeDelta, dy = r.span.latitudeDelta
        func inside(_ p: CLLocationCoordinate2D) -> Bool {
            abs(p.longitude - r.center.longitude) < dx * 0.5 && abs(p.latitude - r.center.latitude) < dy * 0.5
        }
        func far(_ p: CLLocationCoordinate2D, _ q: CLLocationCoordinate2D) -> Bool {
            hypot((p.longitude - q.longitude) / dx * 6.2, (p.latitude - q.latitude) / dy * 9) > 1
        }
        var out: [Rome.Place] = []
        for p in places.filter({ (cat == nil || $0.cat == cat) && inside($0.at) })
            .sorted(by: { (paidHere[$0.id] != nil ? 1e9 : revenue[$0.id] ?? 0) > (paidHere[$1.id] != nil ? 1e9 : revenue[$1.id] ?? 0) }) {
            guard out.count < 30 else { break }
            if out.allSatisfy({ far($0.at, p.at) }) { out.append(p) }
        }
        pins = out
        var free: [Rome.Site] = []
        for s in sites where inside(s.at) {
            guard free.count < 26 else { break }
            if free.allSatisfy({ far($0.at, s.at) }) { free.append(s) }
        }
        spots = free
    }

    /// Нові платежі раз на чотири секунди; на карту вони лягають поступово, а не всі разом.
    func listen(_ api: API) async {
        while !Task.isCancelled {
            if let l = try? await api.cityLive(since: lastId) {
                live = l
                lastId = max(lastId, l.lastId)
                queue = l.payments.filter(\.ok).suffix(60).compactMap { p in place(p.v).map { Flash(id: p.id, place: $0, amount: p.a) } }
                    .filter { cat == nil || $0.place.cat == cat }
                for p in l.payments where p.ok { revenue[p.v, default: 0] += p.a }
            }
            beat += 1
            if beat % 5 == 0, shop != nil, let s = try? await api.myShop() { shop = s }
            for _ in 0..<8 {
                try? await Task.sleep(for: .milliseconds(500))
                if Task.isCancelled { return }
                strike()
            }
        }
    }

    private func strike() {
        if flashes.count > 4 { flashes.removeFirst() }
        guard !queue.isEmpty else { return }
        let r = region
        let i = queue.firstIndex { f in
            guard let r else { return true }
            return abs(f.place.at.longitude - r.center.longitude) < r.span.longitudeDelta * 0.42
                && abs(f.place.at.latitude - r.center.latitude) < r.span.latitudeDelta * 0.42
        }
        let f = queue.remove(at: i ?? 0)
        if Date.now.timeIntervalSince(shownAt) > 1.7 { last = f; shownAt = .now }
        if i != nil { flashes.append(f) }
    }
}

struct RomaView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    var done: () async -> Void = {}

    @State private var city = RomaModel()
    @State private var camera = MapCameraPosition.camera(RomaView.view(Rome.point(30, -60), 1500, 0))
    @State private var chosen: Rome.Place?
    @State private var claiming = false
    @State private var site: Rome.Site?
    @State private var myShop = false
    @State private var search = false
    @State private var passport = false

    static func view(_ at: CLLocationCoordinate2D, _ distance: Double, _ heading: Double = 18) -> MapCamera {
        MapCamera(centerCoordinate: at, distance: distance, heading: heading, pitch: 58)
    }

    var body: some View {
        map
            .ignoresSafeArea()
            .overlay(alignment: .top) { header }
            .overlay(alignment: .bottom) { if claiming { claimBar } else { panel } }
            .background(Theme.sky)
            .preferredColorScheme(.dark)
            .task {
                await city.open(model.api)
                if let id = model.romaPlace, let p = city.place(id) { model.romaPlace = nil; fly(p.at, 520); open(p) }
            }
            .task { await city.listen(model.api) }
            .sheet(item: $chosen) { p in
                RomaPlaceSheet(place: p, revenue: city.revenue[p.id] ?? 0, mine: p.id == city.shop?.id) {
                    Rioni.add(p.id, city.account)
                    city.paidHere[p.id, default: 0] += 1; city.settle()
                    await done()
                }
                .preferredColorScheme(.light)
            }
            .sheet(item: $site) { s in
                RomaOpenShop(site: s) { shop in
                    city.shop = shop
                    if let shop { city.shops.append(shop) }
                    claiming = false
                    await done()
                }
                .preferredColorScheme(.light)
            }
            .sheet(isPresented: $myShop) {
                if let s = city.shop {
                    RomaMyShop(shop: s) { city.shop = $0; await done() }.preferredColorScheme(.light)
                }
            }
            .sheet(isPresented: $passport) {
                RomaPassport(places: city.places, paid: city.paidHere) { at in passport = false; fly(at, 1300) }.preferredColorScheme(.light)
            }
            .sheet(isPresented: $search) {
                RomaSearch(places: city.places) { p in search = false; fly(p.at, 520); open(p) } landmark: { l in search = false; fly(l, 900) }
                    .preferredColorScheme(.light)
            }
            .sensoryFeedback(.selection, trigger: city.cat)
            #if DEBUG
            .task {
                let env = ProcessInfo.processInfo.environment
                guard let n = env["KOPIYKA_ROMA"], n != "1" else { return }
                try? await Task.sleep(for: .seconds(2))
                if n == "search" { search = true } else if n == "pass" { passport = true } else if n == "claim" { claiming = true } else if let i = Int(n), let p = city.place(i) { fly(p.at, 520); open(p) }
            }
            #endif
    }

    private func open(_ p: Rome.Place) {
        Task { try? await Task.sleep(for: .milliseconds(450)); chosen = p }
    }

    private func fly(_ to: CLLocationCoordinate2D, _ distance: Double) {
        withAnimation(reduce ? nil : .easeInOut(duration: 1.6)) { camera = .camera(Self.view(to, distance)) }
    }

    // MARK: Карта

    /// Карта окремо, значки окремо: місто тоноване в ніч, а лайм на ньому лишається лаймом.
    private var map: some View {
        MapReader { proxy in
            Map(position: $camera, bounds: MapCameraBounds(centerCoordinateBounds: MKCoordinateRegion(center: Rome.point(400, -400), latitudinalMeters: 6500, longitudinalMeters: 7500),
                                                           minimumDistance: 220, maximumDistance: 7000)) {}
                .mapStyle(.imagery(elevation: .realistic))
                .mapControls {}
                .environment(\.colorScheme, .dark)
                .onMapCameraChange(frequency: .continuous) { _ in city.tick &+= 1 }
                .onMapCameraChange(frequency: .onEnd) { city.moved($0.region) }
                .modifier(NightGrade())
                .overlay { RomaPins(city: city, proxy: proxy, claiming: claiming, place: { chosen = $0 }, site: { site = $0 }, mine: { myShop = true }) }
        }
    }

    // MARK: Шапка

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                glyph("xmark", L("Закрити").s) { dismiss() }
                Spacer()
                glyph("magnifyingglass", L("Пошук").s) { search = true }
                    .overlay(alignment: .bottom) {
                        // під пошуком - паспорт районів: скільки вже закрито
                        glyph("text.book.closed", Tx("Паспорт", "Passport", "Паспорт")) { passport = true }.offset(y: 54)
                    }
            }
            .overlay {
                VStack(spacing: 0) {
                    Text("Roma").font(Theme.ui(19, .bold))
                    if let l = city.live {
                        HStack(spacing: 6) {
                            Text(l.rome).monospacedDigit()
                            if let t = l.weather?.t { Text("·"); Image(systemName: Self.sky(l.weather)); Text("\(Int(t.rounded()))°") }
                        }
                        .font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
            if let s = city.live?.stats {
                VStack(spacing: 0) {
                    Text(Digits.tight(Format.amount(s.vol), size: 34, tracking: -1)).font(Theme.mono(34))
                        .contentTransition(.numericText(value: s.vol)).animation(.smooth, value: s.vol)
                    Text(L("TAX сьогодні · \(Format.amount(Double(s.n))) оплат").s)
                        .font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(.white.opacity(0.75))
                }
                .padding(.top, 10)
                .transition(.opacity)
                .accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
        .background(alignment: .top) {
            LinearGradient(stops: [.init(color: Theme.sky, location: 0), .init(color: Theme.sky.opacity(0.96), location: 0.66), .init(color: Theme.sky.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top).allowsHitTesting(false)
        }
        .animation(.smooth, value: city.live == nil)
    }

    private static func sky(_ w: API.CityLive.Weather?) -> String {
        if w?.rain == true { return "cloud.rain.fill" }
        return (w?.code ?? 0) >= 3 ? "cloud.fill" : (w?.code ?? 0) >= 1 ? "cloud.moon.fill" : "moon.stars.fill"
    }

    private func glyph(_ symbol: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Image(systemName: symbol).font(Theme.ui(17, .semibold)).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Theme.night.opacity(0.85), in: .rect(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 0.8))
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
    }

    // MARK: Нижня панель

    private var panel: some View {
        VStack(spacing: 12) {
            // остання оплата: рядок вкочується знизу, сусідніх рядків не видно
            ZStack {
                if let f = city.last {
                    HStack(spacing: 10) {
                        Image(systemName: Rome.symbol(f.place.cat)).font(.system(size: 13, weight: .semibold)).frame(width: 22)
                        Text(f.place.name).font(Theme.ui(style: .subheadline, .semibold)).lineLimit(1)
                        Spacer(minLength: 8)
                        Text("+" + Format.amount(f.amount)).font(Theme.mono(15, .bold)).foregroundStyle(Theme.accent)
                    }
                    .frame(height: 24)
                    .id(f.id)
                    .transition(reduce ? .opacity : .asymmetric(insertion: .move(edge: .bottom), removal: .move(edge: .top)))
                }
            }
            .frame(height: 24).clipped()
            .padding(.horizontal, 16)
            .accessibilityHidden(true)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    chip(nil, L("Усі").s, "square.grid.2x2.fill")
                    ForEach(Rome.cats, id: \.self) { c in chip(c, Rome.title(c), Rome.symbol(c)) }
                }
                .padding(.horizontal, 14)
            }
            Button { if city.shop != nil { myShop = true } else { withAnimation(.smooth) { claiming = true }; fly(city.region?.center ?? Rome.point(30, -60), 1300) } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "storefront.fill").font(Theme.ui(17, .semibold))
                    Text(city.shop?.name ?? Tx("Відкрити свій заклад", "Open your own place", "Открыть своё заведение"))
                    if let s = city.shop { Spacer(); Text(Format.short(s.till)).font(Theme.mono(16, .bold)) }
                }
                .padding(.horizontal, city.shop == nil ? 0 : 16)
            }
            .buttonStyle(InkButton())
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 14)
        .foregroundStyle(.white)
        .background(Theme.night.opacity(0.94), in: .rect(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.8))
        .padding(.horizontal, 12)
        .animation(.smooth(duration: 0.35), value: city.last)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func chip(_ c: String?, _ title: String, _ symbol: String) -> some View {
        let on = city.cat == c
        return Button { city.cat = c; withAnimation(.smooth(duration: 0.25)) { city.settle() } } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                Text(title).font(Theme.ui(style: .subheadline, .semibold))
            }
            .foregroundStyle(on ? Theme.night : .white.opacity(0.85))
            .padding(.horizontal, 13).frame(height: 38)
            .background(on ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.10)), in: .rect(cornerRadius: 10, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var claimBar: some View {
        HStack {
            Text(Tx("Оберіть будівлю", "Choose a building", "Выберите здание")).font(Theme.ui(17, .bold))
            Spacer()
            Button(L("Скасувати").s) { withAnimation(.smooth) { claiming = false } }
                .font(Theme.ui(style: .body, .semibold)).foregroundStyle(Theme.accent).frame(minHeight: 44)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.vertical, 10)
        .background(Theme.night.opacity(0.94), in: .rect(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Денна зйомка міста стає ніччю в кольорі банку: сірий, контраст, темна олива. Під панеллю темніше, щоб читався підпис карти.
private struct NightGrade: ViewModifier {
    func body(content: Content) -> some View {
        content.grayscale(1).contrast(1.55).brightness(-0.13)
            .colorMultiply(Color(red: 0.43, green: 0.48, blue: 0.36))
    }
}

/// Значки над містом. Місця беруться з карти на кожен рух камери; дальні дрібніші, під шапку й панель не заходять.
private struct RomaPins: View {
    let city: RomaModel
    let proxy: MapProxy
    let claiming: Bool
    let place: (Rome.Place) -> Void
    let site: (Rome.Site) -> Void
    let mine: () -> Void

    private struct Spot { let at: CGPoint, scale: CGFloat, shown: Bool }

    var body: some View {
        GeometryReader { g in
            let _ = city.tick
            let size = g.size
            ZStack {
                if claiming {
                    ForEach(city.spots) { s in
                        if let p = spot(s.at, size), p.shown {
                            Button { site(s) } label: {
                                Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.onAccent)
                                    .frame(width: 34, height: 34).background(Theme.accent, in: .rect(cornerRadius: 10, style: .continuous))
                                    .padding(5).contentShape(.rect)
                            }
                            .buttonStyle(PressScale())
                            .accessibilityLabel("\(Tx("Вільна будівля", "Empty building", "Свободное здание")), \(s.rione)")
                            .scaleEffect(p.scale).position(p.at)
                        }
                    }
                } else {
                    let list = city.pins.compactMap { p in spot(p.at, size).map { (p, $0) } }.filter(\.1.shown)
                    let named = names(list, size)
                    ForEach(list, id: \.0.id) { p, s in pin(p, named.contains(p.id)).scaleEffect(s.scale).position(s.at) }
                    ForEach((city.live?.events ?? []).filter(\.on)) { e in
                        if let s = spot(Rome.point(e.x, e.y), size), s.shown {
                            Image(systemName: "sparkles").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.night)
                                .frame(width: 34, height: 34).background(.white, in: .circle)
                                .overlay(alignment: .top) { label(e.name).offset(y: 38) }
                                .scaleEffect(s.scale).position(s.at).allowsHitTesting(false)
                        }
                    }
                    ForEach(city.flashes) { f in
                        if let s = spot(f.place.at, size), s.shown { RomaFlash(amount: f.amount).position(s.at) }
                    }
                }
                if let m = city.shop, let s = spot(Rome.point(m.x, m.y), size), s.shown {
                    Button(action: mine) {
                        Image(systemName: "storefront.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.onAccent)
                            .frame(width: 44, height: 44).background(Theme.accent, in: .rect(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(PressScale())
                    .overlay(alignment: .top) { label(m.name).offset(y: 47) }
                    .accessibilityLabel(m.name)
                    .scaleEffect(s.scale).position(s.at)
                }
            }
        }
    }

    private func spot(_ c: CLLocationCoordinate2D, _ size: CGSize) -> Spot? {
        guard let p = proxy.convert(c, to: .local) else { return nil }
        return Spot(at: p, scale: min(max(0.62 + 0.55 * p.y / max(size.height, 1), 0.7), 1.1),
                    shown: p.x > 6 && p.x < size.width - 6 && p.y > 224 && p.y < size.height - 226)
    }

    /// Підписи - лише там, де вони не лягають на сусідів.
    private func names(_ list: [(Rome.Place, Spot)], _ size: CGSize) -> Set<Int> {
        var taken = list.map { CGRect(x: $0.1.at.x - 16, y: $0.1.at.y - 16, width: 32, height: 32) }
        var out: Set<Int> = []
        for (p, s) in list {
            let w = min(CGFloat(p.name.count) * 6.6 + 6, 124)
            let r = CGRect(x: s.at.x - w / 2, y: s.at.y + 18 * s.scale, width: w, height: 15)
            guard r.minX > 4, r.maxX < size.width - 4, !taken.contains(where: { $0.intersects(r) }) else { continue }
            taken.append(r)
            out.insert(p.id)
        }
        return out
    }

    private func label(_ s: String) -> some View {
        Text(s).font(Theme.ui(12, .bold)).foregroundStyle(.white).lineLimit(1).shadow(color: Theme.night, radius: 2).shadow(color: Theme.night, radius: 2)
            .frame(width: 124).accessibilityHidden(true)
    }

    private func pin(_ p: Rome.Place, _ named: Bool) -> some View {
        let paid = city.paidHere[p.id] != nil
        return Button { place(p) } label: {
            Image(systemName: Rome.symbol(p.cat)).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(paid ? Theme.onAccent : .white)
                .frame(width: 32, height: 32)
                .background(paid ? Theme.accent : Theme.bar, in: .circle)
                .overlay(Circle().strokeBorder(.white.opacity(paid ? 0 : 0.6), lineWidth: 1))
                .padding(6).contentShape(.circle)
        }
        .buttonStyle(PressScale())
        .overlay(alignment: .top) { if named { label(p.name).offset(y: 41) } }
        .accessibilityLabel("\(p.name), \(Rome.title(p.cat))")
    }
}

/// Платіж над закладом: кільце розходиться, сума спливає.
private struct RomaFlash: View {
    let amount: Double
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false
    @State private var gone = false

    var body: some View {
        ZStack {
            Circle().stroke(Theme.accent, lineWidth: 2).frame(width: 44, height: 44).scaleEffect(on ? 1 : 0.2).opacity(on ? 0 : 0.9)
            Circle().fill(Theme.accent).frame(width: 8, height: 8)
            Text("+" + Format.amount(amount)).font(Theme.mono(14, .bold)).foregroundStyle(Theme.accent)
                .shadow(color: Theme.night, radius: 3).fixedSize()
                .offset(y: on && !reduce ? -34 : -18)
        }
        .opacity(gone ? 0 : 1)
        .allowsHitTesting(false).accessibilityHidden(true)
        .onAppear {
            withAnimation(.easeOut(duration: 1.1)) { on = true }
            withAnimation(.easeIn(duration: 0.4).delay(1.7)) { gone = true }
        }
    }
}

// MARK: Заклад

struct RomaPlaceSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let place: Rome.Place
    var revenue: Double = 0
    var mine = false
    var paid: () async -> Void = {}

    @State private var order: [Int: Int] = [:]
    @State private var venue: API.CityVenue?
    @State private var scene: MKLookAroundScene?
    @State private var me: API.CityMe?
    @State private var challenge: API.Challenge?
    @State private var slip: Slip?
    @State private var error: String?
    @State private var busy = false

    private var menu: [(String, Double)] { Rome.menu(place.cat) }
    private var total: Double { order.reduce(0) { $0 + menu[$1.key].1 * Double($1.value) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 14) {
                    SlipBadge(symbol: Rome.symbol(place.cat), size: 54)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name).font(Theme.ui(22, .bold)).tracking(-0.3).lineLimit(2).minimumScaleFactor(0.8)
                        Text("\(Rome.title(place.cat)) · \(place.rione)").font(Theme.ui(style: .subheadline)).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                if let scene {
                    LookAroundPreview(initialScene: scene, allowsNavigation: true, showsRoadLabels: false)
                        .frame(height: 168).clipShape(.rect(cornerRadius: 12, style: .continuous))
                }
                if !mine { menuList }
                if let venue { today(venue) }
            }
            .padding(.horizontal, Theme.gutter).padding(.top, 26).padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.ink)
        .screenBackground()
        .safeAreaInset(edge: .bottom) { if !mine { payBar } }
        .lupoReceipt(slip) { dismiss() }
        .presentationDetents(slip == nil ? [.fraction(0.72), .large] : [.large])
        .presentationBackgroundInteraction(.disabled)
        .presentationDragIndicator(.visible)
        .task {
            async let v = model.api.cityVenue(place.id)
            async let m = model.api.cityMe()
            venue = try? await v
            me = try? await m
        }
        .task { scene = try? await MKLookAroundSceneRequest(coordinate: place.at).scene }
        .sheet(item: $challenge) { c in
            PaymentConfirmSheet(challengeId: c.challengeId, amount: total, recipient: "Roma · \(place.name)", demoOtp: c.demoOtp,
                                onToken: { t in challenge = nil; await pay(tds: t) }) { challenge = nil }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: total)
    }

    private var menuList: some View {
        VStack(spacing: 0) {
            ForEach(menu.indices, id: \.self) { i in
                if i > 0 { Rule() }
                let n = order[i] ?? 0
                HStack(spacing: 12) {
                    Text(menu[i].0).font(Theme.ui(style: .body, .semibold))
                    Spacer(minLength: 8)
                    Text(Format.amount(menu[i].1)).font(Theme.mono(16)).foregroundStyle(Theme.muted)
                    HStack(spacing: 0) {
                        if n > 0 {
                            step("minus", menu[i].0) { order[i] = n == 1 ? nil : n - 1 }
                            Text("\(n)").font(Theme.mono(17, .bold)).frame(minWidth: 20).contentTransition(.numericText())
                        }
                        step("plus", menu[i].0) { order[i] = min(n + 1, 9) }
                    }
                    .background(n > 0 ? Theme.accent.opacity(0.42) : Theme.frost, in: .rect(cornerRadius: 10, style: .continuous))
                }
                .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 8)
                .animation(.snappy(duration: 0.2), value: n)
            }
        }
        .glass(12)
    }

    private func step(_ symbol: String, _ name: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Image(systemName: symbol).font(.system(size: 14, weight: .bold)).frame(width: 44, height: 40).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(symbol == "plus" ? L("Додати").s : L("Прибрати").s)")
    }

    private func today(_ v: API.CityVenue) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(Tx("Сьогодні", "Today", "Сегодня")).font(Theme.ui(17, .bold))
                Spacer()
                if v.rank > 0 { Text(L("№ \(v.rank) з \(v.of)").s).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.accentText) }
            }
            HStack(spacing: 0) {
                Stat(value: Format.amount(v.rev), label: Tx("TAX у касі", "TAX in the till", "TAX в кассе"))
                Stat(value: "\(v.n)", label: Tx("Оплат", "Payments", "Оплат"))
                Stat(value: "\(Int((Double(v.mix["tou"] ?? 0) / Double(max(v.mix.values.reduce(0, +), 1)) * 100).rounded()))%", label: Tx("Туристів", "Tourists", "Туристов"))
            }
            RomaHours(hours: v.hours)
        }
        .padding(16)
        .glass(12)
    }

    private var payBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error { Text(error).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.alert).fixedSize(horizontal: false, vertical: true) }
            Button { Task { await start() } } label: {
                HStack(spacing: 8) {
                    if busy { ProgressView().tint(Theme.onAccent) }
                    Text(total > 0 ? "\(L("Оплатити").s) · \(Format.short(total))" : L("Оплатити").s).contentTransition(.numericText(value: total))
                }
                .animation(.snappy(duration: 0.2), value: total)
            }
            .buttonStyle(InkButton())
            .disabled(total <= 0 || busy)
        }
        .padding(.horizontal, Theme.gutter).padding(.vertical, 12)
        .background(Theme.bg)
    }

    private func start() async {
        if model.biometricsEnabled, Biometrics.kind != .none {
            guard await Biometrics.unlock(reason: "\(L("Підтвердити").s) · \(Format.short(total)) · \(place.name)") else { return }
        }
        await pay(tds: nil)
    }

    private func pay(tds: String?) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        error = nil
        do {
            let r = try await model.api.cityPay(venue: place.id, amount: total, cardId: me?.cardId, tds: tds)
            if r.outcome == "sca_required" || r.needs3Ds == true && tds == nil {
                challenge = try await model.api.challenge(amount: total, recipient: "Roma · \(place.name)")
                return
            }
            guard r.isApproved else { error = Translator.server(r.message); return }
            var lines = [Slip.when(.now)]
            let items = order.sorted { $0.key < $1.key }.map { "\(menu[$0.key].0)\($0.value > 1 ? " × \($0.value)" : "")" }.joined(separator: ", ")
            lines.append(.init(title: Tx("Замовлення", "Order", "Заказ"), value: items))
            if let c = me?.cardLast4 { lines.append(.init(title: Tx("З рахунку", "From", "Со счёта"), value: "•• \(c)")) }
            if let a = r.authCode { lines.append(.init(title: Tx("Код авторизації", "Auth code", "Код авторизации"), value: a)) }
            withAnimation(.smooth(duration: 0.3)) {
                slip = Slip(title: place.name, sub: "\(Rome.title(place.cat)) · \(place.rione)", symbol: Rome.symbol(place.cat), sign: "−", amount: total,
                            status: L("Оплачено").s, lines: lines, code: r.rrn)
            }
            await paid()
        } catch { self.error = error.localizedDescription }
    }
}

/// Виторг за годинами доби; поточна година Рима - лаймова.
struct RomaHours: View {
    let hours: [Double]
    private var now: Int { Calendar.current.dateComponents(in: TimeZone(identifier: "Europe/Rome") ?? .current, from: .now).hour ?? 0 }

    var body: some View {
        let top = max(hours.max() ?? 1, 1)
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(hours.indices, id: \.self) { h in
                    RoundedRectangle(cornerRadius: 2).fill(h == now ? Theme.accent : hours[h] > 0 ? Theme.bar : Theme.ink.opacity(0.1))
                        .frame(height: max(4, 64 * hours[h] / top)).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 66, alignment: .bottom)
            HStack { ForEach(["0", "6", "12", "18", "24"], id: \.self) { t in Text(t); if t != "24" { Spacer() } } }
                .font(Theme.mono(12)).foregroundStyle(Theme.muted)
        }
        .accessibilityHidden(true)
    }
}

// MARK: Пошук

private struct RomaSearch: View {
    @Environment(\.dismiss) private var dismiss
    let places: [Rome.Place]
    let pick: (Rome.Place) -> Void
    let landmark: (CLLocationCoordinate2D) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    private var hits: [Rome.Place] {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard q.count > 1 else { return [] }
        let all = places.filter { $0.name.localizedStandardContains(q) || $0.rione.localizedStandardContains(q) }
        return Array(all.sorted { a, b in a.name.lowercased().hasPrefix(q.lowercased()) && !b.name.lowercased().hasPrefix(q.lowercased()) }.prefix(40))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    if text.count < 2 {
                        ForEach(Rome.landmarks, id: \.name) { l in
                            Button { landmark(Rome.point(l.x, l.y)) } label: { row("mappin.and.ellipse", l.name, "") }.buttonStyle(RowPress())
                            Rule()
                        }
                    } else if hits.isEmpty {
                        Text(L("Нічого не знайдено").s).foregroundStyle(Theme.muted).padding(30)
                    } else {
                        ForEach(hits) { p in
                            Button { pick(p) } label: { row(Rome.symbol(p.cat), p.name, p.rione) }.buttonStyle(RowPress())
                            Rule()
                        }
                    }
                }
                .glass(12)
                .padding(Theme.gutter)
            }
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Tx("7 384 місця", "7,384 places", "7 384 места"))
            .navigationTitle(Tx("Рим", "Rome", "Рим"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрити").s) { dismiss() } } }
        }
    }

    private func row(_ symbol: String, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(Theme.ui(16, .semibold)).foregroundStyle(Theme.accentText).frame(width: 26)
            Text(title).font(Theme.ui(style: .body, .semibold)).lineLimit(1)
            Spacer(minLength: 8)
            Text(sub).font(Theme.ui(style: .subheadline)).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .padding(.horizontal, 16).padding(.vertical, 14).contentShape(.rect)
    }
}
