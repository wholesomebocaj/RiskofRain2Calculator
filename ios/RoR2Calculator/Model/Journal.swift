import Foundation

/// One finished run, for the run log.
nonisolated struct RunEntry: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var date = Date.now
    var survivor = "commando"
    var difficulty = RunClock.Difficulty.rainstorm
    var hasWon = false
    var minutes = 30
    var stages = 5
    var note = ""
    /// What you were carrying, if it was logged from the run timer.
    var build: Build?
}

/// What a set of runs adds up to.
nonisolated struct RunRecord: Equatable, Sendable {
    var runs = 0, wins = 0, minutes = 0
    /// Wins in a row, up to the latest run.
    var streak = 0
    var fastestWin: Int?
    var winRate: Double { runs == 0 ? 0 : Double(wins) / Double(runs) }

    init(_ entries: [RunEntry]) {
        let newestFirst = entries.sorted { $0.date > $1.date }
        runs = entries.count
        wins = entries.count(where: \.hasWon)
        minutes = entries.reduce(0) { $0 + $1.minutes }
        streak = newestFirst.prefix(while: \.hasWon).count
        fastestWin = entries.filter(\.hasWon).map(\.minutes).min()
    }
}

/// A build you're trying to put together in the game, and what has turned up so far.
nonisolated struct ShoppingList: Codable, Hashable, Sendable {
    let name: String
    let goal: Build
    private(set) var found: [String: Int] = [:]

    init(name: String, goal: Build) { self.name = name; self.goal = goal }

    var foundCount: Int { found.values.reduce(0, +) }
    var isDone: Bool { foundCount == goal.itemCount }
    func count(_ id: String) -> Int { found[id] ?? 0 }
    /// Keeps to what the goal asks for.
    mutating func add(_ id: String, _ delta: Int) {
        let count = min(goal.items[id] ?? 0, max(0, count(id) + delta))
        found[id] = count > 0 ? count : nil
    }
    /// The goal with only what you have so far.
    var buildSoFar: Build { var build = goal; build.items = found; return build }
}

/// Everything that has come out of the chest opener.
nonisolated struct ChestHistory: Codable, Hashable, Sendable {
    private(set) var found: [String: Int] = [:]
    private(set) var opened = 0
    private(set) var gold = 0
    /// Chests since the last legendary item.
    private(set) var drought = 0

    mutating func add(_ id: String, isLegendary: Bool, cost: Int) {
        found[id, default: 0] += 1
        opened += 1
        gold += cost
        drought = isLegendary ? 0 : drought + 1
    }
}

/// Chances of something happening when you hit things. Rules: https://riskofrain2.wiki.gg/wiki/Luck
nonisolated struct HitOdds: Equatable {
    var chance = 0.1
    var proc = 1.0
    var luck = 0
    var hits = 10.0

    /// Luck gives failed rolls more tries. Bad luck makes successes roll again.
    var perHit: Double {
        let p = min(1, max(0, chance * proc))
        return luck >= 0 ? 1 - pow(1 - p, Double(luck + 1)) : pow(p, Double(1 - luck))
    }
    var atLeastOnce: Double { 1 - pow(1 - perHit, hits) }
    var averageWait: Double? { perHit > 0 ? 1 / perHit : nil }
    /// Hits needed to be this sure it has happened.
    func hits(toBe sure: Double) -> Double? {
        guard perHit > 0 else { return nil }
        return perHit >= 1 ? 1 : max(1, (log(1 - sure) / log(1 - perHit) - 1e-9).rounded(.up))
    }
}
