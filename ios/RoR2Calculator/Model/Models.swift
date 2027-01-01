import Foundation

/// A situational option: a switch, a stack count, or a named choice.
nonisolated enum Setting: Codable, Hashable, Sendable {
    case on(Bool), number(Double), text(String)

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Bool.self) { self = .on(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else { self = .text(try c.decode(String.self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .on(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .text(let v): try c.encode(v)
        }
    }
}

/// The same shape as a build in js/state.js, which checks and repairs it on every calculation.
nonisolated struct Build: Codable, Hashable, Sendable {
    nonisolated struct Target: Codable, Hashable, Sendable {
        var enemy = "stone-titan"
        var level = 10
        var elite = "none"
        var count = 1
        var health = "fight"
    }

    var survivor = "commando"
    var level = 10
    var items: [String: Int] = [:]
    var equipment: String?
    var skill: String? = "double-tap"
    var options: [String: Setting] = [:]
    var conditions: [String: Setting] = [:]
    var target = Target()

    var itemCount: Int { items.values.reduce(0, +) }
}

nonisolated struct Catalog: Decodable, Sendable {
    nonisolated struct Named: Decodable, Identifiable, Hashable, Sendable { let id, name: String }
    nonisolated struct Item: Decodable, Identifiable, Hashable, Sendable { let id, name, rarity: String; let modelled: Bool; let text: String }
    nonisolated struct Enemy: Decodable, Identifiable, Hashable, Sendable { let id, name: String; let boss: Bool }
    nonisolated struct Equipment: Decodable, Identifiable, Hashable, Sendable { let id, name, text: String }

    var survivors: [Named] = []
    var items: [Item] = []
    var enemies: [Enemy] = []
    var elites: [Named] = []
    var equipment: [Equipment] = []

    private enum CodingKeys: CodingKey { case survivors, items, enemies, elites, equipment }
    private(set) var itemsByID: [String: Item] = [:]

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        survivors = try c.decode([Named].self, forKey: .survivors)
        items = try c.decode([Item].self, forKey: .items)
        enemies = try c.decode([Enemy].self, forKey: .enemies)
        elites = try c.decode([Named].self, forKey: .elites)
        equipment = try c.decode([Equipment].self, forKey: .equipment)
        itemsByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
    }
}

/// What the engine says about a build. Produced by `evaluate` in tools/bridge.js.
nonisolated struct Report: Decodable, Sendable {
    nonisolated struct Source: Decodable, Identifiable, Hashable, Sendable { let id, name: String; let icon: String?; let value: Double }
    nonisolated struct Hit: Decodable, Identifiable, Hashable, Sendable {
        let id: Int
        let label: String
        let count, percent, proc: Double
        let normal, critical: Double?
    }
    nonisolated struct Multiplier: Decodable, Hashable, Sendable { let label: String; let value: Double }
    nonisolated struct Kill: Decodable, Identifiable, Hashable, Sendable { let id, name: String; let damage: Double; let note: String }
    nonisolated struct Skill: Decodable, Identifiable, Hashable, Sendable { let id, name, slot, icon: String }
    nonisolated struct Control: Decodable, Identifiable, Hashable, Sendable {
        nonisolated enum Kind: String, Decodable, Sendable { case toggle, slider, choice }
        let id, label: String
        let kind: Kind
        let on: Bool?
        let min, max, step, number: Double?
        let choices: [Catalog.Named]?
        let text: String?
        /// The item or equipment this belongs to.
        let icon: String?
    }

    let build: Build
    let link, skillName: String
    let notes: [String]
    let dps, groupDps: Double
    let enemies: Int
    let perUse, cycle: Double
    let ttk: Double?
    let targetHealth, damage, crit, critMult, attackSpeed: Double
    let sources: [Source]
    let hits: [Hit]
    let multipliers: [Multiplier]
    let onKill: [Kill]
    let skills: [Skill]
    let survivorOptions, skillOptions, conditions: [Control]
    let effects: [String: String]

    /// The number builds are compared by: everything hit when there is a crowd.
    var headline: Double { enemies > 1 ? groupDps : dps }
}

/// Answers from tools/lab.js.
nonisolated struct Pick: Decodable, Hashable, Sendable { let id: String; let build: Build; let dps: Double; let ttk: Double? }
nonisolated struct Summary: Decodable, Hashable, Sendable { let build: Build; let dps: Double; let ttk: Double?; let skillName: String }
nonisolated struct SurvivorBest: Decodable, Identifiable, Hashable, Sendable { let id, skill, skillName, icon: String; let dps: Double }
nonisolated struct BossTime: Decodable, Identifiable, Hashable, Sendable { let id, name: String; let ttk: Double? }
nonisolated struct Worth: Decodable, Identifiable, Hashable, Sendable { let id: String; let count: Int; let one, all: Double }
nonisolated struct Loot: Decodable, Hashable, Sendable { let survivor: String; let found: [String] }

nonisolated struct Suggestion: Decodable, Identifiable, Hashable, Sendable { let id: String; let gain: Double; let converts: Bool }

nonisolated struct EliteTime: Decodable, Identifiable, Hashable, Sendable { let id, name: String; let ttk: Double? }
nonisolated struct WhatIf: Decodable, Identifiable, Hashable, Sendable { let value: Int; let dps: Double; var id: Int { value } }
nonisolated struct Printer: Decodable, Hashable, Sendable {
    nonisolated struct Option: Decodable, Identifiable, Hashable, Sendable { let id: String; let build: Build; let dps: Double }
    let count: Int
    let now: Double
    let options: [Option]
}
nonisolated struct Tip: Decodable, Identifiable, Hashable, Sendable { let id: Int; let icon, text: String }
nonisolated struct Draft: Decodable, Hashable, Sendable { let build: Build; let offers: [[String]] }
nonisolated struct DraftRival: Decodable, Hashable, Sendable { let picks: [String]; let dps: Double }
nonisolated struct Starter: Decodable, Identifiable, Hashable, Sendable { let name, about: String; let build: Build; let dps: Double; var id: String { name } }

nonisolated struct Toughness: Decodable, Hashable, Sendable {
    nonisolated struct Options: Encodable, Hashable, Sendable {
        /// Nothing has hit you for seven seconds.
        var rested = false
        var sprinting = false
        /// How strong the attack is: 1 is 100% damage.
        var strength = 1.0
    }
    nonisolated struct Gain: Decodable, Identifiable, Hashable, Sendable { let id: String; let gain: Double }
    let health, shield, armor, regen, block, plates, hit, taken, hits: Double
    let better: [Gain]
}
nonisolated struct EnemyFacts: Decodable, Identifiable, Hashable, Sendable { let id, name: String; let boss: Bool; let health, armor, damage: Double }
nonisolated struct SurvivorFacts: Decodable, Identifiable, Hashable, Sendable { let id, name: String; let health, regen, damage, armor, speed: Double }
nonisolated struct ChestOdds: Decodable, Hashable, Sendable { let common, uncommon, legendary, anyLegendary, item: Double }
nonisolated struct ItemList: Decodable, Hashable, Sendable { let build: Build; let unknown: Int }

nonisolated struct SavedBuild: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var build: Build
    // Optional, so builds saved before these existed still open.
    var note: String?
    var isPinned: Bool?
}

/// A file of saved builds, to keep safe or move to another device.
nonisolated struct Backup: Codable, Sendable { var version = 1; var builds: [SavedBuild]; var runs: [RunEntry]? }
