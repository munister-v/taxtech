import AppIntents
import SwiftUI
import WidgetKit

// Віджети: Roma Live (відкриті дані міста) і швидкі дії. Рахунку й балансу тут немає: на замкненому екрані їм не місце.

@main
struct TaxTechWidgets: WidgetBundle {
    var body: some Widget {
        RomaWidget()
        ActionsWidget()
        LockScan()
        ScanControl()
    }
}

private enum Ink {
    static let sky = Color(red: 0x12 / 255, green: 0x17 / 255, blue: 0x10 / 255)
    static let bar = Color(red: 0x2C / 255, green: 0x34 / 255, blue: 0x24 / 255)
    static let lime = Color(red: 0xC9 / 255, green: 0xDA / 255, blue: 0x4F / 255)
    static let dark = Color(red: 0x1B / 255, green: 0x20 / 255, blue: 0x12 / 255)
    static let paper = Color(red: 0xF4 / 255, green: 0xF3 / 255, blue: 0xEC / 255)
    static func ui(_ s: CGFloat, _ w: Font.Weight = .bold) -> Font { .custom("Nunito", size: s).weight(w) }
    static func mono(_ s: CGFloat) -> Font { .custom("Cousine-Bold", size: s) }
}

/// Віджет не бачить налаштувань застосунку, тож говорить мовою системи.
private func say(_ uk: String, _ en: String, _ it: String, _ de: String, _ ru: String) -> String {
    switch Locale.preferredLanguages.first?.prefix(2) {
    case "uk": uk
    case "it": it
    case "de": de
    case "ru": ru
    default: en
    }
}

private func whole(_ v: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.groupingSeparator = "\u{2009}"
    f.maximumFractionDigits = 0
    return f.string(from: v as NSNumber) ?? "0"
}

private func short(_ v: Double) -> String {
    switch v {
    case 1_000_000...: String(format: "%.1fM", locale: Locale(identifier: Locale.preferredLanguages.first ?? "en"), v / 1_000_000)
    case 100_000...: "\(Int(v / 1000))K"
    default: whole(v)
    }
}

// MARK: Roma Live

struct RomaNow: TimelineEntry, Sendable {
    let date: Date
    var total: Double?
    var count = 0
    var degrees: Int?
    var event: String?
}

struct RomaProvider: TimelineProvider {
    private static let sample = RomaNow(date: .now, total: 412_600, count: 3184, degrees: 14, event: "Mercato di Campo de' Fiori")

    func placeholder(in context: Context) -> RomaNow { Self.sample }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (RomaNow) -> Void) {
        if context.isPreview { completion(Self.sample); return }
        Task { completion(await Self.load()) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<RomaNow>) -> Void) {
        Task {
            let now = await Self.load()
            // місто живе цілий день; система сама вирішує, коли дозволити наступне оновлення
            completion(Timeline(entries: [now], policy: .after(.now.addingTimeInterval(now.total == nil ? 300 : 1200))))
        }
    }

    private struct Answer: Decodable {
        struct Live: Decodable {
            struct Stats: Decodable { let vol: Double; let n: Int }
            struct Weather: Decodable { let t: Double? }
            struct Event: Decodable { let name: String; let on: Bool }
            let stats: Stats
            let weather: Weather?
            let events: [Event]
        }
        let data: Live
    }

    private static func load() async -> RomaNow {
        guard let url = URL(string: "https://bank.munister.com.ua/api/city/live?since=999999999") else { return RomaNow(date: .now) }
        guard let (d, _) = try? await URLSession.shared.data(from: url), let a = try? JSONDecoder().decode(Answer.self, from: d) else { return RomaNow(date: .now) }
        return RomaNow(date: .now, total: a.data.stats.vol, count: a.data.stats.n, degrees: a.data.weather?.t.map { Int($0.rounded()) }, event: a.data.events.first(where: \.on)?.name)
    }
}

struct RomaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "roma", provider: RomaProvider()) { RomaFace(now: $0) }
            .configurationDisplayName("Roma Live")
            .description(say("Скільки витратив Рим сьогодні", "What Rome has spent today", "Quanto ha speso Roma oggi", "Was Rom heute ausgegeben hat", "Сколько потратил Рим сегодня"))
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
            .contentMarginsDisabled()
    }
}

private struct RomaFace: View {
    @Environment(\.widgetFamily) private var family
    let now: RomaNow

