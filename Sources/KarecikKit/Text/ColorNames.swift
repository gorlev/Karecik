import Foundation

/// Plain English names for colors, by the nearest entry in a small spread-out list.
public enum ColorNames {
    public static func name(for color: RGBA) -> String {
        let lab = OKLab(color)
        return entries.min { $0.lab.distance(to: lab) < $1.lab.distance(to: lab) }?.name ?? ""
    }

    private static let entries: [(name: String, lab: OKLab)] = list.map { ($0.0, OKLab(RGBA(hex: $0.1))) }

    static let list: [(String, UInt32)] = [
        // Neutrals
        ("White", 0xFFFFFF), ("Snow", 0xF7F9FB), ("Pearl", 0xECEDEF), ("Silver", 0xC8CBD0), ("Light gray", 0xDADCE0),
        ("Ash", 0xB0B3B8), ("Gray", 0x8C8F94), ("Dove gray", 0x9C9A97), ("Dim gray", 0x6B6E73), ("Slate gray", 0x5B6675), ("Graphite", 0x4A4C50),
        ("Charcoal", 0x34363A), ("Ink", 0x1C1E22), ("Black", 0x000000), ("Ivory", 0xFFFDF0), ("Bone", 0xE6E0D2),
        ("Stone", 0xA8A296), ("Taupe", 0x7D7268), ("Soot", 0x292624), ("Steel", 0x8795A5), ("Mist", 0xDCE5EC),
        // Reds
        ("Red", 0xF01E1E), ("Crimson", 0xC8102E), ("Scarlet", 0xFF3414), ("Ruby", 0xA3123A), ("Maroon", 0x6E1423),
        ("Oxblood", 0x470D14), ("Brick", 0xA8402E), ("Rust", 0xB5491B), ("Rosewood", 0x7A3B3F), ("Coral", 0xFF7257),
        ("Salmon", 0xFA9484), ("Blush", 0xF6D0CC), ("Terracotta", 0xCB6B4B), ("Watermelon", 0xF44E63), ("Dusty rose", 0xC58A8C),
        // Oranges and browns
        ("Ember", 0xFF4F1F), ("Orange", 0xFF8412), ("Tangerine", 0xFF9C3A), ("Pumpkin", 0xE56A12), ("Copper", 0xB66E3C),
        ("Apricot", 0xFFBE85), ("Peach", 0xFFD7B5), ("Cinnamon", 0x93532B), ("Brown", 0x6F4322), ("Chestnut", 0x5A2E1C),
        ("Chocolate", 0x3D2314), ("Espresso", 0x261710), ("Caramel", 0xC68A45), ("Tan", 0xCDAA7D), ("Sand", 0xDEC9A0), ("Camel", 0xAD8656),
        ("Coffee", 0x5D4A3C), ("Walnut", 0x7C6048),
        // Yellows
        ("Yellow", 0xFFE81A), ("Lemon", 0xFFF35C), ("Gold", 0xE8B40E), ("Amber", 0xFFC21A), ("Mustard", 0xC79A1C),
        ("Butter", 0xFFF0A3), ("Cream", 0xFFF6D9), ("Honey", 0xE89F1E), ("Ochre", 0xB3791F), ("Bronze", 0x8A6420),
        ("Khaki", 0xBDB277), ("Straw", 0xE6D57E), ("Dark olive", 0x474A1D), ("Umber", 0x57431A),
        // Greens
        ("Olive", 0x7B7F24), ("Chartreuse", 0xC6F01E), ("Lime", 0x8EE01C), ("Pear", 0xCDD94A), ("Moss", 0x6A7F3C),
        ("Avocado", 0x54691C), ("Sage", 0xA5B694), ("Pistachio", 0xBFDC94), ("Tea green", 0xDCEFC8), ("Grass", 0x55A62A),
        ("Green", 0x16A034), ("Neon green", 0x2CF53A), ("Fern", 0x4F8A4C), ("Forest", 0x1D5A2B), ("Pine", 0x143D28),
        ("Emerald", 0x12B76A), ("Jade", 0x1D9A6C), ("Spring green", 0x3DF09A), ("Mint", 0xA3F0CB), ("Pale mint", 0xDCF8EA),
        ("Seafoam", 0x7CD6B0), ("Eucalyptus", 0x6E9C86), ("Sea green", 0x2B7D5B), ("Dark green", 0x0D2A19), ("Lichen", 0x8A9A80),
        // Teals and cyans
        ("Teal", 0x12827E), ("Deep teal", 0x0B5054), ("Petrol", 0x0E3A45), ("Turquoise", 0x26CDBE), ("Aqua", 0x5CF0E6),
        ("Cyan", 0x14D8F5), ("Ice", 0xD2F4F8), ("Powder blue", 0xAEDCE6), ("Lagoon", 0x1BA3B5), ("Verdigris", 0x5AA6A2),
        ("Cadet", 0x5C8792),
        // Blues
        ("Sky", 0x74C5F7), ("Light blue", 0xBBDDF9), ("Azure", 0x1A9BF0), ("Blue", 0x1D6BF2), ("Pure blue", 0x0A18F5),
        ("Cobalt", 0x1548B8), ("Royal blue", 0x3A5BE0), ("Navy", 0x14235C), ("Midnight", 0x0D142E), ("Denim", 0x35649B),
        ("Ocean", 0x0F6CA3), ("Steel blue", 0x5B8DBB), ("Cornflower", 0x6D9AF2), ("Periwinkle", 0xA3AEF5), ("Prussian", 0x123F66),
        ("Slate blue", 0x5D66A8), ("Dusk", 0x3B4668), ("Alice blue", 0xDDEDFF),
        // Purples
        ("Indigo", 0x4A2BC9), ("Violet", 0x7A3CF0), ("Purple", 0x8E24B8), ("Amethyst", 0x9F6BDB), ("Lavender", 0xC9B6F5),
        ("Lilac", 0xD9B5E3), ("Thistle", 0xE9DDF6), ("Grape", 0x5C2A85), ("Aubergine", 0x3A1642), ("Plum", 0x7D2B6B),
        ("Orchid", 0xD673DB), ("Mauve", 0xA9839F), ("Dark violet", 0x2A1563), ("Heather", 0x8F82AE), ("Mulberry", 0x5A3150),
        // Pinks
        ("Magenta", 0xF01EDC), ("Fuchsia", 0xD63AF9), ("Hot pink", 0xFF4BA3), ("Pink", 0xFF9EC7), ("Baby pink", 0xFFD0E0),
        ("Rose", 0xF23B72), ("Raspberry", 0xC41E5E), ("Cerise", 0xDD2288), ("Bubblegum", 0xF78CDC), ("Wine", 0x5E1537), ("Burgundy", 0x851B4A),
    ]
}
