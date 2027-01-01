import AppIntents
import Observation

/// Lets Siri, Spotlight and the Action button open a tool.
@MainActor @Observable
final class Navigator {
    static let shared = Navigator()
    var request: Tool?
}

extension Tool: AppEnum {
    nonisolated static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tool"
    nonisolated static let caseDisplayRepresentations: [Tool: DisplayRepresentation] = [
        .autoBuild: "Auto-build", .fakeRun: "Fake run", .range: "Shooting range", .guess: "Which is better?", .scrap: "Scrap helper",
        .survivors: "Survivor ranking", .bosses: "Boss times", .clock: "Run clock", .saved: "Build rankings",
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

struct CalculatorShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenTool(.fakeRun), phrases: ["Start a fake run in \(.applicationName)"], shortTitle: "Fake run", systemImageName: "dice.fill")
        AppShortcut(intent: OpenTool(.range), phrases: ["Open the shooting range in \(.applicationName)"], shortTitle: "Shooting range", systemImageName: "scope")
        AppShortcut(intent: OpenTool(.clock), phrases: ["Open the run clock in \(.applicationName)"], shortTitle: "Run clock", systemImageName: "clock.fill")
    }
}
