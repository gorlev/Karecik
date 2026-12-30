import KarecikKit
import SwiftUI

struct UploadPane: View {
    @State private var settings: AppSettings
    private let secrets: SecretStoring

    init(settings: AppSettings = .shared, secrets: SecretStoring = SecretStore.shared) {
        _settings = State(initialValue: settings)
        self.secrets = secrets
    }

    var body: some View {
        Form {
            Section {
                Picker("Upload to", selection: $settings.uploadKind) {
                    ForEach(AppSettings.UploadKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            } footer: {
                switch settings.uploadKind {
                case .off: SettingNote("Uploads are off, so Karecik never connects to the internet. Turn them on to send a capture to storage you own and get a link.")
                case .s3: SettingNote("Works with Amazon S3, Cloudflare R2, Backblaze B2, MinIO, and other compatible storage. Nothing is sent until you choose Upload in the editor.")
                case .custom: SettingNote("Karecik posts the picture as a form field named “file” and copies the link your server answers with.")
                }
            }
            switch settings.uploadKind {
            case .off: EmptyView()
            case .s3:
                Section("Storage") {
                    field("Endpoint", $settings.s3Endpoint, "https://s3.eu-central-1.amazonaws.com")
                    field("Region", $settings.s3Region, "auto")
                    field("Bucket", $settings.s3Bucket, "screenshots")
                }
                Section {
                    field("Access key", $settings.s3AccessKey, "AKIA…")
                    SecretField(title: "Secret key", name: "s3Secret", secrets: secrets)
                } header: { Text("Keys") } footer: { SettingNote("The secret key is kept in your Keychain.") }
                Section {
                    field("Public address", $settings.s3PublicBaseURL, "https://img.example.com")
                } header: { Text("Links") } footer: { SettingNote("Links start with this address. Leave it empty to use the endpoint.") }
            case .custom:
                Section {
                    field("Address", $settings.customUploadURL, "https://example.com/upload")
                    SecretField(title: "Token", name: "customToken", secrets: secrets)
                } header: { Text("Server") } footer: { SettingNote("The token is optional and kept in your Keychain. It is sent as a Bearer token.") }
            }
        }
        .animation(Theme.snap, value: settings.uploadKind)
    }

    private func field(_ title: LocalizedStringKey, _ text: Binding<String>, _ example: String) -> some View {
        TextField(title, text: text, prompt: Text(verbatim: example)).autocorrectionDisabled()
    }
}

/// Reads and writes the Keychain, never the preferences file.
private struct SecretField: View {
    var title: LocalizedStringKey
    var name: String
    var secrets: SecretStoring
    @State private var value = ""
    @State private var stored = ""
    @State private var failed = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            SecureField(title, text: $value, prompt: Text("Not set")).focused($focused)
            if failed { Text("The Keychain did not accept it. Try again.").font(.callout).foregroundStyle(.secondary) }
        }
        .onAppear { stored = secrets.get(name) ?? ""; value = stored }
        .onSubmit(save)
        .onChange(of: focused) { if !focused { save() } }
        .onDisappear(perform: save)
    }

    private func save() {
        guard value != stored else { return }
        failed = !secrets.set(value, for: name)
        if !failed { stored = value }
    }
}
