import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static let ground = Color(hex: 0x0B0E14)
    static let sheet = Color(hex: 0x141922)
    static let up = Color(hex: 0x7ED07E)
    static let down = Color(hex: 0xFF9184)
    static let equipment = Color(hex: 0xF39A45)

    /// The whole app takes on the colour of the chosen survivor. All are light enough for black text on top.
    static func survivor(_ id: String) -> Color { Color(hex: survivors[id] ?? 0xF2B64A) }
    private static let survivors: [String: UInt32] = [
        "commando": 0xF2B64A, "huntress": 0xFF6B7E, "bandit": 0x5BD6C8, "mul-t": 0xDDD24E, "engineer": 0xAF85FA, "artificer": 0xE3E1D3,
        "mercenary": 0x62A8FF, "rex": 0xA6CC62, "loader": 0xE8C98F, "acrid": 0xB4E24C, "captain": 0x8FB4F5, "railgunner": 0xFF7566,
        "void-fiend": 0xCE86FF, "seeker": 0xEDC38C, "false-son": 0xFFAE52, "chef": 0xFF7D72, "operator": 0x59D99C, "drifter": 0xFF9F45,
        "enforcer": 0x8C9EFF, "acolyte": 0xF0A3B4, "heretic": 0xFF6A62,
    ]
}

enum Tier: String, CaseIterable, Identifiable {
    case common, uncommon, legendary, boss, lunar, void, meal, hallowed
    var id: Self { self }
    var name: LocalizedStringKey {
        switch self {
        case .common: "Common"
        case .uncommon: "Uncommon"
        case .legendary: "Legendary"
        case .boss: "Boss"
        case .lunar: "Lunar"
        case .void: "Void"
        case .meal: "Meal"
        case .hallowed: "Hallowed"
        }
    }
    var color: Color {
        switch self {
        case .common: Color(hex: 0xD5DBE3)
        case .uncommon: Color(hex: 0x82D65C)
        case .legendary: Color(hex: 0xF27A63)
        case .boss: Color(hex: 0xECD44E)
        case .lunar: Color(hex: 0x62B8F7)
        case .void: Color(hex: 0xE08BD3)
        case .meal: Color(hex: 0xEBA456)
        case .hallowed: Color(hex: 0xF3E3A1)
        }
    }
}

extension Catalog.Item {
    var color: Color { Tier(rawValue: rarity)?.color ?? .gray }
}

extension Double {
    /// Damage numbers: one decimal when small, grouped digits, then 1.23M.
    var damage: String {
        if self >= 1e15 { return formatted(.number.notation(.scientific).precision(.significantDigits(3))) }
        if self >= 1e6 { return formatted(.number.notation(.compactName).precision(.significantDigits(4))) }
        return formatted(.number.precision(.fractionLength(0...(self < 100 ? 1 : 0))))
    }
    var percent: String { formatted(.percent.precision(.fractionLength(0...(abs(self) < 1 ? 1 : 0)))) }
    var signedPercent: String { formatted(.percent.precision(.fractionLength(0...(abs(self) < 1 ? 1 : 0))).sign(strategy: .always(includingZero: false))) }
    var multiplier: String { "×" + formatted(.number.precision(.fractionLength(0...2))) }
    /// For the middle of a sentence: "kills it in 4.2 s", "kills it instantly".
    var killPhrase: String { self < 0.05 ? "instantly" : self < 3600 ? "in \(seconds)" : "in over an hour" }
    var seconds: String {
        if self < 0.05 { return "Instant" }
        if self < 60 { return formatted(.number.precision(.fractionLength(1))) + " s" }
        if self < 3600 { return Duration.seconds(self).formatted(.units(allowed: [.minutes, .seconds], width: .narrow)) }
        return "Over an hour"
    }
}

/// The website's icons (the repo's `icons` folder), e.g. "items/crowbar".
enum GameIcon {
    static func image(_ path: String) -> UIImage? { UIImage(named: "icons/\(path).webp") }
}
