import SwiftUI

// MARK: Контакти й шаблони

struct ContactsView: View {
    @Environment(AppModel.self) private var model
    @State private var contacts: [API.Contact] = []
    @State private var templates: [API.Template] = []
    @State private var addingContact = false
    @State private var addingTemplate = false
    @State private var screen = Screen()
    @State private var loaded = false

    var body: some View {
        LabForm {
            Section(L("Контакти").s) {
                if loaded && contacts.isEmpty { Text(L("Контактів немає").s).foregroundStyle(.secondary) }
                ForEach(contacts) { c in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.contactName)
                        Text([c.accountNumber, c.phone].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                            .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                    }
                    .swipeActions {
                        Button(L("Видалити").s, role: .destructive) {
                            Task {
                                await screen.run { try await model.api.deleteContact(c.id) }
                                await load()
                            }
                        }
                    }
                }
                Button(L("Додати контакт").s) { addingContact = true }
            }
            Section {
                if loaded && templates.isEmpty { Text(L("Шаблонів немає").s).foregroundStyle(.secondary) }
                ForEach(templates) { t in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(t.name)
                            Spacer()
                            if let a = t.amount { Text(Format.money(a)).monospacedDigit() }
                        }
                        Text(t.recipientAccount ?? "").font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                    }
                    .swipeActions {
                        Button(L("Видалити").s, role: .destructive) {
                            Task {
                                await screen.run { try await model.api.deleteTemplate(t.id) }
                                await load()
                            }
                        }
                    }
                }
                Button(L("Додати шаблон").s) { addingTemplate = true }
            } header: {
                Text(L("Шаблони платежів").s)
            }
            ErrorSection(error: screen.error)
        }
        .labForm()
        .navigationTitle(L("Контакти").s)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $addingContact) { NewContactView { await load() } }
        .sheet(isPresented: $addingTemplate) { NewTemplateView { await load() } }
    }

    private func load() async {
        contacts = (try? await model.api.contacts()) ?? []
        templates = (try? await model.api.templates()) ?? []
        loaded = true
    }
}

