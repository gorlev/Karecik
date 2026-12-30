import Foundation
import KarecikKit

/// Names that come from KarecikKit in English. The English name is the key.
enum LocalizedName {
    /// Color names and backdrop presets live in their own table, `Colors.strings`.
    static func color(_ english: String) -> String {
        Bundle.main.localizedString(forKey: english, value: nil, table: "Colors")
    }

    static func grade(_ grade: ColorContrast.Grade) -> String {
        switch grade {
        case .fail: String(localized: "Fail")
        case .aaLarge: String(localized: "AA large")
        case .aa, .aaa: grade.rawValue
        }
    }
}
