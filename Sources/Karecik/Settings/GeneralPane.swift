import SwiftUI

struct GeneralPane: View {
    @State private var settings = AppSettings.shared
    @State private var login = LoginItem.shared

    var body: some View {
        Form {
            Section {
                SettingToggle("Open at login", isOn: Binding { login.isOn } set: { login.set($0) })
                SettingToggle("Show in the menu bar", isOn: $settings.showMenuBarIcon)
            } footer: {
                if let error = login.error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.secondary)
                } else if login.needsApproval {
                    SettingNote("Allow Karecik in System Settings > General > Login Items to finish.")
                } else if !settings.showMenuBarIcon {
                    SettingNote("Shortcuts keep working. Open Karecik again from Spotlight to see your library and settings.")
                }
            }
            Section("After a capture") {
                Picker("Then", selection: $settings.afterCapture) {
                    ForEach(AppSettings.AfterCapture.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if settings.afterCapture == .preview {
                    Picker("Preview stays for", selection: $settings.previewSeconds) {
                        ForEach([4, 8, 15, 30], id: \.self) { Text("\($0) seconds").tag($0) }
                        Divider()
                        Text("Until I dismiss it").tag(0)
                    }
                }
                SettingToggle("Copy to the clipboard", isOn: $settings.autoCopy)
                SettingToggle("Save to my folder", isOn: $settings.autoSave)
                SettingToggle("Play the shutter sound", isOn: $settings.playSound)
            }
            Section("Editor") {
                Picker("Esc", selection: $settings.escapeAction) {
                    ForEach(AppSettings.EscapeAction.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                SettingToggle("Keep on top of other windows", isOn: $settings.editorOnTop)
                SettingToggle("Open at 100%", detail: "Off fits the picture to the window.", isOn: $settings.openAt100Percent)
                SettingToggle("Measure in pixels", detail: "Off measures in points, as in CSS and SwiftUI.", isOn: $settings.measureInPixels)
                Picker("Copy colors as", selection: $settings.colorFormat) {
                    ForEach(AppSettings.ColorFormat.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) }
                }
            }
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in login.refresh() }
    }
}
