import SwiftUI

struct SettingsSidebar: View {
    @Bindable var model: SettingsModel
    var body: some View {
        List(selection: Binding<SettingsTab?> { model.tab } set: { if let tab = $0 { model.tab = tab } }) {
            ForEach(SettingsTab.allCases) { tab in
                Label {
                    Text(tab.title).padding(.leading, 4)
                } icon: {
                    Image(systemName: tab.symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(tab.color.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
                }
                .padding(.vertical, 3)
                .tag(tab)
            }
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
        Text(text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 10)
    }
}
