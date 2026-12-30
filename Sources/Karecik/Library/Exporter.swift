import AppKit
import KarecikKit
import UniformTypeIdentifiers

/// Pictures in and out: clipboard, files, printing, upload.
enum Exporter {
    static func clipboardImage(from pasteboard: NSPasteboard = .general) -> CGImage? {
        // A copied file comes first: Finder also puts its icon on the pasteboard.
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingContentsConformToTypes: [UTType.image.identifier]]
        if let url = (pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL])?.first {
            return ImageCoding.load(url)?.image
        }
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            if let data = pasteboard.data(forType: type), let loaded = ImageCoding.load(data) { return loaded.image }
        }
        return NSImage(pasteboard: pasteboard)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    static func loadImage(_ url: URL) -> (image: CGImage, scale: CGFloat)? { ImageCoding.load(url) }

    static func copy(_ shot: Shot, to pasteboard: NSPasteboard = .general) {
        guard let picture = rendered(shot) else { return }
        let item = NSPasteboardItem()
        if let png = ImageCoding.data(picture.image, type: .png, dpi: picture.dpi) { item.setData(png, forType: .png) }
        if let tiff = ImageCoding.data(picture.image, type: .tiff, dpi: picture.dpi) { item.setData(tiff, forType: .tiff) }
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
    }

    /// Encoded with the user's format. `ext` is the file extension.
    static func encode(_ shot: Shot) -> (data: Data, ext: String)? {
        file(shot, as: AppSettings.shared.imageFormat).map { ($0.data, $0.ext) }
    }

    private struct File {
        var data: Data
        var ext: String
        /// Pixels of the picture inside.
        var width: Int, height: Int
    }

    private static func file(_ shot: Shot, as format: AppSettings.ImageFormat) -> File? {
        guard let picture = rendered(shot),
              let encoded = Encoding.encode(picture.image, format: format, dpi: picture.dpi,
                                            quality: AppSettings.shared.jpegQuality) else { return nil }
        return File(data: encoded.data, ext: encoded.ext, width: picture.image.width, height: picture.image.height)
    }

    /// The finished picture and the DPI that keeps its on-screen size.
    private static func rendered(_ shot: Shot) -> (image: CGImage, dpi: CGFloat)? {
        let small = AppSettings.shared.downscaleTo1x
        return ShotRenderer.export(shot, downscaleTo1x: small).map { ($0, small ? 72 : 72 * shot.scale) }
    }

    /// Saves into the user's folder. Shows no UI.
    @discardableResult static func save(_ shot: Shot, appName: String? = nil, windowTitle: String? = nil,
                                        folder: URL? = nil) -> URL? {
        guard let file = file(shot, as: AppSettings.shared.imageFormat) else { return nil }
        let folder = folder ?? AppSettings.shared.saveFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = fileName(width: file.width, height: file.height, appName: appName, windowTitle: windowTitle)
        guard let url = writeUnique(file.data, name: name, ext: file.ext, in: folder) else { return nil }
        UserDefaults.standard.set(nextCounter, forKey: counterKey)
        return url
    }

    private static let counterKey = "saveCounter"
    /// The `{counter}` of the next saved file.
    private static var nextCounter: Int { UserDefaults.standard.integer(forKey: counterKey) + 1 }

    private static func fileName(width: Int, height: Int, appName: String? = nil, windowTitle: String? = nil) -> String {
        let values = FilenameTemplate.Values(app: appName, title: windowTitle, width: width, height: height, counter: nextCounter)
        return FilenameTemplate.name(AppSettings.shared.filenameTemplate, values)
    }

    /// Never replaces an existing file: adds " 2", " 3", and so on.
    nonisolated static func writeUnique(_ data: Data, name: String, ext: String, in folder: URL) -> URL? {
        for number in 1...999 {
            let url = folder.appendingPathComponent(number == 1 ? name : "\(name) \(number)").appendingPathExtension(ext)
            do {
                try data.write(to: url, options: .withoutOverwriting)
                return url
            } catch CocoaError.fileWriteFileExists {
                continue
            } catch {
                return nil
            }
        }
        return nil
    }

    static func saveAs(_ shot: Shot, from window: NSWindow?) {
        let settings = AppSettings.shared
        let picker = FormatPicker(initial: settings.imageFormat)
        let panel = NSSavePanel()
        panel.directoryURL = settings.saveFolder
        panel.nameFieldStringValue = fileName(width: Int(shot.frame.width), height: Int(shot.frame.height))
        panel.accessoryView = picker.view
        picker.attach(to: panel)
        present(panel, from: window) {
            guard let url = panel.url, let file = file(shot, as: picker.format) else { return }
            do { try file.data.write(to: url, options: .atomic) }
            catch { Toast.show(String(localized: "Could not save"), detail: error.localizedDescription, symbol: "exclamationmark.triangle") }
        }
    }

    /// Temporary file for drag and drop and sharing.
    static func temporaryFile(_ shot: Shot) -> URL? {
        guard let file = file(shot, as: AppSettings.shared.imageFormat) else { return nil }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Karecik/\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return writeUnique(file.data, name: fileName(width: file.width, height: file.height), ext: file.ext, in: folder)
    }

    /// One page, the picture as large as the paper allows but never enlarged.
    static func print(_ shot: Shot, from window: NSWindow?) {
        guard let image = ShotRenderer.export(shot) else { return }
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.orientation = image.width > image.height ? .landscape : .portrait
        info.horizontalPagination = .fit
        info.verticalPagination = .fit
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true
        let size = NSSize(width: CGFloat(image.width) / shot.scale, height: CGFloat(image.height) / shot.scale)
        let view = NSImageView(frame: NSRect(origin: .zero, size: size))
        view.image = NSImage(cgImage: image, size: size)
        view.imageScaling = .scaleProportionallyUpOrDown
        let operation = NSPrintOperation(view: view, printInfo: info)
        if let window {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }

    /// Uploads to the user's own storage and copies the link. The only network code in the app.
    static func upload(_ shot: Shot) async throws -> URL {
        let settings = AppSettings.shared
        guard settings.uploadKind != .off else { throw UploadError.off }
        guard let file = encode(shot) else { throw CocoaError(.fileWriteUnknown) }
        let type = Upload.contentType(ext: file.ext)
        let name = Upload.randomName(ext: file.ext)
        let link: URL
        if settings.uploadKind == .s3 {
            let target = S3Target(endpoint: settings.s3Endpoint, region: settings.s3Region, bucket: settings.s3Bucket,
                                  accessKey: settings.s3AccessKey, secretKey: SecretStore.shared.get("s3Secret") ?? "",
                                  publicBaseURL: settings.s3PublicBaseURL)
            let put = try target.put(file.data, key: name, contentType: type)
            _ = try await send(put.request)
            link = put.link
        } else {
            let target = CustomTarget(url: settings.customUploadURL, token: SecretStore.shared.get("customToken") ?? "")
            link = try CustomTarget.link(from: try await send(target.post(file.data, filename: name, contentType: type)))
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link.absoluteString, forType: .string)
        return link
    }

    private static func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request, delegate: SecureRedirects())
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw UploadError.badResponse }
        guard (200..<300).contains(status) else {
            throw UploadError.server(status, String(decoding: data.prefix(200), as: UTF8.self))
        }
        return data
    }

    /// Two-frame before and after GIF.
    static func saveComparisonGIF(before: CGImage, after: CGImage, from window: NSWindow?) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.gif]
        panel.directoryURL = AppSettings.shared.saveFolder
        panel.nameFieldStringValue = String(localized: "Before and after")
        present(panel, from: window) {
            guard let url = panel.url else { return }
            Task {
                let data = await Task.detached { comparisonGIF(before: before, after: after) }.value
                if let data, (try? data.write(to: url, options: .atomic)) != nil {
                    Toast.show(String(localized: "Saved"), detail: url.lastPathComponent, symbol: "checkmark")
                } else {
                    Toast.show(String(localized: "Could not save"), symbol: "exclamationmark.triangle")
                }
            }
        }
    }

    /// Both frames take the size of `before`; `after` is fitted into it.
    nonisolated static func comparisonGIF(before: CGImage, after: CGImage, seconds: Double = 0.9) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, 2, nil) else { return nil }
        CGImageDestinationSetProperties(destination, [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0],
        ] as CFDictionary)
        let frame = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: seconds]] as CFDictionary
        let size = CGSize(width: before.width, height: before.height)
        for image in [before, after] {
            guard let ctx = ImageCoding.context(width: before.width, height: before.height) else { return nil }
            let fit = min(size.width / CGFloat(image.width), size.height / CGFloat(image.height))
            let drawn = CGSize(width: CGFloat(image.width) * fit, height: CGFloat(image.height) * fit)
            ctx.draw(image, in: CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2,
                                       width: drawn.width, height: drawn.height))
            guard let page = ctx.makeImage() else { return nil }
            CGImageDestinationAddImage(destination, page, frame)
        }
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    private static func present(_ panel: NSSavePanel, from window: NSWindow?, save: @escaping () -> Void) {
        if let window {
            panel.beginSheetModal(for: window) { response in
                MainActor.assumeIsolated { if response == .OK { save() } }
            }
        } else {
            NSApp.activate()
            if panel.runModal() == .OK { save() }
        }
    }
}