    var body: some View {
        Group {
            switch family {
            case .accessoryInline: Text("Roma \(now.total.map(short) ?? "–") TAX")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Label("Roma", systemImage: "building.columns.fill").font(.headline)
                    Text("\(now.total.map(whole) ?? "–") TAX").font(.system(.title3, design: .monospaced, weight: .bold)).minimumScaleFactor(0.6).lineLimit(1)
                    Text(say("\(now.count) оплат", "\(now.count) payments", "\(now.count) pagamenti", "\(now.count) Zahlungen", "\(now.count) оплат")).font(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default: city
            }
        }
        .containerBackground(for: .widget) { family == .systemSmall || family == .systemMedium ? Ink.sky : .clear }
        .widgetURL(URL(string: "taxtech://roma"))
    }

    private var city: some View {
        GeometryReader { g in
            let side = max(g.size.width, g.size.height) * (family == .systemSmall ? 1.5 : 1.02)
            ZStack(alignment: .topLeading) {
                if let u = Bundle.main.url(forResource: "rome-small", withExtension: "jpg"), let i = UIImage(contentsOfFile: u.path()) {
                    Image(uiImage: i).resizable().widgetAccentedRenderingMode(.desaturated).frame(width: side, height: side)
                        .position(x: g.size.width / 2, y: g.size.height * (family == .systemSmall ? 0.74 : 0.66))
                }
                LinearGradient(stops: [.init(color: Ink.sky, location: 0.12), .init(color: Ink.sky.opacity(0), location: 0.8)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Roma").font(Ink.ui(15))
                        Spacer()
                        if let d = now.degrees { Text("\(d)°").font(Ink.ui(15, .semibold)).foregroundStyle(.white.opacity(0.75)) }
                    }
                    // моноширинний пробіл завширшки з цифру: групи стоять окремо, з вузьким проміжком
                    HStack(spacing: 7) {
                        ForEach(Array((now.total.map(family == .systemSmall ? short : whole) ?? "–").split(separator: "\u{2009}").enumerated()), id: \.offset) { _, g in Text(g) }
                    }
                    .font(Ink.mono(family == .systemSmall ? 30 : 38)).tracking(-1)
                    .foregroundStyle(Ink.lime).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 2).widgetAccentable()
                    Text(say("\(whole(Double(now.count))) оплат", "\(whole(Double(now.count))) payments", "\(whole(Double(now.count))) pagamenti", "\(whole(Double(now.count))) Zahlungen", "\(whole(Double(now.count))) оплат"))
                        .font(Ink.ui(13, .semibold)).foregroundStyle(.white.opacity(0.8))
                    Spacer(minLength: 0)
                    if family == .systemMedium, let e = now.event {
                        Text(e).font(Ink.ui(13)).lineLimit(1).padding(.horizontal, 9).padding(.vertical, 4).background(Ink.sky.opacity(0.8), in: .rect(cornerRadius: 8))
                    }
                }
                .foregroundStyle(.white)
                .padding(15)
            }
        }
    }
}

// MARK: Швидкі дії

struct Still: TimelineEntry, Sendable { let date: Date }

struct StillProvider: TimelineProvider {
    func placeholder(in context: Context) -> Still { Still(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping @Sendable (Still) -> Void) { completion(Still(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Still>) -> Void) { completion(Timeline(entries: [Still(date: .now)], policy: .never)) }
}

struct ActionsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "actions", provider: StillProvider()) { _ in ActionsFace() }
            .configurationDisplayName("TaxTech")
            .description(say("Сканувати, переказати, отримати", "Scan, send, get paid", "Scansiona, invia, ricevi", "Scannen, senden, empfangen", "Сканировать, перевести, получить"))
            .supportedFamilies([.systemSmall, .systemMedium])
            .contentMarginsDisabled()
    }
}

private struct ActionsFace: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading) {
                    Image(systemName: "qrcode.viewfinder").font(.system(size: 54, weight: .medium)).widgetAccentable()
                    Spacer()
                    Text(scan).font(Ink.ui(18)).lineLimit(2)
                }
                .foregroundStyle(Ink.dark)
                .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .widgetURL(URL(string: "taxtech://scan"))
            } else {
                HStack(spacing: 8) {
                    tile("scan", "qrcode.viewfinder", scan, lime: true)
                    tile("transfer", "arrow.right", say("Переказ", "Send", "Invia", "Senden", "Перевод"))
                    tile("receive", "qrcode", say("Отримати", "Get paid", "Ricevi", "Empfangen", "Получить"))
                    tile("month", "calendar", say("Місяць", "Month", "Mese", "Monat", "Месяц"))
                }
                .padding(12)
            }
        }
        .containerBackground(for: .widget) { family == .systemSmall ? Ink.lime : Ink.sky }
    }

    private var scan: String { say("Сканувати QR", "Scan QR", "Scansiona QR", "QR scannen", "Сканировать QR") }

    private func tile(_ to: String, _ symbol: String, _ title: String, lime: Bool = false) -> some View {
        Link(destination: URL(string: "taxtech://\(to)")!) {
            VStack(alignment: .leading) {
                Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).widgetAccentable(lime)
                Spacer()
                Text(title).font(Ink.ui(13)).lineLimit(2).minimumScaleFactor(0.8)
            }
            .foregroundStyle(lime ? Ink.dark : .white)
            .padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(lime ? Ink.lime : Ink.bar, in: .rect(cornerRadius: 12, style: .continuous))
        }
    }
}

// MARK: Екран блокування й Центр керування

struct LockScan: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "lockscan", provider: StillProvider()) { _ in
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "qrcode.viewfinder").font(.system(size: 26, weight: .semibold))
            }
            .containerBackground(.clear, for: .widget)
            .widgetURL(URL(string: "taxtech://scan"))
        }
        .configurationDisplayName(say("Сканувати QR", "Scan QR", "Scansiona QR", "QR scannen", "Сканировать QR"))
        .supportedFamilies([.accessoryCircular])
    }
}

struct ScanControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "scancontrol") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "taxtech://scan")!)) { Label("TaxTech QR", systemImage: "qrcode.viewfinder") }
        }
        .displayName("TaxTech QR")
    }
}
