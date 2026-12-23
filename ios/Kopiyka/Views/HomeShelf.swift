import SwiftUI

/// Полиця на головній: Рим, місяць, витрати, люди, конвертер, решта, гардероб, гра, календар, отримати. На кожній картці один малюнок і назва.
struct HomeShelf: View {
    @Environment(AppModel.self) private var model
    /// Витрати по днях місяця - малюнок картки «Мій місяць».
    let days: [Double]
    /// Нерозгорнутий подарунок: стоїть перед усіма.
    var gift: API.Transaction?
    @State private var unwrapping: API.Transaction?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                if let gift { waiting(gift) }
                tile(.roma, Tx("Рим", "Rome", "Рим"), Theme.sky, .white) { RomaArt() }
                tile(.month, Tx("Мій місяць", "My month", "Мой месяц"), Theme.accent, Theme.onAccent) { MonthArt(days: days) }
                if YearDigest.season { tile(.year, Tx("Мій рік", "My year", "Мой год"), Theme.bar, .white) { YearArt() } }
                tile(.gift, Tx("Подарунок", "Gift", "Подарок"), GiftPaper.lime.ground, Theme.onAccent) { ParcelArt() }
                tile(.spend, Tx("Витрати", "Spending", "Траты"), Theme.surface, Theme.ink) { BlocksArt() }
                tile(.people, Tx("Люди", "People", "Люди"), Theme.bar, .white) { TalkArt() }
                tile(.converter, Tx("Конвертер", "Converter", "Конвертер"), Theme.surface, Theme.ink) { LensArt() }
                tile(.change, Tx("Решта", "Spare change", "Сдача"), Theme.bar, .white) { CoinsArt() }
                tile(.wardrobe, Tx("Гардероб", "Wardrobe", "Гардероб"), WardrobeView.ground, Theme.ink) { LupoArtTile() }
                tile(.rain, Tx("Дощ із монет", "Coin rain", "Дождь из монет"), Theme.sky, .white) { RainArt() }
                tile(.upcoming, Tx("Календар", "Calendar", "Календарь"), Theme.surface, Theme.ink) { DayArt() }
                tile(.receive, Tx("Отримати", "Get paid", "Получить"), Theme.surface, Theme.ink) { QRArt() }
            }
            .padding(.horizontal, Theme.gutter)
        }
        .scrollClipDisabled()
        .fullScreenCover(item: $unwrapping) { GiftOpenView(tx: $0) }
        #if DEBUG
        .onChange(of: gift?.id, initial: true) { _, _ in if ProcessInfo.processInfo.environment["KOPIYKA_GIFT"] != nil, let gift { unwrapping = gift } }
        #endif
    }

    private func waiting(_ tx: API.Transaction) -> some View {
        let paper = Gift(tx)?.paper ?? .lime
        return Button { unwrapping = tx } label: {
            ZStack(alignment: .topLeading) {
                paper.ground
                GiftBox(paper: paper, alive: true).frame(width: 112, height: 112).padding(.bottom, 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                Text(Tx("Вам подарунок", "A gift for you", "Вам подарок")).font(Theme.ui(16, .bold)).tracking(-0.2).foregroundStyle(paper.night ? .white : Theme.onAccent)
                    .padding(.horizontal, 13).padding(.top, 12)
            }
            .frame(width: 142, height: 152)
            .clipShape(.rect(cornerRadius: 12, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(Tx("Вам подарунок", "A gift for you", "Вам подарок"))
    }

    private func tile<A: View>(_ r: AppRoute, _ title: String, _ fill: Color, _ ink: Color, @ViewBuilder _ art: () -> A) -> some View {
        Button { model.route = r } label: {
            ZStack(alignment: .topLeading) {
                fill
                art().frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(title).font(Theme.ui(16, .bold)).tracking(-0.2).foregroundStyle(ink).lineLimit(2).multilineTextAlignment(.leading)
                    .padding(.horizontal, 13).padding(.top, 12)
            }
            .frame(width: 122, height: 152)
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(fill == Theme.surface ? Theme.line2 : Theme.duskLine, lineWidth: 0.9))
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(title)
    }
}

private struct ParcelArt: View {
    var body: some View {
        GiftBox(paper: Calendar.current.component(.month, from: .now) == 12 ? .pine : .lime).frame(width: 108, height: 108)
            .padding(.bottom, 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

private struct RomaArt: View {
    var body: some View {
        GeometryReader { g in
            RomeNight(still: true).frame(width: 260, height: 260).position(x: g.size.width / 2, y: g.size.height * 0.62)
            LinearGradient(stops: [.init(color: Theme.sky, location: 0.05), .init(color: Theme.sky.opacity(0), location: 0.45)], startPoint: .top, endPoint: .bottom)
            ForEach(Array([(0.24, 0.72), (0.62, 0.62), (0.80, 0.84)].enumerated()), id: \.offset) { i, p in
                Circle().fill(Theme.accent).frame(width: i == 1 ? 11 : 7, height: i == 1 ? 11 : 7)
                    .overlay(Circle().stroke(Theme.accent.opacity(0.5), lineWidth: 1.5).scaleEffect(2.2))
                    .position(x: g.size.width * p.0, y: g.size.height * p.1)
            }
        }
    }
}

private struct MonthArt: View {
    let days: [Double]
    var body: some View {
        // останні дванадцять днів; порожній місяць малює рівну сходинку
        let d = Array(days.suffix(12)), top = max(d.max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(d.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2).fill(Theme.onAccent.opacity(d[i] == top ? 1 : 0.5)).frame(height: 5 + 74 * d[i] / top)
            }
        }
        .padding(.horizontal, 13).padding(.bottom, 14).frame(maxHeight: .infinity, alignment: .bottom)
    }
}

/// Рік двома рядками.
private struct YearArt: View {
    var body: some View {
        let y = YearDigest.title
        VStack(alignment: .leading, spacing: -14) { Text(y.prefix(2)); Text(y.suffix(2)) }
            .font(Theme.ui(62, .bold)).tracking(-3).monospacedDigit().foregroundStyle(Theme.accent)
            .padding(.horizontal, 11).padding(.bottom, 2).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}

/// Плитки витрат.
private struct BlocksArt: View {
    var body: some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.accent).frame(width: 52)
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.bar).frame(height: 46)
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.moss)
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.pale)
                }
            }
        }
        .frame(height: 86).padding(.horizontal, 13).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 14)
    }
}

