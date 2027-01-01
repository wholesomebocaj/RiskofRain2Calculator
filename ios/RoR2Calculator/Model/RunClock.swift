import Foundation

/// How the game levels enemies up over a run. Formulas: https://riskofrain2.wiki.gg/wiki/Difficulty
nonisolated struct RunClock: Equatable {
    enum Difficulty: Int, CaseIterable, Identifiable, Codable, Sendable {
        case drizzle = 1, rainstorm, monsoon
        var id: Self { self }
        var name: LocalizedStringResource {
            switch self {
            case .drizzle: "Drizzle"
            case .rainstorm: "Rainstorm"
            case .monsoon: "Monsoon"
            }
        }
    }

    var difficulty = Difficulty.rainstorm
    var players = 1
    var minutes = 20.0
    /// How long you spend on each stage, which decides how many you've cleared.
    var pace = 5.0

    var stagesCleared: Int { Int(minutes / pace) }
    var enemyLevel: Int { enemyLevel(at: minutes) }

    func enemyLevel(at minutes: Double) -> Int { Self.enemyLevel(Self.coefficient(minutes: minutes, stages: Int(minutes / pace), difficulty: difficulty, players: players), players: players) }

    private static func playerFactor(_ players: Int) -> Double { 1 + 0.3 * Double(players - 1) }
    private static func timeFactor(_ difficulty: Difficulty, _ players: Int) -> Double { 0.0506 * Double(difficulty.rawValue) * pow(Double(players), 0.2) }

    /// When enemies reach a level if you stay on this stage. The formulas above, turned around.
    static func minutes(untilLevel level: Int, stages: Int, difficulty: Difficulty, players: Int) -> Double {
        let start = playerFactor(players)
        return ((start + 0.33 * Double(level - 1)) / pow(1.15, Double(stages)) - start) / timeFactor(difficulty, players)
    }

    static func coefficient(minutes: Double, stages: Int, difficulty: Difficulty, players: Int) -> Double {
        (playerFactor(players) + minutes * timeFactor(difficulty, players)) * pow(1.15, Double(stages))
    }

    static func enemyLevel(_ coefficient: Double, players: Int) -> Int { Int(min(99, 1 + (coefficient - playerFactor(players)) / 0.33)) }
}

/// A timer to run alongside the game. It keeps counting while the app is closed.
nonisolated struct RunTimer: Codable, Equatable {
    var difficulty = RunClock.Difficulty.rainstorm
    var players = 1
    var stages = 0
    /// Time from before the last pause.
    private(set) var banked: TimeInterval = 0
    private(set) var startedAt: Date?

    var isRunning: Bool { startedAt != nil }
    var hasStarted: Bool { isRunning || banked > 0 }

    func elapsed(at now: Date) -> TimeInterval { banked + (startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0) }
    mutating func start(at now: Date) { if startedAt == nil { startedAt = now } }
    mutating func pause(at now: Date) { banked = elapsed(at: now); startedAt = nil }

    func coefficient(at now: Date) -> Double { RunClock.coefficient(minutes: elapsed(at: now) / 60, stages: stages, difficulty: difficulty, players: players) }
    func enemyLevel(at now: Date) -> Int { RunClock.enemyLevel(coefficient(at: now), players: players) }

    /// How long until enemies gain a level, if you stay on this stage. Nil once they're as strong as they get.
    func untilNextLevel(at now: Date) -> TimeInterval? {
        let level = enemyLevel(at: now)
        guard level < 99 else { return nil }
        return max(0, RunClock.minutes(untilLevel: level + 1, stages: stages, difficulty: difficulty, players: players) * 60 - elapsed(at: now))
    }

    /// The names along the game's difficulty bar. Each covers one point of the coefficient above where the run began.
    static let names = ["Easy", "Normal", "Hard", "Very Hard", "Insane", "Impossible", "I SEE YOU", "I'M COMING FOR YOU", "HAHAHAHA"]
    func name(at now: Date) -> String {
        let risen = coefficient(at: now) - (1 + 0.3 * Double(players - 1))
        return Self.names[min(Self.names.count - 1, max(0, Int(risen)))]
    }
}
