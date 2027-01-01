import Foundation

/// What one use of a skill is made of, worked out from the averages in a report.
nonisolated struct Volley {
    struct Number { var source: String; var amount: Double; var isCritical: Bool }
    private struct Shot { var source: String; var amount: Double; var chance: Double; var critical: Double; var critMultiplier: Double }

    private var shots: [Shot] = []
    private(set) var average = 0.0

    /// How often an item goes off per hit, before luck and stacks. Anything missing lands on every use.
    private static let chances = ["atg-missile-mk-1": 0.1, "sticky-bomb": 0.05, "ukulele": 0.25, "polylute": 0.25, "sentient-meat-hook": 0.17, "molten-perforator": 0.1, "charged-perforator": 0.1, "electric-boomerang": 0.15, "sauteed-worms": 0.1, "needletick": 0.1, "runic-lens": 0.06]
    /// Items on a timer, in seconds.
    private static let cooldowns = ["kjaros-band": 10.0, "runalds-band": 10, "singularity-band": 20]

    init(_ report: Report) {
        average = report.sources.reduce(0) { $0 + $1.value } * report.cycle
        let procs = report.hits.reduce(0) { $0 + $1.count * min(1, $1.proc) }
        for source in report.sources {
            let expected = source.value * report.cycle
            if source.id == "skill" {
                addSkill(expected, hits: report.hits, crit: report.crit, critMultiplier: report.critMult)
                continue
            }
            var chance = 1.0
            if let perHit = Self.chances[source.id] {
                chance = 1 - pow(1 - min(0.95, perHit * Double(Self.stacks(source.id, in: report.build))), max(1, procs))
            } else if let seconds = Self.cooldowns[source.id] {
                chance = min(1, report.cycle / seconds)
            }
            shots.append(Shot(source: source.id, amount: expected / chance / (1 + report.crit * (report.critMult - 1)), chance: chance, critical: report.crit, critMultiplier: report.critMult))
        }
    }

    /// Only these two roll more often with more copies. The rest hit harder instead.
    private static func stacks(_ id: String, in build: Build) -> Int { ["sticky-bomb", "needletick"].contains(id) ? max(1, build.items[id] ?? 1) : 1 }

    private mutating func addSkill(_ expected: Double, hits: [Report.Hit], crit: Double, critMultiplier: Double) {
        struct Part { var each, count, chance, multiplier: Double }
        let parts = hits.compactMap { hit -> Part? in
            guard hit.count > 0, let each = hit.normal ?? hit.critical else { return nil }
            let chance = hit.normal == nil ? 0 : hit.critical == nil ? 0 : crit
            return Part(each: each, count: hit.count, chance: chance, multiplier: critMultiplier)
        }
        let total = parts.reduce(0) { $0 + $1.each * $1.count * (1 + $1.chance * ($1.multiplier - 1)) }
        guard total > 0 else {
            if expected > 0 { shots.append(Shot(source: "skill", amount: expected, chance: 1, critical: 0, critMultiplier: 1)) }
            return
        }
        for part in parts {
            // Skills with dozens of ticks show a handful of bigger numbers.
            let shown = min(10, max(1, part.count.rounded()))
            let amount = part.each * part.count / shown * expected / total
            for _ in 0..<Int(shown) { shots.append(Shot(source: "skill", amount: amount, chance: 1, critical: part.chance, critMultiplier: part.multiplier)) }
        }
    }

    func roll(using generator: inout some RandomNumberGenerator) -> [Number] {
        shots.compactMap { shot in
            guard Double.random(in: 0..<1, using: &generator) < shot.chance else { return nil }
            let isCritical = Double.random(in: 0..<1, using: &generator) < shot.critical
            return Number(source: shot.source, amount: shot.amount * (isCritical ? shot.critMultiplier : 1), isCritical: isCritical)
        }
    }
}
