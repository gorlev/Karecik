import Foundation
import Testing
@testable import KarecikKit

@Suite struct ColorTextTests {
    let ember = RGBA(hex: 0xFF4F1F)

    @Test func writesEveryNotation() {
        #expect(ColorFormat.hex(ember) == "#FF4F1F" && ColorFormat.bareHex(ember) == "FF4F1F")
        #expect(ColorFormat.rgb(ember) == "rgb(255, 79, 31)" && ColorFormat.rgbValues(ember) == "255, 79, 31")
        #expect(ColorFormat.hsl(ember) == "hsl(13, 100%, 56%)" && ColorFormat.hsl(RGBA(0.5, 0.5, 0.5)) == "hsl(0, 0%, 50%)")
        #expect(ColorFormat.swiftUI(ember) == "Color(red: 1, green: 0.31, blue: 0.122)")
        #expect(ColorFormat.oklch(white) == "oklch(100% 0 0)" && ColorFormat.oklch(red) == "oklch(62.8% 0.258 29.2)")
        let half = RGBA(1, 0, 0, 0.5)
        #expect(ColorFormat.hex(half) == "#FF000080" && ColorFormat.rgb(half) == "rgba(255, 0, 0, 0.5)")
    }

    @Test func readsWhatItWrites() {
        for c in RGBA.palette + [RGBA(0.2, 0.4, 0.6, 0.5)] {
            for text in [ColorFormat.hex(c), ColorFormat.bareHex(c), ColorFormat.rgb(c), ColorFormat.oklch(c)] {
                #expect(ColorFormat.parse(text).map { close($0, c, 0.012) } == true, "\(text)")
            }
        }
        #expect(ColorFormat.parse("#f00") == red && ColorFormat.parse(" rgb(255 0 0 / 50%); ") == RGBA(1, 0, 0, 0.5))
        #expect(ColorFormat.parse("255, 0, 0") == red)
        for bad in ["", "#12", "hello", "rgb(300, 0, 0)", "rgb(1, 2)", "oklch(a b c)", "#gggggg"] { #expect(ColorFormat.parse(bad) == nil) }
    }

    @Test func contrast() {
        let gray = RGBA(hex: 0x888888)
        #expect(abs(ColorContrast.ratio(black, on: white) - 21) < 0.001 && ColorContrast.ratio(white, on: white) == 1)
        #expect(abs(ColorContrast.ratio(RGBA(hex: 0x767676), on: white) - 4.54) < 0.01)
        #expect(ColorContrast.grade(7) == .aaa && ColorContrast.grade(4.5) == .aa && ColorContrast.grade(3) == .aaLarge && ColorContrast.grade(2.9) == .fail)
        #expect(ColorContrast.grade(3, large: true) == .aa && ColorContrast.grade(4.5, large: true) == .aaa)
        // Reference values of the APCA 0.0.98G-4g test set.
        #expect(abs(ColorContrast.apca(gray, on: white) - 63.056) < 0.01 && abs(ColorContrast.apca(white, on: gray) + 68.541) < 0.01)
        #expect(abs(ColorContrast.apca(black, on: RGBA(hex: 0xAAAAAA)) - 58.146) < 0.01 && ColorContrast.apca(gray, on: gray) == 0)
    }

    @Test func names() {
        #expect((130...180).contains(ColorNames.list.count) && Set(ColorNames.list.map(\.0)).count == ColorNames.list.count)
        for (hex, name) in [(0xFFFFFF, "White"), (0x000000, "Black"), (0xFF4F1F, "Ember"), (0x808285, "Gray"), (0x14235A, "Navy"), (0x0000FF, "Pure blue")] {
            #expect(ColorNames.name(for: RGBA(hex: UInt32(hex))) == name)
        }
        // Entries keep their distance, so every name can come up.
        let labs = ColorNames.list.map { OKLab(RGBA(hex: $0.1)) }
        for i in labs.indices { for j in 0..<i where labs[i].distance(to: labs[j]) < 0.018 { Issue.record("\(ColorNames.list[i].0) and \(ColorNames.list[j].0)") } }
    }
}

@Suite struct FilenameTests {
    let values = FilenameTemplate.Values(date: Date(timeIntervalSince1970: 1_772_359_325), app: "Safari", title: "Docs: A/B test?", width: 1280, height: 800, counter: 7)
    func name(_ template: String) -> String { FilenameTemplate.name(template, values, timeZone: TimeZone(identifier: "UTC")!) }

    @Test func fillsTokens() {
        #expect(name("Karecik {date} at {time}") == "Karecik 2026-03-01 at 10.02.05")
        #expect(name("{year}{month}{day}_{hour}{minute}{second}") == "20260301_100205")
        #expect(name("{app} {width}x{height} #{counter}") == "Safari 1280x800 #007")
        #expect(name("{App} {nope} {") == "Safari {nope} {" && name("{random}").count == 6)
    }

