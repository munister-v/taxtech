import EdgeRouter
import SwiftUI

struct TopUpView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: () async -> Void
    @State private var amount: Double? = 1000
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            // велика сума посередині, готові суми під нею, одна кнопка внизу
            VStack(spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("0", value: $amount, format: .number.locale(Lang.current.locale))
                        .keyboardType(.decimalPad)
                        .font(Theme.mono(48))
                        .multilineTextAlignment(.center)
                        .monospacedDigit()
                        .fixedSize()
                    Text("TAX").font(Theme.ui(17, .bold)).tracking(1.5).foregroundStyle(Theme.accentText)
                }
                .padding(.top, 20)
                HStack(spacing: 8) {
                    ForEach([500.0, 1000, 5000, 10000], id: \.self) { v in
                        let on = amount == v
                        Button { amount = v } label: {
                            Text(Format.amount(v)).font(Theme.ui(style: .subheadline, .semibold)).monospacedDigit()
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .foregroundStyle(on ? Theme.onInk : Theme.ink)
                                .background(on ? AnyShapeStyle(Theme.ink) : AnyShapeStyle(Theme.frost), in: .rect(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if let error { Text(error).font(Theme.ui(style: .footnote)).foregroundStyle(Theme.alert).multilineTextAlignment(.center) }
                Spacer(minLength: 0)
                Button(L("Поповнити").s) {
                    busy = true
                    Task {
                        do {
                            _ = try await model.api.topUp(amount ?? 0)
                            await done()
                            dismiss()
                        } catch {
                            self.error = error.localizedDescription
                        }
                        busy = false
                    }
                }
                .buttonStyle(InkButton())
                .disabled((amount ?? 0) <= 0 || busy)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .screenBackground()
            .keyboardDone()
            .sensoryFeedback(.selection, trigger: amount)
            .navigationTitle(L("Поповнити").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Переказ у два кроки: спершу EdgeRouter оцінює ризик, потім людина підтверджує.
/// Сервер банку при виконанні ще раз перевіряє повним антифродом - і його відповідь
/// стає міткою правильності для оцінки, зробленої на телефоні.
struct TransferView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let balance: Double
    var startByCard = false
    var startRecipient = ""
    var startAmount: Double?
    let done: () async -> Void

    @State private var recipient = ""
    @State private var byCard = false
    @State private var contacts: [API.Contact] = []
    @State private var templates: [API.Template] = []
    @State private var amount: Double?
    @State private var note = ""
    @State private var verdict: FraudTask.Verdict?
    @State private var record: DecisionRecord?
    /// Банк зупинив переказ: його пояснення.
    @State private var outcome: String?
    /// Гроші пішли: чек.
    @State private var slip: Slip?
    @State private var error: String?
    @State private var busy = false
    @State private var confirming = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let outcome { stopped(outcome) } else {
                VStack(alignment: .leading, spacing: 22) {
                    amountBlock
                    TextTabs(items: [(false, L("На рахунок").s), (true, L("На картку").s)], selection: $byCard)
                    fields
                    if overLimit {
                        Text(Tx("Ліміт на один переказ — \(Format.money(KYCLimits.transfer)). Підтвердьте особу в профілі, щоб підняти до \(Format.money(KYCLimits.verified)).",
                                "The limit per transfer is \(Format.money(KYCLimits.transfer)). Verify your identity in Profile to raise it to \(Format.money(KYCLimits.verified)).",
                                "Лимит на один перевод — \(Format.money(KYCLimits.transfer)). Подтвердите личность в профиле, чтобы поднять до \(Format.money(KYCLimits.verified))."))
                            .font(Theme.ui(style: .footnote)).foregroundStyle(Theme.muted)
                    }
                    if verdict == nil {
                        Button(L("Приклад: дроблення під поріг").s) {
                            recipient = "KP-100003"
                            amount = 9_950
                            note = L("терміново").s
                        }
                        .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.accentText)
                        .expertOnly()
                    }
                    if let verdict, let record { risk(verdict, record) }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 12)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onTapGesture { hideKeyboard() }
            .screenBackground()
            .safeAreaInset(edge: .bottom) { mainAction }
            .onChange(of: recipient) { reset() }
            .onChange(of: byCard) { reset() }
            .onChange(of: amount) { reset() }
            .onChange(of: note) { reset() }
            .alert(Tx("Надіслати \(Format.money(amount ?? 0))?", "Send \(Format.money(amount ?? 0))?", "Отправить \(Format.money(amount ?? 0))?"),
                   isPresented: $confirming) {
                Button(Tx("Надіслати", "Send", "Отправить")) { Task { await send() } }
                Button(Tx("Скасувати", "Cancel", "Отмена"), role: .cancel) {}
            } message: {
                Text(Tx("Одержувач: \(recipient). Велика сума: перевірте реквізити, повернути переказ не вийде.",
                        "To: \(recipient). This is a large amount: check the details, a transfer cannot be taken back.",
                        "Получатель: \(recipient). Крупная сумма: проверьте реквизиты, вернуть перевод не получится."))
            }
            .sensoryFeedback(.success, trigger: slip != nil)
            .sensoryFeedback(.error, trigger: outcome != nil)
            .sensoryFeedback(.error, trigger: error) { _, new in new != nil }
            .task {
                if recipient.isEmpty {
                    byCard = startByCard
                    recipient = startRecipient
                    if amount == nil { amount = startAmount }
                }
                await loadSaved()
            }
            .navigationTitle(L("Переказ").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if outcome == nil { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
            }
        }
        .lupoReceipt(slip) { dismiss() }
    }

    // MARK: Частини екрана

    private var amountBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("0", value: $amount, format: .number)
                    .keyboardType(.decimalPad)
                    .font(Theme.balance(52))
                    .monospacedDigit()
                    .foregroundStyle(insufficient ? Theme.alert : Theme.ink)
                    .fixedSize()
                    .accessibilityLabel(L("Сума, TAX").s)
                Text("TAX").font(Theme.ui(17, .bold)).tracking(1.5).foregroundStyle(Theme.accentText)
            }
            HStack(spacing: 10) {
                if insufficient {
                    Text(Tx("Недостатньо коштів", "Not enough funds", "Недостаточно средств"))
                        .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.alert)
                } else {
                    Text(L("Доступно \(Format.money(balance))").s)
                        .font(Theme.ui(style: .subheadline)).foregroundStyle(Theme.muted)
                }
                if balance > 0, amount != maxAmount {
                    Button { amount = maxAmount } label: {
                        Text(Tx("Усе", "Max", "Всё"))
                            .font(Theme.ui(style: .subheadline, .bold)).foregroundStyle(Theme.accentText)
                            .padding(.horizontal, 6).frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 7) {
                AuthField(title: byCard ? L("Номер картки").s : L("Рахунок").s, placeholder: byCard ? "0000 0000 0000 0000" : "KP-100003",
                          text: $recipient, keyboard: byCard ? .numberPad : .asciiCapable, plain: true)
                if case .bad = recipientState {
                    Text(byCard ? Tx("Номер картки - 16 цифр", "A card number has 16 digits", "Номер карты - 16 цифр")
                                : Tx("Рахунок виглядає так: KP-100003", "An account looks like KP-100003", "Счёт выглядит так: KP-100003"))
                        .font(Theme.ui(style: .footnote)).foregroundStyle(Theme.alert)
                }
            }
            AuthField(title: L("Призначення").s, placeholder: "", text: $note, submit: .done)
            if !contacts.isEmpty || !templates.isEmpty {
                Menu {
                    ForEach(contacts.filter { ($0.accountNumber ?? "").isEmpty == false }) { c in
                        Button(c.contactName) { byCard = false; recipient = c.accountNumber ?? "" }
                    }
                    ForEach(templates) { t in
                        Button(L("Шаблон: \(t.name)").s) {
                            byCard = false
                            recipient = t.recipientAccount ?? ""
                            if let a = t.amount { amount = a }
                            note = t.description ?? ""
                        }
                    }
                } label: {
                    Label(L("Обрати зі збережених").s, systemImage: "person.crop.rectangle.stack")
                        .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.accentText)
                        .frame(minHeight: 44).contentShape(.rect)
                }
            }
        }
    }

    private func risk(_ verdict: FraudTask.Verdict, _ record: DecisionRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            BlockTitle(L("Оцінка ризику").s)
            Surface {
                Line2(L("Бал").s, L("\(verdict.score) з 100").s)
                Rule()
                Line2(L("Рівень").s, Self.levels[verdict.level] ?? verdict.level)
                Rule()
                Line2(L("Шарів правил").s, L("\(verdict.layers) з 3").s)
                Rule()
                VStack(alignment: .leading, spacing: 10) {
                    if !verdict.flags.isEmpty {
                        Text(verdict.flags.map { Self.flags[$0] ?? $0 }.joined(separator: "\n")).font(Theme.ui(style: .footnote))
                    }
                    RoutedNote(record: record)
                    LearnLink(.fraud).expertOnly()
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            .font(Theme.ui(style: .body))
            if outcome == nil && verdict.level == "critical" {
                Text(L("Переказ із критичним ризиком не надсилається.").s)
                    .font(Theme.ui(style: .subheadline)).foregroundStyle(Theme.alert)
            }
        }
    }

    /// Банк зупинив переказ: грошей не списано.
    private func stopped(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            LupoTile(height: 118, hide: true)
            Text(L("Відхилено").s).font(Theme.ui(30, .bold)).tracking(-0.6).padding(.top, 6)
            Text(text).font(Theme.ui(style: .body)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.gutter).padding(.top, 28)
    }

    /// Чек переказу: кому, коли й з яким призначенням.
    private func makeSlip() -> Slip {
        let to = recipient.trimmingCharacters(in: .whitespaces)
        var lines = [Slip.Line(title: L("Одержувач").s, value: byCard ? "•• \(to.suffix(4))" : to),
                     .init(title: Tx("Дата", "Date", "Дата"), value: Date.now.formatted(.dateTime.day().month(.twoDigits).hour().minute().locale(Lang.current.locale)))]
        if !note.isEmpty { lines.append(.init(title: L("Призначення").s, value: note)) }
        let known = byCard ? nil : contacts.first { $0.accountNumber == to }?.contactName
        return Slip(title: Tx("Надіслано", "Sent", "Отправлено"), name: known ?? L("Переказ").s, amount: amount ?? 0, lines: lines)
    }

    /// Одна кнопка внизу під великим пальцем: спершу перевірка, потім надсилання.
    private var mainAction: some View {
        VStack(alignment: .leading, spacing: 10) {
            // відмова стоїть над кнопкою: нижче оцінки ризику її не видно
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(Theme.alert)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if outcome != nil {
                Button(L("Готово").s) { dismiss() }
            } else if verdict == nil {
                Button(L("Перевірити переказ").s) { Task { await check() } }
                    .disabled(!valid || busy)
            } else if verdict?.level != "critical" {
                Button(L("Надіслати \(Format.money(amount ?? 0))").s) {
                    if needsConfirm { confirming = true } else { Task { await send() } }
                }
                .disabled(busy)
            }
        }
        .buttonStyle(InkButton())
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.gutter).padding(.vertical, 12)
        .background(Theme.bg)
    }

    private var overLimit: Bool { (amount ?? 0) > KYCLimits.transfer }
    private var insufficient: Bool { (amount ?? 0) > balance + 0.004 }
    private var maxAmount: Double { (min(balance, KYCLimits.transfer) * 100).rounded(.down) / 100 }
    private var recipientState: RecipientCheck.Result { RecipientCheck.check(recipient, byCard: byCard) }
    /// Від 5 000 або половини балансу переказ просить окремого підтвердження.
    private var needsConfirm: Bool { (amount ?? 0) >= 5_000 || ((amount ?? 0) >= 500 && (amount ?? 0) >= balance * 0.5) }
    private var valid: Bool {
        (amount ?? 0) > 0 && recipient.count >= 4 && !overLimit && !insufficient && recipientState == .ok
    }

    private func loadSaved() async {
        contacts = (try? await model.api.contacts()) ?? []
        templates = (try? await model.api.templates()) ?? []
    }

    private func reset() {
        verdict = nil
        record = nil
        outcome = nil
        error = nil
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func check() async {
        // клавіатура ховала оцінку ризику під собою, а кнопка вже ставала «Надіслати»
        hideKeyboard()
        busy = true
        defer { busy = false }
        error = nil
        let input = FraudTask.Input(amount: amount ?? 0, balance: balance, description: note, recipient: recipient)
        do {
            let routed = try await model.run(FraudTask.profile, input: input, executors: FraudTask.executors(api: model.api))
            verdict = routed.output
            record = routed.record
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func send() async {
        guard let record else { return }
        busy = true
        defer { busy = false }
        do {
            if byCard {
                try await model.api.transferByCard(amount ?? 0, cardNumber: recipient, description: note)
            } else {
                _ = try await model.api.transfer(amount ?? 0, to: recipient, description: note)
            }
            hideKeyboard()
            withAnimation(.smooth(duration: 0.3)) { slip = makeSlip() }
            await model.feedback(record.id, correct: true)
            await done()
        } catch {
            // банк відмовив повним антифродом, а попередня оцінка пропустила - це помилка оцінки
            let blocked = error.localizedDescription.contains("заблоковано")
            if blocked { await model.feedback(record.id, correct: false) }
            outcome = blocked ? L("Банк заблокував переказ: \(error.localizedDescription)").s : nil
            if !blocked { self.error = error.localizedDescription }
        }
    }

    static var levels: [String: String] { ["low": L("Низький").s, "medium": L("Середній").s, "high": L("Високий").s, "critical": L("Критичний").s] }
    static let flags = FraudFlags.titles
}
