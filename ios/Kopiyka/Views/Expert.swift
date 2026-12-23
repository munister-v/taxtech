import SwiftUI

/// Усе, що пояснює механізми, живе за експертним режимом: звичайний екран лишається чистим.
private struct ExpertOnly: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        if model.expert { content.transition(.opacity) }
    }
}

extension View {
    /// Показує вміст лише в експертному режимі.
    func expertOnly() -> some View { modifier(ExpertOnly()) }
}

/// Пояснення під елементом: видно лише в експертному режимі.
struct ExpertNote: View {
    @Environment(AppModel.self) private var model
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        if model.expert {
            Text(text).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Шестерня: єдине місце, де вмикається експертний режим.
struct GearButton: View {
    /// На лаймовій чи нічній площині - без білої плитки.
    var plane = false
    var night = false
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Image(systemName: "gearshape")
                .font(Theme.ui(plane || night ? 17 : 16, .semibold))
                .foregroundStyle(night ? .white : Theme.ink)
                .modifier(HeaderGlyph(plane: plane, night: night))
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("Налаштування").s)
        .sheet(isPresented: $open) { SettingsSheet().presentationDetents([.medium, .large]).presentationDragIndicator(.visible) }
    }
}

private struct HeaderGlyph: ViewModifier {
    let plane: Bool, night: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if night { content.nightGlyph() } else if plane { content.planeGlyph() } else { content.frame(width: 40, height: 40).glassCircle() }
    }
}

struct SettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(L("Налаштування").s).font(.display(38, .medium)).tracking(-1).padding(.top, 8)
                    LookPicker()
                    Button { withAnimation(.smooth) { model.expert.toggle() } } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "flask").font(Theme.mono(style: .title3)).foregroundStyle(Theme.accentText).frame(width: 28)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L("Експертний режим").s).font(Theme.ui(style: .body, .semibold))
                                Text(L("Лабораторія, пояснення, журнал рішень").s).font(Theme.ui(style: .footnote)).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Toggle("", isOn: .constant(model.expert)).labelsHidden().tint(Theme.accent).allowsHitTesting(false)
                        }
                        .padding(18)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .background(Theme.surface, in: .rect(cornerRadius: 12, style: .continuous))
                    .goldEdge(12)
                    .sensoryFeedback(.selection, trigger: model.expert)

                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Мова").s).caption()
                        VStack(spacing: 0) {
                            ForEach(Array(Lang.allCases.enumerated()), id: \.element) { i, l in
                                if i > 0 { Rectangle().fill(Theme.line).frame(height: Theme.hairline).padding(.leading, 18) }
                                Button { Lang.set(l) } label: {
                                    HStack {
                                        Text(l.title).font(Theme.ui(style: .body))
                                        Spacer()
                                        if Lang.current == l { Image(systemName: "checkmark").foregroundStyle(Theme.accentText) }
                                    }
                                    .padding(.horizontal, 18).padding(.vertical, 14)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .background(Theme.surface, in: .rect(cornerRadius: 12, style: .continuous))
                        .goldEdge(12)
                    }
                    Text(Brand.name + " " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                         + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") + ")")
                        .font(Theme.ui(style: .footnote)).foregroundStyle(.tertiary).monospacedDigit()
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Готово").s) { dismiss() } } }
        }
    }
}

extension View {
    /// Тло екрана з тихою живою плямою вгорі: однаково на всіх вкладках банку.
    func auroraBackground(_ strength: Double = 0.55, warm: Color = Theme.auraGold, cool: Color = Theme.auraCool) -> some View {
        background(alignment: .top) {
            ZStack(alignment: .top) {
                Theme.bg
                AuroraField(warm: warm, cool: cool).frame(height: 420).opacity(strength)
            }
            .ignoresSafeArea()
        }
    }

    /// Скляний круг для кнопок на шапці.
    func glassCircle() -> some View {
        background(Theme.plate, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line2, lineWidth: 1))
    }

    func glassCapsule() -> some View {
        background(Theme.plate, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line2, lineWidth: 1))
    }
}

/// Живий фон шапки: три м'які плями тепла дрейфують по чорному.
/// Плями - готові радіальні градієнти без фільтра розмиття: їх малюють раз, далі GPU лише зсуває шари.
struct AuroraField: View {
    /// Колись тут було кольорове світіння; тепер тло рівне, а параметри лишились для сумісності викликів.
    var warm: Color = Theme.auraGold
    var cool: Color = Theme.auraCool

    var body: some View { Color.clear.allowsHitTesting(false).accessibilityHidden(true) }
}
