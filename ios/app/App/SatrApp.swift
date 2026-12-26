import SafariServices
import SwiftUI

@main
struct SatrApp: App {
    var body: some Scene { WindowGroup { Home() } }
}

/// The app carries the extension: it shows whether Safari uses it, and leads to the switch. From iOS 27 it also has the window over other apps.
struct Home: View {
    @Environment(\.scenePhase) private var phase
    @State private var on: Bool?  // nil when Safari does not say: before iOS 26.2
    @State private var stuck = false  // the button did not open the settings
    private let expires = Signature.expires

    /// Read from the app itself, because the tool that signs the app may change it.
    private static let safari = Bundle.main.builtInPlugInsURL
        .flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) }?
        .lazy.compactMap { Bundle(url: $0)?.bundleIdentifier }.first ?? ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(on == nil ? "name" : on! ? "on" : "off").font(.custom("ReemKufi", size: 40, relativeTo: .largeTitle)).foregroundStyle(.cotton)
                    Text(on == false ? "off_text" : "about").foregroundStyle(.cottonSoft)
                }
                .padding(20).padding(.top, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { LinearGradient(colors: folds, startPoint: .leading, endPoint: .trailing).ignoresSafeArea().padding(.top, -900) }
                .overlay(alignment: .bottom) { Color.stitch.frame(height: 3) }
                VStack(alignment: .leading, spacing: 20) {
                    if on != true {
                        if #available(iOS 26.2, *), !stuck {
                            step(1, "step_open")
                            Button(action: open) {
                                Text("turn_on").fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 50)
                                    .background(Color.button, in: .rect(cornerRadius: 8)).foregroundStyle(Color.onButton)
                            }
                        } else {
                            step(1, "step_path")
                        }
                        step(2, "step_sites")
                    }
                    line("words", "words_text")
                    if Trial.isSupported { TrialView() } else { line("limits", "limits_text") }
                    if let expires { line("signature", "signature_text \(expires.formatted(date: .abbreviated, time: .shortened))") }
                }
                .padding(20)
            }
        }
        .background(Color.ground).foregroundStyle(Color.ink)
        .onChange(of: phase, initial: true) { _, now in if now == .active { Task { await look() } } }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number, format: .number).font(.headline).foregroundStyle(Color.thread)
            Text(text)
        }
    }

    private func line(_ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(text).font(.subheadline).foregroundStyle(Color.soft)
        }
    }

    @available(iOS 26.2, *)
    private func open() {
        SFSafariSettings.openExtensionsSettings(forIdentifiers: [Self.safari]) { NSLog("Satr: settings of %@: %@", Self.safari, "\(String(describing: $0))") }
        Task {  // Safari sometimes refuses (Apple knows it as FB21458882) or never answers, so look whether the settings came
            try? await Task.sleep(for: .seconds(3))
            stuck = UIApplication.shared.applicationState == .active
        }
    }

    private func look() async {
        guard #available(iOS 26.2, *) else { return Signature.scheduleReminder() }
        do { on = try await SFSafariExtensionManager.stateOfExtension(withIdentifier: Self.safari).isEnabled } catch {
            NSLog("Satr: no state of %@: %@", Self.safari, "\(error)")
            on = nil
        }
        if on == true { Signature.scheduleReminder() }  // it asks for permission, so not before Satr works
    }
}

// The colours of the Android app: res/values/colors.xml, res/values-night/colors.xml and res/drawable/icon_back.xml
extension ShapeStyle where Self == Color {
    static var ground: Color { day(0xF2F1ED, night: 0x11141D) }
    static var ink: Color { day(0x1C2438, night: 0xECE8DF) }
    static var soft: Color { day(0x555D72, night: 0xA8AEBE) }
    static var thread: Color { day(0xA3283A, night: 0xE8848C) }
    static var button: Color { day(0x26365E, night: 0xECE8DF) }
    static var onButton: Color { day(0xF4F1EA, night: 0x1C2747) }
    static var cotton: Color { rgb(0xF4F1EA) }
    static var cottonSoft: Color { rgb(0xC6CCDD) }
    static var stitch: Color { rgb(0xE4707A) }
}
private let folds = [0x223055, 0x1D2A4B, 0x2C3D6A, 0x304171, 0x2B3C67, 0x233157, 0x1C294A, 0x2B3C67, 0x304272, 0x2B3C68, 0x233359, 0x1C294A, 0x293A64, 0x314373, 0x2B3C68, 0x24345A, 0x1C2949].map(rgb)

private func rgb(_ hex: Int) -> Color { Color(uiColor: ui(hex)) }
private func day(_ hex: Int, night: Int) -> Color { Color(uiColor: UIColor { ui($0.userInterfaceStyle == .dark ? night : hex) }) }
private func ui(_ hex: Int) -> UIColor {
    UIColor(red: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
