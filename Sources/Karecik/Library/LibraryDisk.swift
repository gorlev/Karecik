import CoreGraphics
import Foundation
import KarecikKit

/// The library on disk: one folder per capture, every file written atomically.
///
///     <root>/<id>/base.png shot.json thumb.jpg meta.json assets/<id>.png
nonisolated struct LibraryDisk: Sendable {
    static let thumbnailSide: CGFloat = 640

    let root: URL

    private struct Document: Codable {
        var scale: CGFloat
        var crop: CGRect?
        var annotations: [Annotation]
        var backdrop: Backdrop?
    }

    func folder(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    func baseURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("base.png") }
    func thumbnailURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("thumb.jpg") }
    private func metaURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("meta.json") }
    private func documentURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("shot.json") }
    private func assetsURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("assets", isDirectory: true) }

    /// Metadata only, newest first. Folders that do not read back are left alone and skipped.
    func items() -> [LibraryItem] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.compactMap { name -> LibraryItem? in
            guard let id = UUID(uuidString: name),
                  let data = try? Data(contentsOf: metaURL(id)),
                  let item = try? JSONDecoder().decode(LibraryItem.self, from: data),
                  item.id == id, FileManager.default.fileExists(atPath: baseURL(id).path) else { return nil }
            return item
        }
        .sorted { $0.date > $1.date }
    }

    func create(_ item: LibraryItem, shot: Shot) throws {
        try FileManager.default.createDirectory(at: folder(item.id), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try write(shot, id: item.id, includingBase: true)
        // Last, so a half written folder is never listed.
        try write(item)
    }

    func write(_ item: LibraryItem) throws {
        // A deleted item must not come back because a late text result arrives.
        guard FileManager.default.fileExists(atPath: folder(item.id).path) else { return }
        try JSONEncoder().encode(item).write(to: metaURL(item.id), options: .atomic)
    }

    func write(_ shot: Shot, id: UUID, includingBase: Bool) throws {
        // Removed by someone else, for example in Finder. Saying nothing would lose the edits.
        guard FileManager.default.fileExists(atPath: folder(id).path) else { throw CocoaError(.fileNoSuchFile) }
        if includingBase {
            try png(shot.base, dpi: 72 * shot.scale).write(to: baseURL(id), options: .atomic)
        }
        if !shot.assets.isEmpty {
            try FileManager.default.createDirectory(at: assetsURL(id), withIntermediateDirectories: true)
            for (asset, image) in shot.assets {
                let url = assetsURL(id).appendingPathComponent("\(asset.uuidString).png")
                // An asset never changes under its id.
                if !FileManager.default.fileExists(atPath: url.path) { try png(image).write(to: url, options: .atomic) }
            }
        }
        let document = Document(scale: shot.scale, crop: shot.crop, annotations: shot.annotations, backdrop: shot.backdrop)
        try JSONEncoder().encode(document).write(to: documentURL(id), options: .atomic)
        let picture = ShotRenderer.export(shot) ?? shot.base
        let paper = CGColor(srgbRed: 0.93, green: 0.93, blue: 0.94, alpha: 1)
        if let small = ImageCoding.resized(picture, maxSide: Self.thumbnailSide, background: paper),
           let data = ImageCoding.data(small, type: .jpeg, quality: 0.82) {
            try data.write(to: thumbnailURL(id), options: .atomic)
        }
    }

    /// A damaged document still gives the picture back, without its annotations.
    func shot(_ item: LibraryItem) -> Shot? {
        guard let base = ImageCoding.load(baseURL(item.id))?.image else { return nil }
        var shot = Shot(base: base, scale: item.scale)
        guard let data = try? Data(contentsOf: documentURL(item.id)),
              let document = try? JSONDecoder().decode(Document.self, from: data) else { return shot }
        shot.scale = document.scale
        shot.crop = document.crop
        shot.annotations = document.annotations
        shot.backdrop = document.backdrop
        let files = (try? FileManager.default.contentsOfDirectory(at: assetsURL(item.id), includingPropertiesForKeys: nil)) ?? []
        for file in files {
            if let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
               let image = ImageCoding.load(file)?.image {
                shot.assets[id] = image
            }
        }
        return shot
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: folder(id))
    }

    private func png(_ image: CGImage, dpi: CGFloat = 72) throws -> Data {
        guard let data = ImageCoding.data(image, type: .png, dpi: dpi) else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}
