import SwiftUI
import Vision

struct TextAndRecordingPane: View {
    @State private var settings = AppSettings.shared
    private static let languages: [String] = {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return (try? request.supportedRecognitionLanguages()) ?? []
    }()

    var body: some View {
        Form {
            Section {
                LabeledContent("Languages") {
                    Menu(summary) {
                        Toggle("Automatic", isOn: Binding { settings.ocrLanguages.isEmpty } set: { if $0 { settings.ocrLanguages = [] } })
                        Divider()
                        ForEach(Self.languages.sorted { name($0) < name($1) }, id: \.self) { code in
                            Toggle(name(code), isOn: Binding { settings.ocrLanguages.contains(code) } set: { on in
                                if on { settings.ocrLanguages.append(code) } else { settings.ocrLanguages.removeAll { $0 == code } }
                            })
                        }
                    }
                    .fixedSize()
                }
                SettingToggle("Keep line breaks", detail: "Off joins the lines into one paragraph.", isOn: $settings.ocrKeepLineBreaks)
            } header: { Text("Copy text") } footer: { SettingNote("Text is read on this Mac, also without internet.") }

            Section("Screen recording") {
                Picker("Format", selection: $settings.recordFormat) {
                    ForEach(AppSettings.RecordFormat.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Frames per second", selection: $settings.recordFPS) {
                    ForEach([15, 30, 60], id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
                SettingToggle("Show clicks", isOn: $settings.recordClicks)
            }
            Section {
                SettingToggle("Record the sound of this Mac", isOn: $settings.recordSystemAudio)
                SettingToggle("Record the microphone", isOn: $settings.recordMicrophone)
            } header: { Text("Sound") } footer: {
                if settings.recordFormat == .gif { SettingNote("GIFs have no sound. Choose video to record it.") }
            }
            .disabled(settings.recordFormat == .gif)
        }
    }

    private var summary: String {
        switch settings.ocrLanguages.count {
        case 0: String(localized: "Automatic")
        case 1...2: settings.ocrLanguages.map(name).formatted(.list(type: .and))
        default: String(localized: "\(settings.ocrLanguages.count) languages")
        }
    }

    private func name(_ code: String) -> String { Locale.current.localizedString(forIdentifier: code) ?? code }
}