struct NewContactView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: () async -> Void
    @State private var name = ""
    @State private var relation = "friend"
    @State private var account = ""
    @State private var phone = ""
    @State private var screen = Screen()

    static var relations: [(String, String)] { [("family", L("Родина").s), ("friend", L("Друг").s), ("work", L("Робота").s), ("other", "Інше")] }

    var body: some View {
        NavigationStack {
            LabForm {
                Section {
                    TextField(L("Ім'я").s, text: $name)
                    Picker(L("Хто це").s, selection: $relation) {
                        ForEach(Self.relations, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    TextField(L("Рахунок, KP-…").s, text: $account)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField(L("Телефон").s, text: $phone).keyboardType(.phonePad)
                }
                ErrorSection(error: screen.error)
                FormAction(title: L("Зберегти").s, disabled: name.isEmpty || screen.busy) {
                    Task {
                        if await screen.run({ try await model.api.addContact(name: name, relation: relation, account: account, phone: phone) }) {
                            await done()
                            dismiss()
                        }
                    }
                }
            }
            .labForm()
            .navigationTitle(L("Новий контакт").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

struct NewTemplateView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: () async -> Void
    @State private var name = ""
    @State private var recipient = ""
    @State private var amount: Double?
    @State private var note = ""
    @State private var screen = Screen()

    var body: some View {
        NavigationStack {
            LabForm {
                Section {
                    TextField(L("Назва").s, text: $name)
                    TextField(L("Рахунок одержувача, KP-…").s, text: $recipient)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField(L("Сума, TAX (необов'язково)").s, value: $amount, format: .number).keyboardType(.decimalPad)
                    TextField(L("Призначення").s, text: $note)
                }
                ErrorSection(error: screen.error)
                FormAction(title: L("Зберегти").s, disabled: name.isEmpty || recipient.isEmpty || screen.busy) {
                    Task {
                        if await screen.run({ try await model.api.addTemplate(name: name, recipient: recipient, amount: amount, note: note) }) {
                            await done()
                            dismiss()
                        }
                    }
                }
            }
            .labForm()
            .navigationTitle(L("Новий шаблон").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: Ліміти й регулярні платежі

struct LimitsView: View {
    @Environment(AppModel.self) private var model
    @State private var limits: [API.BudgetLimit] = []
    @State private var recurring: [API.Recurring] = []
    @State private var addingLimit = false
    @State private var budget = Budget.saved
    @State private var history: [API.Transaction] = []
    @State private var part: Spend?
    @State private var addingRecurring = false
    @State private var screen = Screen()
    @State private var loaded = false

    var body: some View {
        LabForm {
            let month = SpendMonth(history, month: .now), set = Spend.allCases.filter { budget[$0] != nil }
            Section(Tx("Категорії", "Categories", "Категории")) {
                ForEach(set) { k in
                    Button { part = k } label: { capRow(k, month.part(k).sum, budget[k] ?? 0) }
                }
                Menu {
                    ForEach(Spend.allCases.filter { budget[$0] == nil }) { k in Button(k.title, systemImage: k.symbol) { part = k } }
                } label: { Text(L("Поставити ліміт").s).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }
            }
            Section {
                if loaded && limits.isEmpty { Text(L("Лімітів немає").s).foregroundStyle(.secondary) }
                ForEach(limits) { l in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(BankText.type(l.txType))
                            Spacer()
                            Text(L("\(Format.money(l.spent ?? 0)) з \(Format.money(l.monthlyLimit))").s)
                                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Meter(value: (l.pct ?? 0) / 100)
                    }
                    .swipeActions {
                        Button(L("Видалити").s, role: .destructive) {
                            Task {
                                await screen.run { try await model.api.deleteLimit(l.txType) }
                                await load()
                            }
                        }
                    }
                }
                Button(L("Поставити ліміт").s) { addingLimit = true }
            } header: {
                Text(L("Місячні ліміти").s)
            } footer: {
                Text(L("Скільки можна витратити за місяць за видом операцій.").s)
            }
            Section(L("Регулярні платежі").s) {
                if loaded && recurring.isEmpty { Text(L("Регулярних платежів немає").s).foregroundStyle(.secondary) }
                ForEach(recurring) { r in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.title)
                            Text(L("\(BankText.frequency(r.frequency)), далі \(BankText.date(r.nextRunDate))").s)
                                .font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Format.money(r.amount)).monospacedDigit()
                        Toggle(L("Активний").s, isOn: .init(get: { r.isActive != 0 }, set: { _ in
                            Task {
                                await screen.run { try await model.api.toggleRecurring(r.id) }
                                await load()
                            }
                        }))
                        .labelsHidden()
                        .tint(Theme.accentText)
                    }
                    .swipeActions {
                        Button(L("Видалити").s, role: .destructive) {
                            Task {
                                await screen.run { try await model.api.deleteRecurring(r.id) }
                                await load()
                            }
                        }
                    }
                }
                Button(L("Новий регулярний платіж").s) { addingRecurring = true }
            }
            ErrorSection(error: screen.error)
        }
        .labForm()
        .navigationTitle(L("Ліміти й платежі").s)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $part) { k in SpendPartView(kind: k, month: .now, all: history, budget: $budget) }
        .onChange(of: budget) { _, b in b.save() }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $addingLimit) { NewLimitView { await load() } }
        .sheet(isPresented: $addingRecurring) { NewRecurringView { await load() } }
    }

    private func capRow(_ k: Spend, _ sum: Double, _ cap: Double) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: k.symbol).font(Theme.ui(15, .semibold)).foregroundStyle(Theme.accentText).frame(width: 22)
                Text(k.title)
                Spacer(minLength: 8)
                Text("\(Format.amount(sum.rounded())) / \(Format.amount(cap))").font(Theme.ui(style: .subheadline, .semibold)).monospacedDigit().foregroundStyle(sum > cap ? Theme.alert : Theme.muted)
            }
            Meter(value: sum / max(cap, 1), tint: sum > cap ? Theme.alert : Theme.accent)
        }
        .contentShape(.rect).accessibilityElement(children: .combine)
    }

    private func load() async {
        await Spend.warm()
        history = (try? await model.api.history()) ?? history
        limits = (try? await model.api.limits()) ?? []
        recurring = (try? await model.api.recurring()) ?? []
        loaded = true
    }
}