/// The format popup under the save panel's fields.
private final class FormatPicker: NSObject {
    private static let choices: [(AppSettings.ImageFormat, String, UTType)] = [
        (.png, "PNG", .png), (.jpeg, "JPEG", .jpeg), (.heic, "HEIC", .heic),
    ]
    private let popup = NSPopUpButton()
    private weak var panel: NSSavePanel?
    let view: NSView

    var format: AppSettings.ImageFormat { Self.choices[max(popup.indexOfSelectedItem, 0)].0 }

    init(initial: AppSettings.ImageFormat) {
        popup.addItems(withTitles: Self.choices.map(\.1))
        popup.selectItem(at: Self.choices.firstIndex { $0.0 == initial } ?? 0)
        let row = NSStackView(views: [NSTextField(labelWithString: String(localized: "Format:")), popup])
        row.edgeInsets = NSEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
        row.frame.size = row.fittingSize
        view = row
        super.init()
        popup.target = self
        popup.action = #selector(changed)
    }

    func attach(to panel: NSSavePanel) {
        self.panel = panel
        changed()
    }

    @objc private func changed() {
        panel?.allowedContentTypes = [Self.choices[max(popup.indexOfSelectedItem, 0)].2]
    }
}

private final class SecureRedirects: NSObject, URLSessionTaskDelegate {
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                                newRequest request: URLRequest) async -> URLRequest? {
        request.url?.scheme == "https" ? request : nil
    }
}
