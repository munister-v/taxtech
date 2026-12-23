import SwiftUI

// MARK: Єдине сховище документів

extension API {
    /// Квитанція чи виписка в реєстрі документів. Код і QR відкривають публічну перевірку.
    struct DocumentRecord: Decodable, Sendable, Identifiable, Hashable {
        let id: Int
        let kind: String
        let ref: String
        let code: String
        let title: String
        let amount: Double?
        let direction: String?
        let createdAt: String
        let verifyUrl: String
        let meta: Meta
        let signature: Signature?

        struct Signature: Decodable, Sendable, Hashable {
            let signer: String
            let algorithm: String
            let serial: String
            let signedAt: String
        }

        struct Meta: Decodable, Sendable, Hashable {
            let fromDate: String?
            let toDate: String?
            let period: String?
            let reportType: String?
            let count: Int?
            let totalIn: Double?
            let totalOut: Double?
            /// Валюта довідки про рахунок.
            let currency: String?
        }

        var isReceipt: Bool { kind == "receipt" }
        var isCertificate: Bool { kind == "certificate" }
        var url: URL? { URL(string: verifyUrl) }
        /// Сторінка перевірки мовою застосунку; поширюється й друкується звичайне посилання без мови.
        var openUrl: URL? { URL(string: verifyUrl + (verifyUrl.contains("?") ? "&" : "?") + "lang=\(Lang.current.rawValue)") }
        /// Час у UTC без зони, як і в операціях.
        var date: Date {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "yyyy-MM-dd HH:mm:ss"
            return f.date(from: String(createdAt.prefix(19))) ?? .distantPast
        }

        /// Шлях, з якого сервер збирає PDF цього документа.
        var pdfPath: String {
            if isReceipt { return "transactions/\(ref)/receipt" }
            if isCertificate { return "fx/certificates/\(code).pdf" }
            var q = ["report_type=\(meta.reportType ?? "detailed")"]
            if let f = meta.fromDate, !f.isEmpty { q.append("from_date=\(f)") }
            if let t = meta.toDate, !t.isEmpty { q.append("to_date=\(t)") }
            return "transactions/statement?" + q.joined(separator: "&")
        }

        var fileName: String { isCertificate ? "\(code).pdf" : isReceipt ? L("Квитанція \(code).pdf").s : L("Виписка \(code).pdf").s }
    }

    func documents(kind: String? = nil) async throws -> [DocumentRecord] {
        let q = kind.map { "?kind=\($0)" } ?? ""
        let w: Wrapped<[DocumentRecord]> = try await send(request("documents" + q, method: "GET"))
        return w.data
    }

    /// Код квитанції операції: сервер видає його при першому зверненні й далі повертає той самий.
    func receiptDocument(_ txId: Int) async throws -> DocumentRecord {
        let w: Wrapped<DocumentRecord> = try await send(request("documents/receipt/\(txId)", method: "GET"))
        return w.data
    }
}

// MARK: Список документів

struct DocumentsView: View {
    @Environment(AppModel.self) private var model
    @State private var all: [API.DocumentRecord] = []
    @State private var loaded = false
    @State private var kind: Kind = .all
    @State private var selected: API.DocumentRecord?
    @State private var failed = false

    enum Kind: Hashable { case all, receipt, statement }

    private var rows: [API.DocumentRecord] {
        switch kind {
        case .all: all
        case .receipt: all.filter { $0.kind == "receipt" }
        case .statement: all.filter { $0.kind == "statement" }
        }
    }

