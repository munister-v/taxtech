import CoreLocation
import SwiftUI

// Паспорт Рима: двадцять один історичний район. Плитка стає лаймовою, коли в районі заплачено.

enum Rioni {
    /// Офіційні номери. San Saba (XXI) закладів на карті не має.
    static let all: [(no: String, name: String)] = [
        ("I", "Monti"), ("II", "Trevi"), ("III", "Colonna"), ("IV", "Campo Marzio"), ("V", "Ponte"), ("VI", "Parione"), ("VII", "Regola"),
        ("VIII", "Sant'Eustachio"), ("IX", "Pigna"), ("X", "Campitelli"), ("XI", "Sant'Angelo"), ("XII", "Ripa"), ("XIII", "Trastevere"),
        ("XIV", "Borgo"), ("XV", "Esquilino"), ("XVI", "Ludovisi"), ("XVII", "Sallustiano"), ("XVIII", "Castro Pretorio"), ("XIX", "Celio"),
        ("XX", "Testaccio"), ("XXII", "Prati"),
    ]

    private static func key(_ account: String) -> String { "roma.paid." + account }

    /// Заклади, де платили з цього телефона.
    static func log(_ account: String) -> [Int] { UserDefaults.standard.array(forKey: key(account)) as? [Int] ?? [] }
    static func add(_ id: Int, _ account: String) { UserDefaults.standard.set(log(account) + [id], forKey: key(account)) }

    /// Плюс історія операцій: назва закладу впізнається, якщо така на карті одна.
    static func paid(_ places: [Rome.Place], _ history: [API.Transaction], _ account: String) -> [Int: Int] {
        var out: [Int: Int] = [:]
        for id in log(account) { out[id, default: 0] += 1 }
        let byName = Dictionary(grouping: places, by: \.name)
        var seen: [String: Int] = [:]
        for t in history where !t.isIncome {
            guard let d = t.description, let r = d.range(of: "Roma · ") else { continue }
            seen[String(d[r.upperBound...]), default: 0] += 1
        }
        for (name, n) in seen { if let p = byName[name], p.count == 1, out[p[0].id] == nil { out[p[0].id] = n } }
        return out
    }
}

struct RomaPassport: View {
    @Environment(\.dismiss) private var dismiss
    let places: [Rome.Place]
    let paid: [Int: Int]
    let go: (CLLocationCoordinate2D) -> Void
    @State private var on = false

    private var counts: [String: Int] {
        var c: [String: Int] = [:]
        for (id, n) in paid where places.indices.contains(id) { c[places[id].rione, default: 0] += n }
        return c
    }

    var body: some View {
        let c = counts, done = Rioni.all.filter { c[$0.name] != nil }.count
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(done)").font(Theme.mono(64)).tracking(-2)
                        Text("/ \(Rioni.all.count)").font(Theme.mono(28)).foregroundStyle(Theme.muted)
                    }
                    .padding(.leading, 4)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(Array(Rioni.all.enumerated()), id: \.element.name) { i, r in tile(r, c[r.name] ?? 0, i) }
                    }
                }
                .padding(Theme.gutter).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .navigationTitle(Tx("Паспорт", "Passport", "Паспорт"))
            .navigationBarTitleDisplayMode(.inline)
            .closable()
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .onAppear { on = true }
    }

    private func tile(_ r: (no: String, name: String), _ n: Int, _ i: Int) -> some View {
        Button { if let at = Self.centre(places.filter { $0.rione == r.name }) { go(at) } } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(r.no).font(Theme.ui(30, .bold)).tracking(-0.8).foregroundStyle(n > 0 ? Theme.onAccent : Theme.ink.opacity(0.28))
                Spacer(minLength: 0)
                Text(r.name).font(Theme.ui(style: .footnote, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(n > 0 ? Theme.onAccent : Theme.muted)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).frame(height: 104)
            .background(n > 0 ? Theme.accent : Theme.surface, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(n > 0 ? .clear : Theme.line2, lineWidth: 0.9))
            .overlay(alignment: .topTrailing) { if n > 0 { Text("\(n)").font(Theme.mono(15, .bold)).foregroundStyle(Theme.onAccent).padding(12) } }
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .scaleEffect(n > 0 && !on ? 0.7 : 1)
        .animation(.spring(response: 0.45, dampingFraction: 0.6).delay(0.1 + Double(i) * 0.03), value: on)
        .accessibilityLabel("\(r.name), \(n)")
    }

    private static func centre(_ p: [Rome.Place]) -> CLLocationCoordinate2D? {
        guard !p.isEmpty else { return nil }
        // медіана, а не середнє: кілька далеких закладів не відводять камеру від району
        let x = p.map(\.x).sorted()[p.count / 2], y = p.map(\.y).sorted()[p.count / 2]
        return Rome.point(x, y)
    }
}
