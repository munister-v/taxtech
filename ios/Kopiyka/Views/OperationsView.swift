import Charts
import SwiftUI

/// Операції: пошук, фільтр і сортування, витрати за період, на що йдуть гроші, спостереження, історія по днях.
struct OperationsView: View {
    @Environment(AppModel.self) private var model
    @State private var filter = API.HistoryFilter()
    @State private var items: [API.Transaction] = []
    @State private var summary: API.Analytics?
    @State private var insights: [API.Insight] = []
    @State private var sort = Sort.newest
    @State private var period = Period.month
    @State private var selected: API.Transaction?
    @State private var loaded = false
    /// Історія не приїхала: це не «операцій немає».
    @State private var failed = false
    @State private var attempt = 0
    @State private var topUp = false
    @State private var recent = RecentSearches.all
    @FocusState private var searchFocus: Bool
    /// Стовпчик під пальцем: його день і сума стають у заголовок.
    @State private var picked: Date?
    /// Стовпчики виростають і бублик розкривається, коли екран показано.
    @State private var grown = false
    @State private var slice: Double?

    enum Sort: String, CaseIterable { case newest = "Нові", oldest = "Старі", amount = "Сума"
        var label: String { Translator.text(rawValue, []) } }

    enum Period: String, CaseIterable {
        case week = "Тиж", month = "Міс", year = "Рік"
        var label: String { Translator.text(rawValue, []) }
        var title: String { switch self { case .week: L("тиждень").s; case .month: L("місяць").s; case .year: L("рік").s } }
        var start: Date {
            let cal = Calendar.current
            switch self {
            case .week: return cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: .now)) ?? .now
            case .month: return cal.dateInterval(of: .month, for: .now)?.start ?? .now
            case .year: return cal.dateInterval(of: .year, for: .now)?.start ?? .now
            }
        }
        var unit: Calendar.Component { self == .year ? .month : .day }
    }

    private var sorted: [API.Transaction] {
        switch sort {
        case .newest: items.sorted { $0.date > $1.date }
        case .oldest: items.sorted { $0.date < $1.date }
        case .amount: items.sorted { $0.amount > $1.amount }
        }
    }

    private var days: [(day: Date, items: [API.Transaction])] {
        Dictionary(grouping: sorted) { Calendar.current.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value) }
            .sorted { sort == .oldest ? $0.day < $1.day : $0.day > $1.day }
    }

    private var showsSpending: Bool { filter.search.isEmpty && filter.direction != "in" && !spent.isEmpty }
    private var received: Double { items.filter { $0.isIncome && $0.date >= period.start }.reduce(0) { $0 + $1.amount } }
    private var spent: [API.Transaction] { items.filter { $0.isSpent && $0.date >= period.start } }

    var body: some View {
        NavigationStack {
            ScrollView {
                // лінива колонка: з історії на сотні операцій малюється лише те, що на екрані
                LazyVStack(alignment: .leading, spacing: 24) {
                    search
                    TextTabs(items: [(String?.none, L("Усі").s), (String?.some("in"), L("Надходження").s), (String?.some("out"), L("Витрати").s)],
                             selection: $filter.direction)
                    // надходження й витрати окремими плитками - лише коли немає великої панелі витрат, що показує обидва
                    if filter.search.isEmpty && !items.isEmpty && !showsSpending { flow }
                    // без витрат за період велика порожня панель нічого не каже
                    if showsSpending { spending }
                    if filter.search.isEmpty, let summary { byType(summary) }
                    if filter.search.isEmpty && !insights.isEmpty && model.expert { insightList }
                    history
                    if filter.search.isEmpty {
                        Surface {
                            VStack(spacing: 0) {
                                LearnLink(.ledger)
                                Rule().padding(.vertical, 6)
                                LearnLink(.merkle)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 8)
                        }
                        .expertOnly()
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 32)
            }
            .scrollsToTopOnRetap(.operations)
            .scrimOnScroll()
            .scrollDismissesKeyboard(.interactively)
            .sensoryFeedback(.selection, trigger: period)
            .auroraBackground(warm: Theme.amber, cool: Theme.auraBronze)
            .toolbar(.hidden, for: .navigationBar)
            .task(id: "\(filter.search)|\(filter.direction ?? "")|\(attempt)") {
                if !loaded, let hit = model.api.cached("transactions/history", as: [API.Transaction].self) {
                    items = hit
                    loaded = true
                }
                // пауза потрібна лише пошуку: перше завантаження й перемикання вкладок не чекають
                if !filter.search.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
                guard !Task.isCancelled else { return }
                if let fresh = try? await model.api.history(filter) { items = fresh; failed = false } else {
                    guard !Task.isCancelled else { return }
                    failed = true
                }
                loaded = true
            }
            .task {
                async let s = model.api.analytics()
                async let i = model.api.insights()
                summary = try? await s
                insights = (try? await i) ?? []
            }
            .refreshable {
                if let fresh = try? await model.api.history(filter) { items = fresh; failed = false }
                if let s = try? await model.api.analytics() { summary = s }
            }
            .onChange(of: model.syncTick) { _, _ in
                Task { if let fresh = try? await model.api.history(filter) { items = fresh; failed = false; loaded = true } }
            }
            .sheet(item: $selected) { tx in TransactionDetailView(tx: tx) }
            #if DEBUG
            // KOPIYKA_TX=0 відкриває чек першої операції й кладе його картинку в Documents
            .onChange(of: items.count) {
                guard let n = ProcessInfo.processInfo.environment["KOPIYKA_TX"].flatMap(Int.init), sorted.indices.contains(n), selected == nil else { return }
                let tx = sorted[n]
                selected = tx
                Task {
                    let doc = try? await model.api.receiptDocument(tx.id)
                    try? SlipPicture(slip: Slip(tx: tx, doc: doc, checking: false)).png().write(to: .documentsDirectory.appending(path: "slip.png"))
                }
            }
            #endif
        }
    }

    /// Дії екрана стоять в одному рядку з пошуком; поки шукають, поле забирає всю ширину.
    private var headerActions: some View {
            HStack(spacing: 8) {
                NavigationLink { StatementsView() } label: { RoundGlyph(symbol: "doc.text") }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Виписки").s)
                NavigationLink { DocumentsView() } label: { RoundGlyph(symbol: "qrcode") }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Мої документи").s)
                NavigationLink { AnalyticsView() } label: { RoundGlyph(symbol: "chart.bar") }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Аналітика").s)
            }
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                searchField
                if !searchFocus && filter.search.isEmpty { headerActions.transition(.opacity) }
            }
            .padding(.top, 6)
            if searchFocus, filter.search.isEmpty, !recent.isEmpty { recentChips }
        }
        .animation(.snappy, value: searchFocus)
    }

    /// Недавні запити: торкнутися - підставити, хрестик - стерти всі.
    private var recentChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(recent, id: \.self) { q in
                    Button { filter.search = q } label: {
                        Label(q, systemImage: "clock.arrow.circlepath")
                            .font(Theme.ui(style: .footnote, .medium))
                            .padding(.horizontal, 12).frame(height: 32)
                            .glassCapsule().foregroundStyle(Theme.ink)
                    }
                    .buttonStyle(PressScale())
                }
                Button { RecentSearches.clear(); recent = [] } label: {
                    Image(systemName: "xmark").font(Theme.ui(style: .caption1, .bold))
                        .frame(width: 32, height: 32).glassCircle().foregroundStyle(.secondary)
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(L("Очистити").s)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(searchFocus ? Theme.accentText : Theme.muted)
            TextField(Tx("Пошук", "Search", "Поиск"), text: $filter.search)
                .font(Theme.ui(style: .body))
                .accessibilityLabel(L("Пошук транзакцій…").s)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocus)
                .onSubmit { recent = RecentSearches.add(filter.search) }
            if !filter.search.isEmpty {
                Button { filter.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(Theme.surface, in: .rect(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(searchFocus ? Theme.accentText : Theme.line2, lineWidth: 1))
        .animation(.easeOut(duration: 0.2), value: searchFocus)
    }

    /// Надійшло і витрачено за обраний період: дві рівні плитки над графіком.
    private var flow: some View {
        let inRange = items.filter { $0.date >= period.start }
        let income = inRange.filter(\.isIncome).reduce(0) { $0 + $1.amount }
        let outgo = inRange.filter { !$0.isIncome }.reduce(0) { $0 + $1.amount }
        return HStack(spacing: 12) {
            flowTile(L("Надійшло").s, symbol: "arrow.down.left", value: income, tint: Theme.income)
            flowTile(L("Витрачено").s, symbol: "arrow.up.right", value: outgo, tint: Theme.expense)
        }
    }

    private func flowTile(_ title: String, symbol: String, value: Double, tint: Color) -> some View {
        Surface {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: symbol).font(Theme.ui(style: .caption1, .bold)).foregroundStyle(tint)
                    Text(title).font(Theme.ui(style: .footnote, .medium)).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text(period.title).font(Theme.ui(style: .caption2, .semibold)).foregroundStyle(.tertiary)
                }
                Text(OverviewView.compactCents(value))
                    .font(Theme.ui(22, .semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: value))
            }
            .padding(14)
        }
        .animation(.snappy, value: period)
    }

    // MARK: Витрати за період

    private var spending: some View {
        let byBucket = Dictionary(grouping: spent) { Calendar.current.dateInterval(of: period.unit, for: $0.date)?.start ?? $0.date }
            .map { (day: $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.day < $1.day }
        let hit = picked.flatMap { p in byBucket.first { Calendar.current.isDate($0.day, equalTo: p, toGranularity: period.unit) } }
        return HeroPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    HeroCaption(hit.map { $0.day.formatted(period == .year ? .dateTime.month(.wide).locale(Lang.current.locale)
                                                                          : .dateTime.day().month(.wide).locale(Lang.current.locale)) }
                                ?? L("Витрати за \(period.title)").s)
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(Period.allCases, id: \.self) { p in
                            Button(p.label) { period = p }
                                .font(Theme.ui(style: .caption1, .semibold))
                                .frame(width: 42, height: 26)
                                .background(period == p ? Theme.accent : .clear, in: .rect(cornerRadius: 7, style: .continuous))
                                .foregroundStyle(period == p ? AnyShapeStyle(Theme.onAccent) : AnyShapeStyle(Theme.muted))
                        }
                    }
                    .buttonStyle(.plain)
                }
                BigAmount(value: hit?.sum ?? spent.reduce(0) { $0 + $1.amount }, size: 38)
                    .animation(.snappy(duration: 0.2), value: hit?.day)
                if byBucket.isEmpty {
                    Text(L("Витрат за цей час немає").s).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                } else {
                    Chart(byBucket, id: \.day) { b in
                        BarMark(x: .value(L("Коли").s, b.day, unit: period.unit), y: .value(L("Сума").s, grown ? b.sum : 0))
                            .foregroundStyle(b.day == (hit?.day ?? byBucket.last?.day)
                                ? AnyShapeStyle(Theme.accent)
                                : AnyShapeStyle(Theme.column))
                            .opacity(hit == nil || hit?.day == b.day ? 1 : 0.35)
                            .cornerRadius(5)
                    }
                    .chartYScale(domain: 0...max(byBucket.map(\.sum).max() ?? 1, 1))
                    .chartXSelection(value: $picked)
                    .sensoryFeedback(.selection, trigger: hit?.day)
                    .onAppear { withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .spring(response: 0.7, dampingFraction: 0.74).delay(0.1)) { grown = true } }
                    .chartYAxis(.hidden)
                    // шкала від початку періоду до сьогодні: один день не розтягується на всю картку
                    .chartXScale(domain: min(period.start, byBucket.first?.day ?? period.start)...Date.now.addingTimeInterval(period == .year ? 86400 * 20 : 86400),
                                 range: .plotDimension(padding: 14))
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) {
                            AxisValueLabel(format: period == .year
                                ? .dateTime.month(.abbreviated).locale(Lang.current.locale)
                                : .dateTime.day().month(.twoDigits).locale(Lang.current.locale)).font(Theme.ui(11, .medium))
                        }
                    }
                    .frame(height: 130)
                }
                if filter.direction == nil {
                    Rule()
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.left").font(Theme.ui(style: .caption1, .bold)).foregroundStyle(Theme.income)
                        Text(L("Надійшло").s).font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(Theme.muted)
                        Spacer(minLength: 8)
                        Text("+" + OverviewView.compactCents(received))
                            .font(Theme.ui(18, .semibold)).monospacedDigit().foregroundStyle(Theme.income)
                            .contentTransition(.numericText(value: received))
                    }
                    .animation(.snappy, value: period)
                }
            }
        }
    }

    /// Палітра видів витрат: перший - фірмовий жовтий, далі спокійні, але розрізнені кольори.
    static let palette: [Color] = [Theme.column, Theme.accent, Theme.info, Theme.expense, Theme.violet,
                                   Color(red: 0.49, green: 0.78, blue: 0.75), Color(red: 0.85, green: 0.66, blue: 0.77), Color(white: 0.58)]

    @ViewBuilder private func byType(_ s: API.Analytics) -> some View {
        let out = s.byType.filter { $0.direction == "out" && $0.total > 0 && !Spend.own.contains($0.txType) }.sorted { $0.total > $1.total }
        let total = max(out.reduce(0) { $0 + $1.total }, 1)
        let hit = slice.flatMap { v -> Int? in
            var sum = 0.0
            return out.firstIndex { sum += $0.total; return v <= sum }
        }
        if !out.isEmpty { VStack(alignment: .leading, spacing: 12) {
            BlockTitle(L("Витрати за видами").s)
            Surface {
                HStack(alignment: .center, spacing: 18) {
                    Chart(Array(out.enumerated()), id: \.element.id) { i, t in
                        SectorMark(angle: .value(L("Сума").s, t.total), innerRadius: .ratio(hit == i ? 0.60 : 0.66),
                                   outerRadius: .ratio(hit == i ? 1 : 0.94), angularInset: 2)
                            .cornerRadius(4)
                            .opacity(hit == nil || hit == i ? 1 : 0.4)
                            .foregroundStyle(Self.palette[i % Self.palette.count])
                    }
                    .chartBackground { _ in
                        VStack(spacing: 0) {
                            Text(hit.map { "\(Int((out[$0].total / total * 100).rounded()))%" } ?? "\(out.count)")
                                .font(Theme.mono(style: .title2, .bold)).monospacedDigit().contentTransition(.numericText())
                            if hit == nil { Text(L("видів").s).font(Theme.ui(style: .caption2)).foregroundStyle(.secondary) }
                        }
                    }
                    .chartAngleSelection(value: $slice)
                    .sensoryFeedback(.selection, trigger: hit)
                    .animation(.snappy(duration: 0.22), value: hit)
                    .frame(width: 128, height: 128)
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(Array(out.prefix(6).enumerated()), id: \.element.id) { i, t in
                            HStack(spacing: 8) {
                                Circle().fill(Self.palette[i % Self.palette.count]).frame(width: 9, height: 9).scaleEffect(hit == i ? 1.5 : 1)
                                Text(BankText.type(t.txType)).font(Theme.ui(style: .subheadline)).lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(Int((t.total / total * 100).rounded()))%")
                                    .font(Theme.ui(style: .subheadline, .semibold)).monospacedDigit()
                            }
                        }
                    }
                }
                .padding(16)
            }
        } }
    }

    private var insightList: some View {
        VStack(alignment: .leading, spacing: 12) {
            BlockTitle(L("Аналітика").s)
            Surface {
                ForEach(Array(insights.enumerated()), id: \.offset) { i, ins in
                    if i > 0 { Rule() }
                    HStack(alignment: .top, spacing: 12) {
                        let marks = ["flame", "calendar", "sum", "leaf", "sparkles"]
                        let tints: [Color] = [Theme.expense, Theme.info, Theme.violet, Theme.income, Theme.accent]
                        GuillocheBadge(symbol: marks[i % marks.count], tint: tints[i % tints.count], size: 36)
                        Text(Translator.server(ins.text)).font(Theme.ui(style: .subheadline)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(16)
                }
            }
        }
    }

    // MARK: Історія

    @ViewBuilder private var history: some View {
        if !loaded {
            Surface { ForEach(0..<6, id: \.self) { _ in SkeletonRow() } }
        } else if items.isEmpty, failed {
            BrandEmpty(title: Tx("Історія не завантажилась", "History didn't load", "История не загрузилась"), action: L("Повторити").s) {
                loaded = false; attempt += 1
            }
        } else if items.isEmpty {
            if filter.search.isEmpty && filter.direction == nil {
                BrandEmpty(title: L("Операцій ще немає").s, detail: L("Поповніть рахунок, і тут з'являться покупки, перекази та графіки").s,
                           action: L("Поповнити рахунок").s) { topUp = true }
                    .sheet(isPresented: $topUp) { TopUpView { items = (try? await model.api.history(filter)) ?? []; summary = try? await model.api.analytics() } }
            } else {
                BrandEmpty(title: L("Нічого не знайдено").s, detail: L("Спробуйте інше слово або змініть фільтр").s,
                           action: Tx("Скинути пошук", "Clear search", "Сбросить поиск")) {
                    withAnimation(.snappy) { filter.search = ""; filter.direction = nil }
                }
            }
        } else {
            HStack(alignment: .firstTextBaseline) {
                Text(L("Історія").s).font(Theme.ui(style: .title3, .bold))
                let net = items.reduce(0) { $0 + ($1.isIncome ? $1.amount : -$1.amount) }
                Text("\(items.count)").foregroundStyle(.secondary).monospacedDigit()
                Text((net >= 0 ? "+" : "−") + OverviewView.compactCents(abs(net)))
                    .font(Theme.ui(style: .footnote, .semibold)).monospacedDigit()
                    .foregroundStyle(net >= 0 ? Theme.income : Theme.expense)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background((net >= 0 ? Theme.income : Theme.expense).opacity(0.14), in: .rect(cornerRadius: 10, style: .continuous))
                Spacer()
                if let csv = StatementCSV.file(for: items) {
                    ShareLink(item: csv) {
                        Image(systemName: "square.and.arrow.up").font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(Theme.ink)
                    }
                    .accessibilityLabel(Tx("Виписка CSV", "Statement CSV", "Выписка CSV"))
                }
                Menu {
                    Picker(L("Сортування").s, selection: $sort) {
                        ForEach(Sort.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                } label: {
                    Label(sort.label, systemImage: "arrow.up.arrow.down")
                        .font(Theme.ui(style: .subheadline, .medium)).foregroundStyle(Theme.ink)
                }
            }
            .padding(.top, 4)
        }
        if sort == .amount {
            Surface {
                ForEach(Array(sorted.enumerated()), id: \.element.id) { i, tx in
                    if i > 0 { Rule() }
                    row(tx)
                }
            }
        } else {
            ForEach(days, id: \.day) { day in
                VStack(alignment: .leading, spacing: 8) {
                    let net = day.items.reduce(0) { $0 + ($1.isIncome ? $1.amount : -$1.amount) }
                    DayRibbon(title: BankText.dayTitle(day.day),
                              trailing: (net >= 0 ? "+" : "−") + OverviewView.compactCents(abs(net)),
                              positive: net >= 0)
                    Surface {
                        ForEach(Array(day.items.enumerated()), id: \.element.id) { i, tx in
                            if i > 0 { Rule() }
                            row(tx)
                        }
                    }
                }
            }
        }
    }

    private func row(_ tx: API.Transaction) -> some View {
        Button { selected = tx } label: { ActivityRow(tx: tx).contentShape(.rect) }
            .buttonStyle(RowPress())
            .contextMenu {
                Button(L("Скопіювати суму").s, systemImage: "doc.on.doc") { model.copy(Format.amount(tx.amount)) }
                if let r = tx.relatedAccount {
                    Button(L("Скопіювати отримувача").s, systemImage: "person.crop.circle") { model.copy(BankText.recipient(r)) }
                    Button(L("Усі операції з ним").s, systemImage: "magnifyingglass") {
                        withAnimation(.snappy) { filter.search = r }
                    }
                }
            }
    }
}