    private var groups: [(day: Date, items: [API.DocumentRecord])] {
        let cal = Calendar.current
        return Dictionary(grouping: rows) { cal.startOfDay(for: $0.date) }
            .map { (day: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HeroPanel {
                    HStack(alignment: .top, spacing: 12) {
                        count(L("Квитанції").s, all.filter { $0.isReceipt }.count)
                        count(L("Виписки").s, all.filter { !$0.isReceipt }.count)
                        count(L("Усього").s, all.count)
                    }
                    Rule().padding(.horizontal, -16).padding(.top, 14)
                    Text(L("Кожен документ має власний код і QR. Перевірити його можна в інтернеті: сторінка звіряє запис із реєстром операцій.").s)
                        .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).padding(.top, 6).expertOnly()
                }

                SegmentBar(items: [(Kind.all, L("Усі").s), (.receipt, L("Квитанції").s), (.statement, L("Виписки").s)], selection: $kind)

                if loaded && rows.isEmpty {
                    Surface {
                        VStack(spacing: 8) {
                            Image(systemName: "doc.viewfinder").font(Theme.ui(34)).foregroundStyle(Theme.tint)
                            Text(failed ? L("Не вдалося завантажити документи").s : L("Документів поки немає").s)
                                .font(Theme.ui(style: .headline))
                            Text(L("Відкрийте операцію й натисніть «Переглянути квитанцію», або сформуйте виписку: вони з'являться тут.").s)
                                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center).expertOnly()
                        }
                        .frame(maxWidth: .infinity).padding(24)
                    }
                }

                ForEach(groups, id: \.day) { g in
                    DayRibbon(title: BankText.dayTitle(g.day), trailing: "\(g.items.count)")
                    Surface {
                        ForEach(Array(g.items.enumerated()), id: \.element.id) { i, d in
                            if i > 0 { Rule() }
                            Button { selected = d } label: { DocumentRow(doc: d) }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(Theme.gutter)
        }
        .screenBackground(.hatch)
        .navigationTitle(L("Мої документи").s)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $selected) { DocumentDetailView(doc: $0) }
    }

    private func load() async {
        do { all = try await model.api.documents(); failed = false } catch { failed = true }
        loaded = true
    }

    private func count(_ title: String, _ n: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(n)").font(Theme.ui(30, .semibold)).monospacedDigit()
            Text(title).font(Theme.ui(style: .caption1)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct DocumentRow: View {
    let doc: API.DocumentRecord

    var body: some View {
        HStack(spacing: 14) {
            GuillocheBadge(symbol: doc.isCertificate ? "building.columns.fill" : doc.isReceipt ? "checkmark.seal.fill" : "doc.text.fill",
                           tint: doc.isReceipt ? Theme.income : Theme.accent, size: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(TransactionRow.clean(doc.title)).font(Theme.ui(style: .body, .medium)).lineLimit(2).minimumScaleFactor(0.85)
                Text(doc.code).font(Theme.mono(12)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 3) {
                if let a = doc.amount {
                    Text((doc.direction == "in" ? "+" : doc.direction == "out" ? "−" : "") + Format.money(a).replacingOccurrences(of: "TAX", with: doc.meta.currency ?? "TAX"))
                        .font(Theme.ui(style: .callout, .semibold)).monospacedDigit()
                        .lineLimit(1).fixedSize()
                        .foregroundStyle(doc.direction == "in" ? Theme.accentText : Theme.ink)
                }
                Image(systemName: "qrcode").font(Theme.ui(style: .footnote)).foregroundStyle(Theme.tint)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .contentShape(.rect)
    }
}

// MARK: Документ

struct DocumentDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let doc: API.DocumentRecord
    @State private var screen = Screen()
    @State private var preview: URL?

    var body: some View {
        SlipScreen(slip: Slip(doc: doc), close: { dismiss() }) {
            HStack(alignment: .top, spacing: 8) {
                SlipShare(slip: Slip(doc: doc))
                Button {
                    Task { await screen.run { preview = try await model.api.document(doc.pdfPath, name: doc.fileName) } }
                } label: { NightAction(title: "PDF", symbol: "doc.richtext", busy: screen.busy) }
                    .disabled(screen.busy)
                if let url = doc.openUrl {
                    Link(destination: url) { NightAction(title: Tx("Перевірити", "Verify", "Проверить"), symbol: "checkmark.shield") }
                }
                Button { model.copy(doc.code) } label: { NightAction(title: Tx("Код", "Code", "Код"), symbol: "doc.on.doc") }
            }
            .buttonStyle(PressScale())
            if let e = screen.error { Text(e).font(Theme.ui(style: .footnote)).foregroundStyle(.white.opacity(0.75)) }
            Surface { LearnLink(.seal).padding(.horizontal, 16).padding(.vertical, 6) }.expertOnly()
        }
        .quickLookPreview($preview)
    }
}
