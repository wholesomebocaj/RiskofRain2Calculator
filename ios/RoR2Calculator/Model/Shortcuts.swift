import AppIntents
import Observation

/// Lets Siri, Spotlight and the Action button open a tool.
@MainActor @Observable
final class Navigator {
    static let shared = Navigator()
    var request: Tool?
    /// Set to show the Results tab.
    var wantsResults = false
}

extension Tool: AppEnum {
    nonisolated static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tool"
    nonisolated static let caseDisplayRepresentations: [Tool: DisplayRepresentation] = [
        .autoBuild: "Auto-build", .fakeRun: "Fake run", .range: "Shooting range", .guess: "Which is better?", .scrap: "Scrap helper",
        .survivors: "Survivor ranking", .bosses: "Boss times", .clock: "Run clock", .saved: "Build rankings",
        .goal: "Goal finder", .printer: "3D printer", .starters: "Starter builds", .timer: "Run timer", .elites: "Elite check", .whatIf: "What if?",
        .duel: "Build duel", .draft: "Draft", .roulette: "Run roulette", .nameItem: "Name that item",
        .toughness: "Toughness", .enemyBook: "Enemy book", .survivorBook: "Survivor book", .luck: "Luck calculator", .chestOdds: "Chest odds",
        .shopping: "Shopping list", .runLog: "Run log", .tierList: "Tier list", .chests: "Chest opener", .pairs: "Pairs",
    ]
}

struct OpenTool: AppIntent {
    static let title: LocalizedStringResource = "Open a tool"
    static let description = IntentDescription("Opens one of the calculator's tools.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "Tool") var tool: Tool

    init() {}
    init(_ tool: Tool) { self.tool = tool }

    @MainActor func perform() async throws -> some IntentResult {
        Navigator.shared.request = tool
        return .result()
    }
}

/// Answers out loud, without opening the app.
struct AskDamage: AppIntent {
    static let title: LocalizedStringResource = "How much damage does my build do?"
    static let description = IntentDescription("Says the damage per second of the build you have open.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let build = UserDefaults.standard.data(forKey: "build").flatMap { try? JSONDecoder().decode(Build.self, from: $0) } ?? Build()
        let engine = Engine()
        let summary = try await engine.summary(build)
        let catalog = try await engine.catalog()
        let survivor = catalog.survivors.first { $0.id == summary.build.survivor }?.name ?? ""
        let target = catalog.enemies.first { $0.id == summary.build.target.enemy }?.name ?? ""
        guard let time = summary.ttk else { return .result(dialog: "\(survivor)'s \(summary.skillName) does no damage to \(target).") }
        return .result(dialog: "\(survivor)'s \(summary.skillName) does \(summary.dps.damage) damage per second, and kills \(target) \(time.killPhrase).")
    }
}

struct AskEnemyLevel: AppIntent {
    static let title: LocalizedStringResource = "What level are the enemies?"
    static let description = IntentDescription("Uses the run timer to say what level enemies are right now.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let timer = UserDefaults.standard.data(forKey: "timer").flatMap { try? JSONDecoder().decode(RunTimer.self, from: $0) } ?? RunTimer()
        guard timer.hasStarted else { return .result(dialog: "The run timer isn't going. Start it in the app when your run begins.") }
        return .result(dialog: "Enemies are level \(timer.enemyLevel(at: .now)).")
    }
}

struct AskNextItem: AppIntent {
    static let title: LocalizedStringResource = "What should I pick up next?"
    static let description = IntentDescription("Names the most useful common, uncommon and legendary item for the build you have open.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let build = UserDefaults.standard.data(forKey: "build").flatMap { try? JSONDecoder().decode(Build.self, from: $0) } ?? Build()
        let engine = Engine()
        let items = try await engine.catalog().itemsByID
        var best: [String] = []
        for tier in ["common", "uncommon", "legendary"] {
            if let pick = try await engine.pick(build, tiers: [tier]), let item = items[pick.id] { best.append("\(item.name) from the \(tier) items") }
        }
        guard !best.isEmpty else { return .result(dialog: "Nothing would add damage to this build.") }
        return .result(dialog: "Look for \(best.formatted(.list(type: .or))).")
    }
}

struct CalculatorShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenTool(.fakeRun), phrases: ["Start a fake run in \(.applicationName)"], shortTitle: "Fake run", systemImageName: "dice.fill")
        AppShortcut(intent: OpenTool(.range), phrases: ["Open the shooting range in \(.applicationName)"], shortTitle: "Shooting range", systemImageName: "scope")
        AppShortcut(intent: OpenTool(.timer), phrases: ["Open the run timer in \(.applicationName)"], shortTitle: "Run timer", systemImageName: "stopwatch.fill")
        AppShortcut(intent: AskDamage(), phrases: ["How much damage does my \(.applicationName) build do", "What's my damage in \(.applicationName)"], shortTitle: "My damage", systemImageName: "bolt.fill")
        AppShortcut(intent: AskEnemyLevel(), phrases: ["What level are the enemies in \(.applicationName)"], shortTitle: "Enemy level", systemImageName: "chart.line.uptrend.xyaxis")
        AppShortcut(intent: AskNextItem(), phrases: ["What should I pick up next in \(.applicationName)", "What's my best next item in \(.applicationName)"], shortTitle: "Next item", systemImageName: "plus.diamond.fill")
    }
}
