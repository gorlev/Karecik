import Darwin
import Foundation

/// Finds personal and secret data in recognized text, so it can be hidden with one click.
/// Everything with a checksum is verified, to keep ordinary numbers untouched.
public enum SensitivePatterns {
    public enum Kind: String, CaseIterable, Sendable {
        case email, phone, creditCard, iban, ipAddress, turkishID, secret
    }
    public struct Match: Equatable, Sendable {
        public let kind: Kind
        public let range: Range<String.Index>
    }

    /// Matches in reading order, without overlaps.
    public static func matches(in text: String) -> [Match] {
        var found: [Match] = []
        // Strict kinds first: they win where two kinds claim the same characters.
        for rule in rules {
            for result in rule.regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let group = result.numberOfRanges > 1 && result.range(at: 1).location != NSNotFound ? 1 : 0
                guard let range = Range(result.range(at: group), in: text), !range.isEmpty,
                      !found.contains(where: { $0.range.overlaps(range) }), rule.check(String(text[range])) else { continue }
                found.append(Match(kind: rule.kind, range: range))
            }
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    // MARK: Rules

    private struct Rule: @unchecked Sendable {
        let kind: Kind
        let regex: NSRegularExpression
        let check: (String) -> Bool
        init(_ kind: Kind, _ pattern: String, check: @escaping (String) -> Bool = { _ in true }) {
            self.kind = kind; self.check = check
            // The patterns are constants, covered by tests.
            regex = try! NSRegularExpression(pattern: pattern)
        }
    }

    private static let rules: [Rule] = [
        Rule(.secret, #"-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(?:-----END [A-Z ]*PRIVATE KEY-----|\z)"#),
        // JSON Web Tokens
        Rule(.secret, #"\beyJ[\w-]{8,}\.[\w-]{8,}(?:\.[\w-]*)?"#),
        // Keys with a well-known beginning
        Rule(.secret, #"\b(?:sk|pk|rk)[-_](?:(?:live|test|proj|ant|or|svcacct|admin)[-_])?[A-Za-z0-9_-]{16,}"#, check: mixesDigitsAndLetters),
        Rule(.secret, #"\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\w{20,}|glpat-[\w-]{16,}|xox[abeoprs]-[\w-]{10,}|npm_[A-Za-z0-9]{30,}|hf_[A-Za-z0-9]{24,}|whsec_[A-Za-z0-9]{20,}|dop_v1_[a-f0-9]{40,})"#),
        Rule(.secret, #"\b(?:(?:AKIA|ASIA)[A-Z0-9]{16}|AIza[\w-]{35}|SG\.[\w-]{16,}\.[\w-]{16,})(?![\w-])"#),
        Rule(.secret, #"\b[Bb]earer\s+([A-Za-z0-9._~+/-]{16,}=*)"#),
        // password=…, "api_key": "…"
        Rule(.secret, #"(?i)(?:\b|_)(?:api[-_ ]?key|secret(?:[-_ ]?(?:access[-_ ]?)?key)?|access[-_ ]?token|auth[-_ ]?token|refresh[-_ ]?token|client[-_ ]?secret|token|password|passwd|pwd|parola|şifre)["']?\s*[:=]\s*["']?([^\s"',;<>]{6,})"#, check: looksLikeValue),
        Rule(.email, #"(?<![\w.+-])[A-Za-z0-9](?:[\w.%+-]{0,62}[\w%+-])?@(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,18}\b"#),
        Rule(.iban, #"(?<![A-Za-z0-9])[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,3})?(?![A-Za-z0-9])"#, check: isIBAN),
        Rule(.creditCard, #"(?<![\d.,-])\d(?:[ -]?\d){12,18}(?![\d-]|[.,]\d)"#, check: isCard),
        Rule(.turkishID, #"(?<![\d.,+-])[1-9]\d{10}(?![\d-]|[.,]\d)"#, check: isTurkishID),
        Rule(.ipAddress, #"(?<![\d.vV]|[Vv]ersion )(?:\d{1,3}\.){3}\d{1,3}(?!\d|\.\d)"#, check: isIPv4),
        Rule(.ipAddress, #"(?<![\w:.])[0-9A-Fa-f]{0,4}(?::[0-9A-Fa-f]{0,4}){2,7}(?![\w:])"#, check: isIPv6),
        // International: +90 532 123 45 67
        Rule(.phone, #"(?<![\w+])\+[1-9]\d{0,2}[ .-]?(?:\(\d{1,4}\)[ .-]?)?\d(?:[ .-]?\d){5,12}(?![\d-]|[.,]\d)"#, check: { (8...15).contains(digits($0).count) }),
        // Turkish: 0532 123 45 67, (0212) 123 45 67, 532 123 45 67
        Rule(.phone, #"(?<![\w.,+-])(?:\(?0[ ]?\(?[2-5]\d{2}\)?[ .-]?\d{3}[ .-]?\d{2}[ .-]?\d{2}|\(?5\d{2}\)?[ .-]\d{3}[ .-]\d{2}[ .-]?\d{2})(?![\d-]|[.,]\d)"#),
        // North American: (415) 555-0132, 415-555-0132
        Rule(.phone, #"(?<![\w.,+-])(?:1[ .-])?(?:\([2-9]\d{2}\) ?|[2-9]\d{2}[.-])[2-9]\d{2}[ .-]\d{4}(?![\d-]|[.,]\d)"#),
    ]

    // MARK: Checks

    private static func digits(_ s: String) -> [Int] { s.compactMap { $0.isASCII ? $0.wholeNumberValue : nil } }

    private static func mixesDigitsAndLetters(_ s: String) -> Bool { s.contains(where: \.isNumber) && s.contains(where: \.isLetter) }

    /// Values, not code: "token = getToken()" and "password: string" hide nothing.
    private static func looksLikeValue(_ s: String) -> Bool {
        guard !s.contains(where: { "(){}[]$".contains($0) }) else { return false }
        if s.allSatisfy({ "•*·●xX.".contains($0) }) { return false }
        return s.contains(where: \.isNumber) || s.contains(where: { "!@#%^&*_+-=/".contains($0) }) && s.count >= 8
    }

    static func isCard(_ s: String) -> Bool {
        let d = digits(s)
        guard d.count >= 13, let first = d.first, (2...6).contains(first), Set(d).count > 1 else { return false }
        let sum = d.reversed().enumerated().reduce(0) { total, item in
            let v = item.offset % 2 == 1 ? item.element * 2 : item.element
            return total + (v > 9 ? v - 9 : v)
        }
        return sum % 10 == 0
    }

    static func isIBAN(_ s: String) -> Bool {
        let c = s.filter { !$0.isWhitespace }
        guard (15...34).contains(c.count) else { return false }
        if c.hasPrefix("TR"), c.count != 26 { return false }
        var remainder = 0
        for character in c.dropFirst(4) + c.prefix(4) {
            guard let v = Int(String(character), radix: 36) else { return false }
            remainder = (remainder * (v > 9 ? 100 : 10) + v) % 97
        }
        return remainder == 1
    }

    static func isTurkishID(_ s: String) -> Bool {
        let d = digits(s)
        guard d.count == 11, d[0] != 0 else { return false }
        let odd = d[0] + d[2] + d[4] + d[6] + d[8], even = d[1] + d[3] + d[5] + d[7]
        return ((odd * 7 - even) % 10 + 10) % 10 == d[9] && d[..<10].reduce(0, +) % 10 == d[10]
    }

    private static func isIPv4(_ s: String) -> Bool {
        let parts = s.split(separator: ".")
        return parts.allSatisfy { $0.count == 1 || !$0.hasPrefix("0") } && parts.compactMap { UInt8($0) }.count == 4
    }

    private static func isIPv6(_ s: String) -> Bool {
        var address = in6_addr()
        // Short forms like "a::b" are more often code than addresses.
        return s.contains(where: \.isNumber) && s.split(separator: ":").count >= 3 && inet_pton(AF_INET6, s, &address) == 1
    }
}
