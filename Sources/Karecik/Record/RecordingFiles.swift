import AVFoundation
import KarecikKit

/// Names, places, and formats of finished recordings.
nonisolated enum RecordingFiles {
    /// Private folder for one recording while it is being made.
    static func makeWorkFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("karecik-recording-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Moves a finished file to the user's folder. If that folder is gone or locked, it goes to
    /// Movies instead: a recording cannot be repeated.
    static func deliver(_ file: URL, to folder: URL, template: String, date: Date = Date()) throws -> URL {
        do { return try move(file, to: folder, template: template, date: date) } catch {
            let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0]
            return try move(file, to: movies, template: template, date: date)
        }
    }

    /// Discarding is one click, so it can be taken back from the Trash.
    static func trash(_ movie: URL, template: String, date: Date = Date()) throws {
        let named = try move(movie, to: movie.deletingLastPathComponent().appendingPathComponent("Discarded"), template: template, date: date)
        try FileManager.default.trashItem(at: named, resultingItemURL: nil)
    }

    private static func move(_ file: URL, to folder: URL, template: String, date: Date) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = name(template, date: date)
        var target = folder.appendingPathComponent(name).appendingPathExtension(file.pathExtension), count = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent("\(name) \(count)").appendingPathExtension(file.pathExtension)
            count += 1
        }
        try FileManager.default.moveItem(at: file, to: target)
        return target
    }

    static func name(_ template: String, date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        func text(_ format: String) -> String { formatter.dateFormat = format; return formatter.string(from: date) }
        var name = template.replacingOccurrences(of: "{date}", with: text("yyyy-MM-dd"))
            .replacingOccurrences(of: "{time}", with: text("HH.mm.ss"))
        // Tokens about a window have no meaning for a recording.
        name = name.replacingOccurrences(of: "\\{[^}]*\\}", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[/:]", with: "-", options: .regularExpression)
            .replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Karecik \(text("yyyy-MM-dd HH.mm.ss"))" : name
    }

    /// The file the user asked for, made from the recorded movie. The movie itself stays, for trimming.
    static func export(_ movie: URL, isGIF: Bool, range: CMTimeRange?, progress: (@Sendable (Double) -> Void)? = nil) async throws -> URL {
        let target = movie.deletingLastPathComponent().appendingPathComponent(UUID().uuidString).appendingPathExtension(isGIF ? "gif" : "mp4")
        if isGIF {
            try await MovieExport.gif(from: movie, to: target, range: range, progress: progress)
        } else if let range {
            try await MovieExport.trim(movie, to: range, into: target)
        } else {
            try FileManager.default.copyItem(at: movie, to: target)
        }
        return target
    }
}
