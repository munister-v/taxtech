import CoreImage.CIFilterBuiltins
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

// MARK: QR

enum QR {
    /// Чорно-білий QR із посиланням, масштабований цілими пікселями - без розмиття.
    static func image(_ text: String, scale: CGFloat = 10) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "Q"
        guard let out = f.outputImage?.transformed(by: .init(scaleX: scale, y: scale)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// QR на білій плитці з золотими кутами: так він читається в будь-якій темі.
struct QRPlate: View {
    let text: String
    var size: CGFloat = 168

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white)
            if let img = QR.image(text) {
                Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                    .padding(14)
            }
            QRCorners().stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .padding(5)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .accessibilityLabel(L("QR-код перевірки документа").s)
    }
}

private struct QRCorners: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let l: CGFloat = 16
        for (x, y, dx, dy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0),
                               (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0)] {
            p.move(to: CGPoint(x: x + dx * l, y: y)); p.addLine(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x, y: y + dy * l))
        }
        return p
    }
}

// MARK: Печатка перевірки

/// Блок «Перевірка документа»: QR, код, відкриття сторінки перевірки, поширення посилання.
struct VerifySeal: View {
    let doc: API.DocumentRecord
    @State private var copied = false

    var body: some View {
        VStack(spacing: 14) {
            if let sig = doc.signature { SignatureSeal(sig: sig) }
            QRPlate(text: doc.verifyUrl)
            VStack(spacing: 4) {
                Text(L("Код документа").s).font(Theme.ui(style: .caption1, .semibold)).foregroundStyle(.secondary)
                Text(doc.code)
                    .font(Theme.mono(style: .title3).weight(.bold)).tracking(1.2)
                    .textSelection(.enabled).minimumScaleFactor(0.7).lineLimit(1)
            }
            Text(L("Наведіть камеру на QR або введіть код на сторінці перевірки: вона звіряє документ із реєстром і не показує особистих даних.").s)
                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center).expertOnly()
            HStack(spacing: 10) {
                if let url = doc.url {
                    Link(destination: doc.openUrl ?? url) {
                        Label(L("Перевірити онлайн").s, systemImage: "checkmark.shield")
                            .font(Theme.ui(style: .subheadline, .semibold))
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .foregroundStyle(Theme.onAccent)
                            .background(Theme.accent, in: .rect(cornerRadius: 12, style: .continuous))
                    }
                    ShareLink(item: url, subject: Text(Translator.server(doc.title)), message: Text(L("Код \(doc.code)").s)) {
                        Image(systemName: "square.and.arrow.up").font(Theme.ui(style: .subheadline, .semibold))
                            .frame(width: 48).padding(.vertical, 12)
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Theme.accent.opacity(0.7), lineWidth: 1))
                    }
                    .foregroundStyle(Theme.ink)
                    .accessibilityLabel(L("Поділитися посиланням").s)
                }
            }
            Button(copied ? L("Код скопійовано").s : L("Скопіювати код").s) {
                UIPasteboard.general.string = doc.code
                copied = true
            }
            .font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Електронний підпис документа: печатка, серійний номер, алгоритм.
struct SignatureSeal: View {
    let sig: API.DocumentRecord.Signature

    var body: some View {
        HStack(spacing: 14) {
            GuillocheBadge(symbol: "signature", tint: Theme.auraGold, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Електронний підпис").s).font(Theme.ui(style: .caption1, .semibold)).foregroundStyle(.secondary)
                Text(sig.serial).font(Theme.mono(style: .subheadline).weight(.bold)).tracking(0.6)
                    .lineLimit(1).minimumScaleFactor(0.7).textSelection(.enabled)
                Text("\(sig.signer) · \(sig.algorithm)").font(Theme.ui(style: .caption2)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "checkmark.seal.fill").font(.title2).foregroundStyle(Theme.income)
        }
        .padding(14)
        .glass(18)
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
                Text(Translator.server(doc.title)).font(Theme.ui(style: .body, .medium)).lineLimit(2).minimumScaleFactor(0.85)
                Text(doc.code).font(Theme.mono(12)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 3) {
                if let a = doc.amount {
                    Text((doc.direction == "in" ? "+" : doc.direction == "out" ? "−" : "") + Format.money(a))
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
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    HeroPanel {
                        VStack(spacing: 8) {
                            GuillocheBadge(symbol: doc.isReceipt ? "checkmark.seal.fill" : "doc.text.fill",
                                           tint: doc.isReceipt ? Theme.income : Theme.accent, size: 72)
                            Text(Translator.server(doc.title)).font(Theme.ui(style: .subheadline)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            if let a = doc.amount {
                                Text((doc.direction == "in" ? "+" : "−") + Format.money(a))
                                    .font(Theme.ui(38, .bold)).monospacedDigit()
                                    .minimumScaleFactor(0.5).lineLimit(1)
                                    .foregroundStyle(doc.direction == "in" ? Theme.accentText : Theme.ink)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        Rule().padding(.horizontal, -16).padding(.top, 14)
                        VStack(spacing: 0) {
                            LeaderRow(title: L("Вид").s, value: doc.isReceipt ? L("Квитанція").s : L("Виписка").s)
                            LeaderRow(title: L("Видано").s, value: doc.date.formatted(Date.FormatStyle(date: .long, time: .shortened).locale(Lang.current.locale)))
                            if doc.isReceipt {
                                LeaderRow(title: L("Операція").s, value: "№ " + String(format: "%08d", Int(doc.ref) ?? 0))
                            } else {
                                if let p = doc.meta.period { LeaderRow(title: L("Період").s, value: p) }
                                if let n = doc.meta.count { LeaderRow(title: L("Операцій").s, value: "\(n)") }
                                if let i = doc.meta.totalIn { LeaderRow(title: L("Надійшло").s, value: Format.money(i)) }
                                if let o = doc.meta.totalOut { LeaderRow(title: L("Витрачено").s, value: Format.money(o)) }
                            }
                        }
                        .padding(.horizontal, -18)
                    }

                    Surface { VerifySeal(doc: doc).padding(18) }

                    Surface { LearnLink(.seal).padding(.horizontal, 16).padding(.vertical, 8) }.expertOnly()

                    Button {
                        Task {
                            await screen.run {
                                preview = try await model.api.document(doc.pdfPath, name: doc.fileName)
                            }
                        }
                    } label: {
                        Label(L("Відкрити PDF").s, systemImage: "doc.richtext")
                    }
                    .buttonStyle(InkButton())
                    .disabled(screen.busy)
                    if screen.busy { ProgressView() }
                    if let e = screen.error { Text(e).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary) }
                }
                .padding(Theme.gutter)
            }
            .screenBackground(.hatch)
            .navigationTitle(doc.isReceipt ? L("Квитанція").s : L("Виписка").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Готово").s) { dismiss() } } }
        }
        .quickLookPreview($preview)
        .presentationDetents([.large])
    }
}
