import Foundation

/// File names built from a template such as "{app} {date} at {time}".
public enum FilenameTemplate {
    public struct Values: Sendable {
        public var date: Date
        public var app: String?
        public var title: String?
        /// Pixels of the saved picture.
        public var width: Int
        public var height: Int
        public var counter: Int
        public init(date: Date = Date(), app: String? = nil, title: String? = nil, width: Int = 0, height: Int = 0, counter: Int = 1) {
            self.date = date; self.app = app; self.title = title; self.width = width; self.height = height; self.counter = counter
        }
    }

    public enum Token: String, CaseIterable, Sendable, Identifiable {
        case date, time, year, month, day, hour, minute, second, app, title, width, height, counter, random
        public var id: String { rawValue }
        /// As typed in a template: "{date}".
        public var placeholder: String { "{\(rawValue)}" }
        /// What the token looks like in a file name, for settings.
        public var sample: String { FilenameTemplate.value(self, FilenameTemplate.sampleValues, .current) }
    }

    public static let sampleValues = Values(date: Date(timeIntervalSince1970: 1_772_359_325), app: "Safari", title: "Apricot orchard",
                                            width: 1280, height: 800, counter: 7)

    /// The template without a token, and without the gap it leaves.
    public static func removing(_ token: Token, from template: String) -> String {
        template.replacingOccurrences(of: token.placeholder, with: "", options: .caseInsensitive)
            .split(separator: " ").joined(separator: " ")
    }

    /// Deleting the closing brace of a token deletes the whole token, so nobody is left with "{dat".
    public static func afterEdit(from old: String, to new: String) -> String {
        guard new.count == old.count - 1 else { return new }
        let kept = new.commonPrefix(with: old)
        guard old == kept + "}" + new.dropFirst(kept.count), let open = kept.lastIndex(of: "{"),
              Token(rawValue: kept[kept.index(after: open)...].lowercased()) != nil else { return new }
        return String(kept[..<open] + new.dropFirst(kept.count))
    }

    /// A name without extension that every common file system accepts. Unknown tokens stay as they are.
    public static func name(_ template: String, _ values: Values, timeZone: TimeZone = .current) -> String {
        var result = "", rest = Substring(template)
        while let open = rest.firstIndex(of: "{") {
            result += rest[..<open]
            guard let close = rest[open...].firstIndex(of: "}") else { break }
            if let token = Token(rawValue: rest[rest.index(after: open)..<close].lowercased()) {
                result += value(token, values, timeZone)
            } else {
                result += rest[open...close]
            }
            rest = rest[rest.index(after: close)...]
        }
        result += rest
        let clean = sanitized(result)
        return clean.isEmpty ? "Karecik" : clean
    }

    /// Replaces what file systems reject, tidies the gaps empty tokens leave, and limits the length.
    public static func sanitized(_ name: String) -> String {
        var s = ""
        for u in name.unicodeScalars {
            switch u {
            case "/", "\\", ":", "|": s += "-"
            case "?", "*", "\"", "<", ">": continue
            default:
                if CharacterSet.controlCharacters.contains(u) || CharacterSet.newlines.contains(u) { s += " " } else { s.unicodeScalars.append(u) }
            }
        }
        s = s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        s = s.replacingOccurrences(of: "([-_]) (?=[-_])", with: "", options: .regularExpression)
        // A leading dot hides the file, trailing dots and separators are leftovers.
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: ". -_"))
        // 255 bytes is the limit. This leaves room for " 2" and an extension.
        while s.utf8.count > 200 { s.removeLast() }
        return s.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    }

    private static func value(_ token: Token, _ v: Values, _ zone: TimeZone) -> String {
        switch token {
        case .date: formatted(v.date, "yyyy-MM-dd", zone)
        case .time: formatted(v.date, "HH.mm.ss", zone)
        case .year: formatted(v.date, "yyyy", zone)
        case .month: formatted(v.date, "MM", zone)
        case .day: formatted(v.date, "dd", zone)
        case .hour: formatted(v.date, "HH", zone)
        case .minute: formatted(v.date, "mm", zone)
        case .second: formatted(v.date, "ss", zone)
        case .app: v.app ?? ""
        // Long page titles would push everything else out of the name.
        case .title: String((v.title ?? "").prefix(80))
        case .width: String(v.width)
        case .height: String(v.height)
        case .counter: String(format: "%03d", v.counter)
        case .random: String((0..<6).compactMap { _ in "abcdefghjkmnpqrstuvwxyz23456789".randomElement() })
        }
    }

    private static func formatted(_ date: Date, _ format: String, _ zone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone
        f.dateFormat = format
        return f.string(from: date)
    }
}
