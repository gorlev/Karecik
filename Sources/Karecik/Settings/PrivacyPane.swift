import SwiftUI

struct PrivacyPane: View {
    @State private var settings = AppSettings.shared
    @State private var library = LibraryStore.shared
    @State private var screen = Permissions.screenRecording
    @State private var accessibility = Permissions.accessibility
    @State private var microphone = Permissions.microphone == .authorized
    @State private var asksClear = false

    var body: some View {
        Form {
            Section("Permissions") {
                permission("Screen Recording", detail: "Needed for every capture.", allowed: screen, pane: .screenRecording)
                permission("Accessibility", detail: "Optional. Lets scrolling capture scroll for you.", allowed: accessibility, pane: .accessibility)
                permission("Microphone", detail: "Optional. Only for recordings with your voice.", allowed: microphone, pane: .microphone)
            }
            Section("What is kept, and where") {
                place("Library", detail: settings.keepLibrary ? "Captures with their edits, on this Mac." : "Off. New captures are not kept.", symbol: "photo.on.rectangle")
                place("Saved pictures", detail: "\((settings.saveFolder.path as NSString).abbreviatingWithTildeInPath)", symbol: "folder")
                place("Upload keys", detail: "In your Keychain, only if you add them.", symbol: "key")
            }
            Section {
                Label {
                    Text(settings.uploadKind == .off ? "Karecik is offline" : "Uploads are on")
                    Text(settings.uploadKind == .off
                        ? "It never uses the network unless you turn on uploads. No analytics, no update checks."
                        : "Karecik connects only to the storage you chose, and only when you upload a picture.")
                } icon: {
                    Image(systemName: settings.uploadKind == .off ? "wifi.slash" : "icloud.and.arrow.up").foregroundStyle(.secondary).frame(width: 20)
                }
            }
            Section {
                LabeledContent {
                    Button("Clear Library…", role: .destructive) { asksClear = true }.disabled(library.items.isEmpty)
                } label: {
                    Text("Delete all captures")
                    Text(library.items.isEmpty ? "The library is empty." : "\(library.items.count) in the library. Saved files stay.")
                }
            }
        }
        .confirmationDialog("Delete every capture in the library?", isPresented: $asksClear) {
            Button("Delete All", role: .destructive) { library.delete(Set(library.items.map(\.id))) }
        } message: { Text("This also deletes pinned captures and cannot be undone. Files in your folder stay.") }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                screen = Permissions.screenRecording
                accessibility = Permissions.accessibility
                microphone = Permissions.microphone == .authorized
            }
        }
    }

    private func permission(_ title: LocalizedStringKey, detail: LocalizedStringKey, allowed: Bool, pane: Permissions.Pane) -> some View {
        LabeledContent {
            HStack(spacing: Theme.s3) {
                HStack(spacing: Theme.s1) {
                    Image(systemName: allowed ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundStyle(allowed ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                    Text(allowed ? "Allowed" : "Not allowed").foregroundStyle(.secondary)
                }
                Button(allowed ? "Change…" : "Allow…") {
                    if pane == .screenRecording, !allowed { Permissions.requestScreenRecording() }
                    Permissions.openSettings(pane)
                }
            }
        } label: { Text(title); Text(detail) }
    }

    private func place(_ title: LocalizedStringKey, detail: LocalizedStringKey, symbol: String) -> some View {
        Label { Text(title); Text(detail) } icon: { Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 20) }
    }
}
