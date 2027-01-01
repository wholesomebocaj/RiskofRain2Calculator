import Foundation

/// How the game levels enemies up over a run. Formulas: https://riskofrain2.wiki.gg/wiki/Difficulty
nonisolated struct RunClock: Equatable {
    enum Difficulty: Int, CaseIterable, Identifiable {
        case drizzle = 1, rainstorm, monsoon
        var id: Self { self }
    }

    var difficulty = Difficulty.rainstorm
    var players = 1
    var minutes = 20.0
    /// How long you spend on each stage, which decides how many you've cleared.
    var pace = 5.0

    var stagesCleared: Int { Int(minutes / pace) }
    var enemyLevel: Int { enemyLevel(at: minutes) }

    func enemyLevel(at minutes: Double) -> Int {
        let playerFactor = 1 + 0.3 * Double(players - 1)
        let timeFactor = 0.0506 * Double(difficulty.rawValue) * pow(Double(players), 0.2)
        let coefficient = (playerFactor + minutes * timeFactor) * pow(1.15, (minutes / pace).rounded(.down))
        return Int(min(99, 1 + (coefficient - playerFactor) / 0.33))
    }
}