/// Монети падають на нічний Рим.
private struct RainArt: View {
    var body: some View {
        GeometryReader { g in
            RomeNight(still: true).frame(width: 230, height: 230).position(x: g.size.width / 2, y: g.size.height * 0.86)
            ForEach(Array([(0.20, 0.50, 1.0, 26.0), (0.52, 0.66, 0.42, 32.0), (0.80, 0.47, 0.78, 24.0), (0.78, 0.80, 0.25, 30.0), (0.26, 0.85, 0.7, 30.0)].enumerated()), id: \.offset) { _, p in
                Circle().fill(Theme.accent).overlay(MarkView(height: p.3 * 0.44, color: Theme.onAccent.opacity(0.8)))
                    .frame(width: p.3, height: p.3).scaleEffect(x: p.2).position(x: g.size.width * p.0, y: g.size.height * p.1)
            }
        }
    }
}

private struct CoinsArt: View {
    var body: some View {
        GeometryReader { g in
            ForEach(Array([(0.20, 0.86), (0.56, 0.90), (0.88, 0.84), (0.38, 0.66), (0.74, 0.64)].enumerated()), id: \.offset) { i, p in
                Circle().fill(Theme.accent)
                    .overlay(MarkView(height: 17, color: Theme.onAccent.opacity(0.8)))
                    .overlay(Circle().strokeBorder(Theme.onAccent.opacity(0.35), lineWidth: 1))
                    .frame(width: 44, height: 44).rotationEffect(.degrees(Double(i * 37 % 60) - 30))
                    .position(x: g.size.width * p.0, y: g.size.height * p.1)
            }
        }
    }
}

/// Дві репліки грошима.
private struct TalkArt: View {
    var body: some View {
        VStack(spacing: 7) {
            say("+120", Theme.surface, Theme.ink, .leading)
            say("45", Theme.accent, Theme.onAccent, .trailing)
        }
        .padding(.horizontal, 11).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 14)
    }

    private func say(_ t: String, _ fill: Color, _ ink: Color, _ side: HorizontalAlignment) -> some View {
        let own = side == .trailing
        return Text(verbatim: t).font(Theme.mono(21, .bold)).tracking(-0.8).foregroundStyle(ink).padding(.horizontal, 11).padding(.vertical, 7)
            .background(fill, in: .rect(topLeadingRadius: 12, bottomLeadingRadius: own ? 12 : 3, bottomTrailingRadius: own ? 3 : 12, topTrailingRadius: 12, style: .continuous))
            .frame(maxWidth: .infinity, alignment: own ? .trailing : .leading)
    }
}

/// Ціна в кутиках видошукача, поверх неї лаймова мітка.
private struct LensArt: View {
    var body: some View {
        ZStack {
            Corners().stroke(Theme.ink, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)).frame(width: 84, height: 66)
            Text(verbatim: "€12").font(Theme.mono(21, .bold)).tracking(-0.8).foregroundStyle(Theme.ink.opacity(0.28)).offset(y: -13)
            Text(verbatim: "543").font(Theme.mono(23, .bold)).tracking(-0.8).foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 9).padding(.vertical, 3).background(Theme.accent, in: .rect(cornerRadius: 7, style: .continuous)).offset(y: 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 20)
    }

    private struct Corners: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            for (x, y, dx, dy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0), (r.maxX, r.maxY, -1.0, -1.0), (r.minX, r.maxY, 1.0, -1.0)] {
                p.move(to: CGPoint(x: x, y: y + dy * 16))
                p.addQuadCurve(to: CGPoint(x: x + dx * 16, y: y), control: CGPoint(x: x, y: y))
            }
            return p
        }
    }
}

/// Лупо у своєму сьогоднішньому.
private struct LupoArtTile: View {
    var body: some View {
        // ширший за картку: лежить поверх, розміру їй не додає
        Color.clear.overlay { LupoView(pose: .bust).frame(width: 150, height: 150).offset(x: 6, y: 40) }.allowsHitTesting(false)
    }
}

private struct DayArt: View {
    var body: some View {
        Text(Date.now.formatted(.dateTime.day())).font(Theme.ui(74, .bold)).tracking(-4).foregroundStyle(Theme.ink)
            .padding(.horizontal, 11).padding(.bottom, 0).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .monospacedDigit()
    }
}

private struct QRArt: View {
    var body: some View {
        Image(systemName: "qrcode").resizable().scaledToFit().foregroundStyle(Theme.ink).frame(width: 78, height: 78)
            .padding(13).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}