    @Test func staysSafe() {
        #expect(name("{title}") == "Docs- A-B test" && name("../../etc") == "etc")
        #expect(FilenameTemplate.name("{app} - {title} - {date}", .init(date: values.date), timeZone: .gmt) == "2026-03-01")
        #expect(FilenameTemplate.name("{app}", .init()) == "Karecik" && FilenameTemplate.sanitized("a\nb\u{0}c") == "a b c")
        #expect(FilenameTemplate.sanitized(String(repeating: "ğ", count: 300)).utf8.count <= 200)
        #expect(FilenameTemplate.Token.allCases.allSatisfy { !$0.sample.isEmpty })
    }

    @Test func removesTokens() {
        #expect(FilenameTemplate.removing(.date, from: "Karecik {date} {time} {date} {time}") == "Karecik {time} {time}")
        #expect(FilenameTemplate.removing(.app, from: "{app}") == "")
    }

    @Test func deletingABraceDeletesTheToken() {
        func edit(_ old: String, _ new: String) -> String { FilenameTemplate.afterEdit(from: old, to: new) }
        #expect(edit("Karecik {date}", "Karecik {date") == "Karecik ")
        #expect(edit("{date} at {time}", "{date at {time}") == " at {time}")
        #expect(edit("{nope}", "{nope") == "{nope" && edit("abc", "ab") == "ab")
        // Typing and pasting are left alone.
        #expect(edit("{date", "{date}") == "{date}" && edit("{date}", "x") == "x")
    }
}

@Suite struct SensitiveTests {
    func found(_ text: String) -> [String] { SensitivePatterns.matches(in: text).map { "\($0.kind.rawValue): \(text[$0.range])" } }

    @Test func findsPersonalData() {
        #expect(found("Mail ayse.demir+tr@example.com.tr now.") == ["email: ayse.demir+tr@example.com.tr"])
        for number in ["+90 532 123 45 67", "0532 123 45 67", "(0212) 123 45 67", "05321234567", "(415) 555-0132", "415-555-0132", "+44 20 7946 0958", "+1 (415) 555-0132"] {
            #expect(found("Call \(number), please") == ["phone: \(number)"], "\(number)")
        }
        for card in ["4242 4242 4242 4242", "5555-5555-5555-4444", "378282246310005"] { #expect(found("Card \(card) ok") == ["creditCard: \(card)"]) }
        for iban in ["TR33 0006 1005 1978 6457 8413 26", "TR330006100519786457841326", "DE89 3704 0044 0532 0130 00", "GB82WEST12345698765432"] {
            #expect(found("IBAN: \(iban)") == ["iban: \(iban)"], "\(iban)")
        }
        #expect(found("TC 10000000146 kayıtlı") == ["turkishID: 10000000146"])
        #expect(found("ssh root@192.168.1.20 or 2001:db8::ff00:42:8329") == ["ipAddress: 192.168.1.20", "ipAddress: 2001:db8::ff00:42:8329"])
    }

    @Test func findsSecrets() {
        // Assembled here, so that scanners of public code do not mistake them for real keys.
        let body = "a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R8s9"
        for key in ["sk" + "-proj-" + body, "sk" + "_live_" + body, "gh" + "p_" + body, "AK" + "IA" + "ABCDEFGH12345678", "xo" + "xb-1234567890-abcdef",
                    "ey" + "JhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.abcDEF123_-x"] {
            #expect(found("export X \(key) # note") == ["secret: \(key)"], "\(key)")
        }
        #expect(found("Authorization: Bearer abcdef0123456789abcdef") == ["secret: abcdef0123456789abcdef"])
        #expect(found("DB_PASSWORD=hunter2!x") == ["secret: hunter2!x"] && found(#""api_key": "q8w7e6r5t4""#) == ["secret: q8w7e6r5t4"])
        #expect(found("parola: kedi1234") == ["secret: kedi1234"])
    }

    @Test func leavesOrdinaryTextAlone() {
        for text in ["2026-12-30 14:05:33", "Order 1234567890123456", "v1.2.3.4", "version 10.0.19.1", "Total 1,240.00 of 12.500,00", "12345678901",
                     "std::vector<int> a::b", "12:30:45", "commit 9fceb02d0ae598e95dc970b74767f19372d61af8", "token = getToken()", "password: string",
                     "Password: ••••••••", "10.12.2026 - 12.12.2026", "1920x1080 @ 60", "ISBN 978-3-16-148410-0", "999.1.2.3", "0000 0000 0000 0000",
                     "@example and me@home", "sk-learn-is-a-python-library", "scale 0.5321234567", "UUID 550e8400-e29b-41d4-a716-446655440000"] {
            #expect(found(text).isEmpty, "\(text) \(found(text))")
        }
    }

    @Test func rangesDoNotOverlapAndKeepOrder() {
        let text = "b@example.com 0532 123 45 67 a@example.com"
        let m = SensitivePatterns.matches(in: text)
        #expect(m.map(\.kind) == [.email, .phone, .email] && zip(m, m.dropFirst()).allSatisfy { $0.range.upperBound <= $1.range.lowerBound })
    }
}
