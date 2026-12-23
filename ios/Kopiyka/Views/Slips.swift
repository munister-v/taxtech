import SwiftUI

// Що друкує чек для кожного виду операції.

extension Slip {
    static func when(_ d: Date) -> Line {
        Line(title: L("Дата").s, value: d.formatted(.dateTime.day().month(.twoDigits).year().hour().minute().locale(Lang.current.locale)))
    }

    /// Операція з історії. Код перевірки приїжджає окремо.
    @MainActor init(tx: API.Transaction, doc: API.DocumentRecord?, checking: Bool) {
        let row = TransactionRow(tx: tx)
        var lines = [Slip.when(tx.date)]
        // POS-CAFE і MRC-FUEL-01 - коди терміналів, людині вони нічого не кажуть
        if let r = tx.relatedAccount, r != row.title, !r.hasPrefix("POS-"), !r.hasPrefix("MRC-") {
            lines.append(Line(title: tx.isIncome ? L("Від").s : L("Кому").s, value: r, personal: true))
        }
        if tx.person != nil, let w = tx.words { lines.append(Line(title: L("Призначення").s, value: w)) }
        lines.append(Line(title: L("Номер операції").s, value: String(format: "%08d", tx.id)))
        self.init(title: row.title, sub: Self.kind(tx), symbol: TxGlyph.symbol(tx), sign: tx.isIncome ? "+" : "−",
                  amount: tx.amount, status: L("Виконано").s, lines: lines, code: String(format: "%08d", tx.id),
                  check: doc.map(Check.init), checking: checking,
                  named: TxGlyph.named(tx))
    }

    private static func kind(_ tx: API.Transaction) -> String {
        switch tx.txType {
        case "payment": L("Покупка").s
        case "transfer": Gift(tx) == nil ? L("Переказ").s : Tx("Подарунок", "Gift", "Подарок")
        case "topup": L("Поповнення рахунку").s
        case "donation": L("Донат").s
        case "refund": Tx("Повернення коштів", "Refund", "Возврат")
        default: BankText.type(tx.txType)
        }
    }

    /// Документ із реєстру: квитанція, виписка, довідка.
    init(doc: API.DocumentRecord) {
        var lines = [Line(title: L("Видано").s, value: Slip.when(doc.date).value)]
        if doc.isReceipt { lines.append(Line(title: L("Номер операції").s, value: String(format: "%08d", Int(doc.ref) ?? 0))) }
        if let a = doc.meta.fromDate, let b = doc.meta.toDate, !a.isEmpty, !b.isEmpty {
            lines.append(Line(title: L("Період").s, value: "\(PosFormat.day(a)) – \(PosFormat.day(b))"))
        } else if let p = doc.meta.period { lines.append(Line(title: L("Період").s, value: p)) }
        if let n = doc.meta.count { lines.append(Line(title: L("Операцій").s, value: "\(n)")) }
        if let i = doc.meta.totalIn { lines.append(Line(title: L("Надійшло").s, value: Format.short(i))) }
        if let o = doc.meta.totalOut { lines.append(Line(title: L("Витрачено").s, value: Format.short(o))) }
        let kind = doc.isReceipt ? L("Квитанція").s : doc.isCertificate ? Tx("Довідка", "Certificate", "Справка") : L("Виписка").s
        // «Детальна виписка · 2026-12-01 — 2026-12-23»: період уже є рядком, валюта стоїть біля суми
        let full = TransactionRow.clean(doc.title)
        let title = doc.isReceipt ? full : full.components(separatedBy: " · ").first ?? full
        self.init(title: title, sub: title.localizedCaseInsensitiveContains(kind) ? "" : kind,
                  symbol: doc.isReceipt ? "checkmark" : doc.isCertificate ? "building.columns.fill" : "doc.text.fill",
                  sign: doc.direction == "in" ? "+" : doc.direction == "out" ? "−" : "",
                  amount: doc.isReceipt || doc.isCertificate ? doc.amount : nil, unit: doc.meta.currency ?? "TAX",
                  status: doc.isReceipt ? L("Виконано").s : Tx("Підписано", "Signed", "Подписано"),
                  lines: lines, check: Check(doc), named: doc.isReceipt)
    }

    /// Платіж із термінала.
    init(pos p: API.PosPayment, card: String? = nil, expert: Bool = false) {
        var lines = [Slip.when(p.createdAt.map(ServerDate.time) ?? .now)]
        if let c = card ?? p.cardLast4 { lines.append(Line(title: L("Картка").s, value: "•• \(c)")) }
        if let a = p.authCode { lines.append(Line(title: L("Код авторизації").s, value: a)) }
        if let r = p.refunded, r > 0 { lines.append(Line(title: L("Повернено").s, value: Format.short(r))) }
        if let d = p.dispute {
            lines.append(Line(title: L("Спір").s, value: PosStatus.reason(d.reason)))
            if d.verdict != nil { lines.append(Line(title: L("Рішення").s, value: PosStatus.verdict(d.verdict))) }
        }
        if expert {
            if !p.isHeld, let f = p.fee { lines.append(Line(title: L("Комісія еквайра").s, value: Format.short(f))) }
            lines.append(Line(title: L("Код відповіді").s, value: "\(p.responseCode) · \(p.message)"))
        }
        let shop = PosTerminalView.Merchant.all.first { $0.name == p.merchant }
        self.init(title: p.merchant ?? "", sub: L("Термінал").s, symbol: shop?.symbol ?? "creditcard.fill",
                  amount: p.isHeld ? p.authAmount ?? p.amount : p.amount, status: PosStatus.text(p),
                  tone: PosStatus.isBad(p) ? .bad : p.status == "captured" ? .good : .wait, mark: PosStatus.symbol(p), lines: lines, code: p.rrn, named: shop == nil)
    }

    /// Поповнення рахунку або картки.
    static func credited(_ title: String, _ sub: String, _ amount: Double, symbol: String = "plus", lines: [Line] = []) -> Slip {
        Slip(title: title, sub: sub, symbol: symbol, sign: "+", amount: amount, status: L("Зараховано").s, lines: [when(.now)] + lines)
    }
}

extension Slip.Check {
    init(_ d: API.DocumentRecord) { self.init(url: d.verifyUrl, code: d.code, serial: d.signature?.serial) }
}
