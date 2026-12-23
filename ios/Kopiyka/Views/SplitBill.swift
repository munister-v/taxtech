import SwiftUI

/// Поділити чек: хто був, порівну на всіх. Частки лягають у «Борги», кожному - посилання зі своєю сумою.
struct SplitBillView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tx: API.Transaction

    @State private var contacts: [String] = []
    @State private var people: [String] = []
    @State private var fresh = ""
    @State private var account: String?
    @State private var sent = false
    @State private var screen = Screen()
    @FocusState private var typing: Bool

    /// Частка кожного з копійками; те, що не ділиться, лишається на мені.
    private var share: Double { (tx.amount / Double(people.count + 1) * 100).rounded(.down) / 100 }
    private var mine: Double { tx.amount - share * Double(people.count) }
    private var place: String { TransactionRow(tx: tx).title }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HeroPanel(olive: true) {
                        HeroCaption(place)
                        BigAmount(value: tx.amount, size: 42).padding(.top, 4)
                        // смуга чека: частини рівні, моя - лаймова
                        HStack(spacing: 3) {
                            ForEach(0...people.count, id: \.self) { i in
                                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(i == 0 ? Theme.accent : .white.opacity(0.3))
                            }
                        }
                        .frame(height: 18).padding(.top, 18)
                        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: people)
                    }
                    if !sent { choose }
                    list
                }
                .padding(Theme.gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .foregroundStyle(Theme.ink)
            .screenBackground()
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if let e = screen.error { Text(e).font(Theme.ui(style: .footnote, .semibold)).foregroundStyle(Theme.alert) }
                    Button(sent ? L("Готово").s : Tx("Поділити", "Split", "Разделить")) { if sent { dismiss() } else { Task { await split() } } }
                        .buttonStyle(InkButton()).disabled(people.isEmpty || screen.busy)
                }
                .padding(.horizontal, Theme.gutter).padding(.vertical, 12).background(Theme.bg)
            }
            .navigationTitle(Tx("Поділити чек", "Split the bill", "Разделить чек"))
            .navigationBarTitleDisplayMode(.inline)
            .closable()
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: people.count)
        .sensoryFeedback(.success, trigger: sent)
        .task {
            contacts = ((try? await model.api.contacts()) ?? []).map(\.contactName)
            account = try? await model.api.account().accountNumber
            #if DEBUG
            // KOPIYKA_SPLIT=Marco,Sofia заповнює, хто був
            ProcessInfo.processInfo.environment["KOPIYKA_SPLIT"]?.split(separator: ",").forEach { add(String($0)) }
            #endif
        }
    }

    private var choose: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !contacts.isEmpty {
                FlowRow(spacing: 8) {
                    ForEach(contacts, id: \.self) { c in
                        let on = people.contains(c)
                        Button { withAnimation(.snappy) { if on { people.removeAll { $0 == c } } else { add(c) } } } label: {
                            Text(c).font(Theme.ui(style: .subheadline, .semibold)).foregroundStyle(on ? Theme.onInk : Theme.ink)
                                .padding(.horizontal, 14).frame(height: 44)
                                .background(on ? Theme.ink : Theme.frost, in: .rect(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(PressScale()).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            HStack(spacing: 8) {
                TextField(Tx("Ім'я", "Name", "Имя"), text: $fresh).focused($typing).submitLabel(.done).onSubmit(addFresh)
                    .textInputAutocapitalization(.words).font(Theme.ui(style: .body))
                Button(action: addFresh) { Image(systemName: "plus").font(Theme.ui(17, .bold)).frame(width: 44, height: 44).contentShape(.rect) }
                    .buttonStyle(.plain).disabled(fresh.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityLabel(L("Додати").s)
            }
            .padding(.leading, 16).padding(.trailing, 4).frame(minHeight: 52)
            .background(Theme.surface, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(typing ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.edge), lineWidth: typing ? 1.4 : 0.9))
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            row(Tx("Я", "Me", "Я"), mine, me: true)
            ForEach(people, id: \.self) { p in
                Rule()
                row(p, share, me: false)
            }
        }
        .glass(12)
    }

    private func row(_ name: String, _ sum: Double, me: Bool) -> some View {
        HStack(spacing: 12) {
            SlipBadge(initials: me ? nil : Slip.initials(name), symbol: "person.fill", size: 40, tint: me ? Theme.accent : Theme.accent.opacity(0.42))
            Text(name).font(Theme.ui(style: .body, .semibold)).lineLimit(1)
            Spacer(minLength: 8)
            Text(Format.amount(sum)).font(Theme.mono(17, .bold)).contentTransition(.numericText(value: sum)).animation(.snappy, value: sum)
            if !me, sent, let account {
                ShareLink(item: PayLink.ask(PayRequest(account: account, amount: share), base: model.serverURL),
                          message: Text("\(place) · \(Format.short(share))")) {
                    Image(systemName: "square.and.arrow.up").font(Theme.ui(16, .semibold)).foregroundStyle(Theme.accentText).frame(width: 44, height: 44).contentShape(.rect)
                }
                .accessibilityLabel("\(L("Поділитися").s), \(name)")
            } else if !me, !sent {
                Button { withAnimation(.snappy) { people.removeAll { $0 == name } } } label: {
                    Image(systemName: "xmark").font(Theme.ui(13, .bold)).foregroundStyle(Theme.muted).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel("\(L("Прибрати").s), \(name)")
            }
        }
        .padding(.leading, 14).padding(.trailing, me ? 16 : 4).padding(.vertical, 8)
    }

    private func add(_ n: String) { if people.count < 9, !people.contains(n) { people.append(n) } }

    private func addFresh() {
        let n = fresh.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        withAnimation(.snappy) { add(String(n.prefix(40))) }
        fresh = ""
    }

    private func split() async {
        typing = false
        addFresh()
        let s = share
        // якщо зв'язок урвався посередині, повтор не дублює вже записаних
        guard await screen.run({
            let had = Set(((try? await model.api.debts()) ?? []).filter { !$0.isSettled && $0.description == note }.map(\.contactName))
            for p in people where !had.contains(p) { try await model.api.addDebt(name: p, amount: s, owedToMe: true, note: note) }
        }) else { return }
        withAnimation(.smooth) { sent = true }
    }

    private var note: String { "\(place) · \(tx.date.formatted(.dateTime.day().month().locale(Lang.current.locale)))" }
}

/// Ряд, що переноситься на наступний рядок.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320
        return CGSize(width: w, height: place(subviews, w).last.map { $0.maxY } ?? 0)
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (s, r) in zip(subviews, place(subviews, b.width)) { s.place(at: CGPoint(x: b.minX + r.minX, y: b.minY + r.minY), proposal: .init(r.size)) }
    }

    private func place(_ s: Subviews, _ w: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0
        return s.map { v in
            var z = v.sizeThatFits(.unspecified)
            z.width = min(z.width, w)
            if x > 0, x + z.width > w { x = 0; y += h + spacing; h = 0 }
            defer { x += z.width + spacing }
            h = max(h, z.height)
            return CGRect(origin: CGPoint(x: x, y: y), size: z)
        }
    }
}
