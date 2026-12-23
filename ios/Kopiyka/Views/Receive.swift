import CoreImage.CIFilterBuiltins
import SwiftUI

/// «Отримати»: QR і посилання на свій рахунок, за бажання із сумою. Те саме посилання, що й у кабінеті на сайті.
struct ReceiveView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var account: String?
    @State private var name = ""
    @State private var amount: Double?
    @State private var laid = false
    @FocusState private var typing: Bool

    private var link: URL? { account.map { PayLink.ask(PayRequest(account: $0, amount: amount), base: model.serverURL) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                paper.offset(y: laid || reduce ? 0 : 70).opacity(laid ? 1 : 0)
                if let link {
                    ShareLink(item: link, message: Text(message)) {
                        Label(L("Поділитися").s, systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(InkButton())
                    Button { model.copy(link.absoluteString); UINotificationFeedbackGenerator().notificationOccurred(.success) } label: {
                        Text(Tx("Скопіювати посилання", "Copy the link", "Скопировать ссылку")).font(Theme.ui(style: .body, .semibold)).foregroundStyle(.white.opacity(0.85))
                            .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20).padding(.top, 118).padding(.bottom, 30)
            .slipNight()
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.sky.ignoresSafeArea())
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(Theme.ui(17, .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Theme.night.opacity(0.82), in: .rect(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(PressScale()).accessibilityLabel(L("Закрити").s)
            .padding(.leading, 20).padding(.top, 22)
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible).presentationBackground(Theme.sky)
        .keyboardDone()
        .task {
            account = model.api.cached("accounts/main", as: API.Account.self)?.accountNumber
            name = DisplayName.of(model.api.cached("auth/me", as: API.Me.self)?.fullName)
            withAnimation(reduce ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.82)) { laid = true }
            if let a = try? await model.api.account() { account = a.accountNumber }
            if let m = try? await model.api.me() { name = DisplayName.of(m.fullName) }
        }
        #if DEBUG
        .onAppear { if let a = ProcessInfo.processInfo.environment["KOPIYKA_ASK"].flatMap(Double.init) { amount = a } }
        #endif
    }

    private var message: String {
        let a = account ?? ""
        return (amount ?? 0) > 0 ? L("Переказ \(Format.short(amount ?? 0)) на \(a)").s
                                 : L("Мій рахунок TaxTech: \(a)").s
    }

    private var paper: some View {
        VStack(spacing: 0) {
            VStack(spacing: 2) {
                Text(name.isEmpty ? "TaxTech" : name).font(Theme.ui(24, .bold)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.7)
                Button { if let account { model.copy(account) } } label: {
                    HStack(spacing: 7) { Text(account ?? "KP-000000").font(Theme.mono(17)); Image(systemName: "doc.on.doc").font(Theme.ui(13)) }
                        .foregroundStyle(Theme.muted).frame(minHeight: 40).contentShape(.rect)
                }
                .buttonStyle(.plain).redacted(reason: account == nil ? .placeholder : [])
                .accessibilityLabel(L("Скопіювати номер рахунку").s).accessibilityValue(account ?? "")
            }
            QRFace(text: link?.absoluteString ?? "").frame(width: 232, height: 232).padding(.top, 8).padding(.bottom, 24)
            Perforation()
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("", value: $amount, format: .number.locale(Lang.current.locale), prompt: Text(Tx("Сума", "Amount", "Сумма")).font(Theme.ui(26, .semibold)).foregroundStyle(Theme.muted.opacity(0.7)))
                    .keyboardType(.decimalPad).focused($typing).font(Theme.mono(34)).multilineTextAlignment(amount == nil ? .center : .trailing)
                    .fixedSize(horizontal: amount != nil, vertical: false)
                if amount != nil { Text("TAX").font(Theme.ui(16, .bold)).tracking(1.2).foregroundStyle(Theme.accentText) }
            }
            .frame(maxWidth: .infinity).frame(minHeight: 62)
            .contentShape(.rect).onTapGesture { typing = true }
            .padding(.top, 10)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 22)
        .paper()
    }
}

/// QR зі знаком банку посередині. Рівень корекції H: знак закриває менше десятої частини.
struct QRFace: View {
    let text: String

    var body: some View {
        ZStack {
            if let img = Self.image(text) {
                Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                MarkView(height: 24, color: Theme.accent).frame(width: 48, height: 48)
                    .background(Theme.bar, in: .rect(cornerRadius: 11, style: .continuous))
                    .padding(5).background(Theme.surface, in: .rect(cornerRadius: 14, style: .continuous))
            }
        }
        .accessibilityLabel("QR")
    }

    @MainActor private static var made: (String, UIImage)?

    @MainActor static func image(_ s: String) -> UIImage? {
        guard !s.isEmpty else { return nil }
        if let made, made.0 == s { return made.1 }
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8)
        f.correctionLevel = "H"
        let tint = CIFilter.falseColor()
        tint.inputImage = f.outputImage
        tint.color0 = CIColor(red: 0.137, green: 0.161, blue: 0.122)
        tint.color1 = CIColor(red: 1, green: 0.996, blue: 0.976, alpha: 0)
        guard let out = tint.outputImage, let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        let img = UIImage(cgImage: cg)
        made = (s, img)
        return img
    }
}
