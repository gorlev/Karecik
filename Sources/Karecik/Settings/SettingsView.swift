import SwiftUI

struct SettingsSidebar: View {
    @Bindable var model: SettingsModel
    var body: some View {
        List(selection: Binding<SettingsTab?> { model.tab } set: { if let tab = $0 { model.tab = tab } }) {
            ForEach(SettingsTab.allCases) { tab in Label(tab.title, systemImage: tab.symbol).tag(tab) }
        }
        .listStyle(.sidebar)
        .tint(Theme.ember)
    }
}

struct SettingsPane: View {
    var tab: SettingsTab
    var body: some View {
        Group {
            switch tab {
            case .general: GeneralPane()
            case .capture: CapturePane()
            case .saving: SavingPane()
            case .shortcuts: ShortcutsPane()
            case .textAndRecording: TextAndRecordingPane()
            case .upload: UploadPane()
            case .privacy: PrivacyPane()
            case .about: AboutPane()
            }
        }
        .formStyle(.grouped)
        .tint(Theme.ember)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A switch with an optional line that says what it means in practice.
struct SettingToggle: View {
    var title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var isOn: Bool

    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, isOn: Binding<Bool>) {
        self.title = title; self.detail = detail; _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title)
            if let detail { Text(detail) }
        }
        .controlSize(.mini)
    }
}

/// Footer text under a group, aligned with the rows.
struct SettingNote: View {
    var text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
