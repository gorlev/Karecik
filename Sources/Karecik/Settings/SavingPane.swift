import KarecikKit
import SwiftUI

struct SavingPane: View {
    @State private var settings = AppSettings.shared

    var body: some View {
        Form {
            Section("Folder") {
                LabeledContent {
                    HStack(spacing: Theme.s2) {
                        Button("Show in Finder") { reveal() }
                        Button("Choose…") { choose() }
                    }
                } label: {
                    Label {
                        Text(settings.saveFolder.lastPathComponent)
                        Text((settings.saveFolder.path as NSString).abbreviatingWithTildeInPath)
                    } icon: { Image(systemName: "folder").foregroundStyle(.secondary).frame(width: 20) }
                }
            }
            Section("File name") { FilenameBuilder(template: $settings.filenameTemplate, ext: ext) }
            Section {
                Picker("Format", selection: $settings.imageFormat) {
                    ForEach(AppSettings.ImageFormat.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if settings.imageFormat != .png {
                    LabeledContent("Quality") {
                        HStack(spacing: Theme.s2) {
                            Slider(value: $settings.jpegQuality, in: 0.4...1).labelsHidden().frame(width: 180)
                            Text(settings.jpegQuality, format: .percent.precision(.fractionLength(0)))
                                .monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                        }
                    }
                }
                SettingToggle("Save at normal size", detail: "Halves the pixels of Retina captures. Smaller files, less sharp.", isOn: $settings.downscaleTo1x)
            } header: { Text("Picture") } footer: {
                if settings.imageFormat == .auto { SettingNote("Automatic uses PNG for interfaces and text, and JPEG for photos.") }
            }
            Section("Library") {
                SettingToggle("Keep every capture", detail: "With arrows and text still editable, only on this Mac.", isOn: $settings.keepLibrary)
                Picker("Delete captures after", selection: $settings.libraryDays) {
                    Text("1 week").tag(7)
                    Text("1 month").tag(30)
                    Text("3 months").tag(90)
                    Text("1 year").tag(365)
                    Divider()
                    Text("Never").tag(0)
                }
                .disabled(!settings.keepLibrary)
            }
        }
    }

    private var ext: String {
        switch settings.imageFormat {
        case .auto, .png: "png"
        case .jpeg: "jpg"
        case .heic: "heic"
        }
    }

    private func reveal() {
        try? FileManager.default.createDirectory(at: settings.saveFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(settings.saveFolder)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = settings.saveFolder
        panel.prompt = String(localized: "Choose")
        if panel.runModal() == .OK, let url = panel.url { settings.saveFolder = url }
    }
}

/// The template as text, chips that add or remove a part, and the name it makes.
private struct FilenameBuilder: View {
    @Binding var template: String
    var ext: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s3) {
            TextField("File name", text: $template, prompt: Text(verbatim: "Karecik {date}"))
                .labelsHidden().textFieldStyle(.roundedBorder).controlSize(.large).font(.system(size: 13).monospaced())
                .onChange(of: template) { old, new in
                    let edited = FilenameTemplate.afterEdit(from: old, to: new)
                    if edited != new { template = edited }
                }
            FlowLayout {
                ForEach(FilenameTemplate.Token.allCases) { token in
                    let used = template.localizedCaseInsensitiveContains(token.placeholder)
                    Button { used ? template = FilenameTemplate.removing(token, from: template) : insert(token.placeholder) } label: {
                        HStack(spacing: Theme.s1) {
                            Text(token.title)
                            if used { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.ember) }
                        }
                        .font(.callout)
                            .padding(.horizontal, 9).frame(height: 22)
                            .background(used ? AnyShapeStyle(Theme.ember.opacity(0.16)) : AnyShapeStyle(.primary.opacity(0.06)), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(token.sample)
                    .accessibilityLabel(token.title)
                    .accessibilityAddTraits(used ? .isSelected : [])
                }
            }
            HStack(spacing: Theme.s2) {
                Image(systemName: "photo").foregroundStyle(Theme.ember)
                Text(verbatim: FilenameTemplate.name(template, FilenameTemplate.sampleValues) + "." + ext)
                    .fontWeight(.medium).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                Spacer(minLength: 0)
                if template != AppSettings.standardFilenameTemplate {
                    Button("Reset") { template = AppSettings.standardFilenameTemplate }.buttonStyle(.plain).foregroundStyle(Theme.ember)
                }
            }
        }
        .padding(.vertical, Theme.s1)
    }

    private func insert(_ text: String) {
        // Clicking a chip leaves the text field focused, so the part lands at the cursor.
        if let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isFieldEditor, editor.string == template {
            editor.insertText(text, replacementRange: editor.selectedRange())
        } else {
            template += template.isEmpty || template.hasSuffix(" ") ? text : " " + text
        }
    }
}

private extension FilenameTemplate.Token {
    var title: String {
        switch self {
        case .date: String(localized: "Date")
        case .time: String(localized: "Time")
        case .year: String(localized: "Year")
        case .month: String(localized: "Month")
        case .day: String(localized: "Day")
        case .hour: String(localized: "Hour")
        case .minute: String(localized: "Minute")
        case .second: String(localized: "Second")
        case .app: String(localized: "App")
        case .title: String(localized: "Window title")
        case .width: String(localized: "Width")
        case .height: String(localized: "Height")
        case .counter: String(localized: "Counter")
        case .random: String(localized: "Random characters")
        }
    }
}