struct NewLimitView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: () async -> Void
    @State private var type = "payment"
    @State private var amount: Double?
    @State private var screen = Screen()

    var body: some View {
        NavigationStack {
            LabForm {
                Section {
                    Picker(L("Вид операцій").s, selection: $type) {
                        ForEach(["payment", "transfer", "donation"], id: \.self) { Text(BankText.type($0)).tag($0) }
                    }
                    TextField(L("Ліміт на місяць, TAX").s, value: $amount, format: .number).keyboardType(.decimalPad)
                }
                ErrorSection(error: screen.error)
                FormAction(title: L("Поставити ліміт").s, disabled: (amount ?? 0) <= 0 || screen.busy) {
                    Task {
                        if await screen.run({ try await model.api.setLimit(txType: type, amount: amount ?? 0) }) {
                            await done()
                            dismiss()
                        }
                    }
                }
            }
            .labForm()
            .navigationTitle(L("Новий ліміт").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

struct NewRecurringView: View {
    /// Перший платіж з готового переказу: те саме число наступного місяця.
    static func next(after day: Date) -> Date {
        var n = 1, d = day
        while d <= .now, n < 600 { d = Calendar.current.date(byAdding: .month, value: n, to: day) ?? .now; n += 1 }
        return d
    }

    /// Регулярний платіж із чека: назва, кому, скільки й коли вже відомі.
    init(from tx: API.Transaction? = nil, done: @escaping () async -> Void) {
        self.done = done
        guard let tx else { return }
        _title = State(initialValue: tx.words ?? tx.person ?? "")
        _recipient = State(initialValue: tx.relatedAccount ?? "")
        _amount = State(initialValue: tx.amount)
        _first = State(initialValue: Self.next(after: ServerDate.time(tx.createdAt)))
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let done: () async -> Void
    @State private var people: [Person] = []
    @State private var title = ""
    @State private var recipient = ""
    @State private var amount: Double?
    @State private var frequency = "monthly"
    @State private var first = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    @State private var screen = Screen()

    var body: some View {
        NavigationStack {
            LabForm {
                if !people.isEmpty {
                    Section {
                        PeopleStrip(people: people, account: $recipient)
                            .listRowInsets(.init(top: 0, leading: Theme.gutter, bottom: 0, trailing: Theme.gutter))
                            .listRowBackground(Color.clear)
                    }
                }
                Section {
                    TextField(L("Назва").s, text: $title)
                    TextField(L("Рахунок одержувача, KP-…").s, text: $recipient)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField(L("Сума, TAX").s, value: $amount, format: .number).keyboardType(.decimalPad)
                    Picker(L("Як часто").s, selection: $frequency) {
                        ForEach(BankText.frequencies, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    DatePicker(L("Перший платіж").s, selection: $first, in: Date.now..., displayedComponents: .date)
                }
                ErrorSection(error: screen.error)
                FormAction(title: L("Створити").s, disabled: title.isEmpty || recipient.isEmpty || (amount ?? 0) <= 0 || screen.busy) {
                    Task {
                        if await screen.run({
                            try await model.api.addRecurring(title: title, recipient: recipient, amount: amount ?? 0,
                                                             frequency: frequency, first: BankText.isoDay(first))
                        }) {
                            await done()
                            dismiss()
                        }
                    }
                }
            }
            .labForm()
            .navigationTitle(L("Регулярний платіж").s)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Скасувати").s) { dismiss() } } }
            .task { people = await Person.load(model.api).filter(\.known) }
            .onChange(of: recipient) { old, new in
                // назву пише людина; поки її немає або вона від попереднього вибору, підставляємо ім'я
                if title.isEmpty || title == Names.book[old] { title = Names.book[new] ?? "" }
            }
        }
    }
}
