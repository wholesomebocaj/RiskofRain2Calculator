import SwiftUI

enum Tool: String, CaseIterable, Identifiable, Sendable {
    case autoBuild, goal, scrap, printer, starters, timer, clock
    case survivors, bosses, elites, whatIf, saved, duel
    case range, draft, fakeRun, roulette, guess, nameItem
    case toughness, enemyBook, survivorBook, luck, chestOdds, shopping, runLog, tierList, chests, pairs
    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .autoBuild: "Auto-build"
        case .fakeRun: "Fake run"
        case .range: "Shooting range"
        case .guess: "Which is better?"
        case .scrap: "Scrap helper"
        case .survivors: "Survivor ranking"
        case .bosses: "Boss times"
        case .clock: "Run clock"
        case .saved: "Build rankings"
        case .goal: "Goal finder"
        case .printer: "3D printer"
        case .starters: "Starter builds"
        case .timer: "Run timer"
        case .elites: "Elite check"
        case .whatIf: "What if?"
        case .duel: "Build duel"
        case .draft: "Draft"
        case .roulette: "Run roulette"
        case .nameItem: "Name that item"
        case .toughness: "Toughness"
        case .enemyBook: "Enemy book"
        case .survivorBook: "Survivor book"
        case .luck: "Luck calculator"
        case .chestOdds: "Chest odds"
        case .shopping: "Shopping list"
        case .runLog: "Run log"
        case .tierList: "Tier list"
        case .chests: "Chest opener"
        case .pairs: "Pairs"
        }
    }
    var about: LocalizedStringResource {
        switch self {
        case .autoBuild: "Find the strongest items for this skill, one pickup at a time."
        case .fakeRun: "Open a run's worth of chests with the real odds and see what you get."
        case .range: "Hit something and watch the numbers fly."
        case .guess: "Two items, one pick. How long can you keep a streak?"
        case .scrap: "See which items do the work and which to feed to a scrapper."
        case .survivors: "Hand these items to everyone and see who does the most with them."
        case .bosses: "How long every boss lasts against this build."
        case .clock: "What level enemies will be later in a run, and whether you'll keep up."
        case .saved: "Put your saved builds up against the same target."
        case .goal: "How many more items until you can kill this in time."
        case .printer: "What you'd gain by printing a whole tier into one item."
        case .starters: "Eight ready-made builds, each around one idea."
        case .timer: "Run it while you play. It knows what level the enemies are."
        case .elites: "How much longer each kind of elite takes to kill."
        case .whatIf: "See your damage at every level and against any crowd."
        case .duel: "Two builds side by side, number by number."
        case .draft: "Ten picks to beat the computer, with a new draft every day."
        case .roulette: "Can't decide? Spin for a survivor, a difficulty and a rule."
        case .nameItem: "Name the item from its outline."
        case .toughness: "How many hits you can take, and what would help."
        case .enemyBook: "Health, armor and damage for every enemy at any level."
        case .survivorBook: "Compare every survivor before they pick anything up."
        case .luck: "What a chance really comes to with procs and clovers."
        case .chestOdds: "What to expect from the chests on a stage."
        case .shopping: "Tick off a build as you find its items."
        case .runLog: "Write down your runs and watch your win rate."
        case .tierList: "Rank survivors and items from S to D, then share it."
        case .chests: "Open endless chests and try to find every item."
        case .pairs: "Find the matching items."
        }
    }
    /// A picture from the game.
    var art: String {
        switch self {
        case .autoBuild: "items/brilliant-behemoth"
        case .fakeRun: "items/57-leaf-clover"
        case .range: "enemies/beetle"
        case .guess: "items/chance-doll"
        case .scrap: "items/rusted-key"
        case .survivors: "survivors/mercenary"
        case .bosses: "enemies/mithrix"
        case .clock: "items/delicate-watch"
        case .saved: "items/war-horn"
        case .goal: "items/crowbar"
        case .printer: "items/substandard-duplicator"
        case .starters: "items/bundle-of-fireworks"
        case .timer: "items/chronobauble"
        case .elites: "items/wake-of-vultures"
        case .whatIf: "items/focused-convergence"
        case .duel: "survivors/bandit"
        case .draft: "items/bottled-chaos"
        case .roulette: "items/eulogy-zero"
        case .nameItem: "items/warped-echo"
        case .toughness: "items/tougher-times"
        case .enemyBook: "enemies/lemurian"
        case .survivorBook: "survivors/loader"
        case .luck: "items/purity"
        case .chestOdds: "items/sale-star"
        case .shopping: "items/shipping-request-form"
        case .runLog: "items/ghors-tome"
        case .tierList: "items/brittle-crown"
        case .chests: "items/encrusted-key"
        case .pairs: "items/happiest-mask"
        }
    }
}

struct ToolsView: View {
    @Environment(Store.self) private var store
    @State private var search = ""
    /// Tool names with spaces between them.
    @AppStorage("pinnedTools") private var pinnedNames = ""

    private var pins: Set<Tool> { Set(pinnedNames.split(separator: " ").compactMap { Tool(rawValue: String($0)) }) }

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                if search.isEmpty {
                    let pinned = Tool.allCases.filter(pins.contains)
                    if !pinned.isEmpty { section("Pinned", pinned) }
                    section("Plan", [.autoBuild, .goal, .starters, .toughness])
                    section("During a run", [.timer, .shopping, .scrap, .printer, .clock, .runLog])
                    section("Compare", [.survivors, .bosses, .elites, .whatIf, .saved, .duel])
                    section("Look up", [.enemyBook, .survivorBook, .luck, .chestOdds])
                    section("Mess about", [.range, .draft, .fakeRun, .chests, .tierList, .roulette, .guess, .nameItem, .pairs])
                    Footnote("Hold a tool to pin it to the top.")
                } else {
                    let found = Tool.allCases.filter { String(localized: $0.title).localizedStandardContains(search) || String(localized: $0.about).localizedStandardContains(search) }
                    if found.isEmpty { ContentUnavailableView.search(text: search) } else { section("Found", found) }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .screenBackground(store.build.survivor)
        .navigationTitle("Tools")
        .searchable(text: $search, prompt: "Search tools")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            ToolbarItemGroup {
                UndoButton()
                SettingsButton()
            }
        }
        .navigationDestination(for: Tool.self) { ToolScreen(tool: $0) }
    }

    private func section(_ title: LocalizedStringKey, _ tools: [Tool]) -> some View {
        Block(title) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 10)], spacing: 10) {
                ForEach(tools) { tool in
                    ToolCard(tool: tool).contextMenu {
                        let isPinned = pins.contains(tool)
                        Button(isPinned ? "Unpin" : "Pin to the top", systemImage: isPinned ? "pin.slash" : "pin") {
                            withAnimation(.snappy) { pinnedNames = pins.symmetricDifference([tool]).map(\.rawValue).sorted().joined(separator: " ") }
                        }
                    }
                }
            }
        }
    }
}

private struct ToolCard: View {
    let tool: Tool

    var body: some View {
        NavigationLink(value: tool) {
            HStack(spacing: 14) {
                GameArt(path: tool.art).frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(tool.title).display(.title3)
                    Text(tool.about).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .panel(padding: 14)
            .contentShape(.rect)
        }
        .buttonStyle(TileButtonStyle())
    }
}

private struct ToolScreen: View {
    let tool: Tool
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                switch tool {
                case .autoBuild: AutoBuildTool()
                case .fakeRun: FakeRunTool()
                case .range: RangeTool()
                case .guess: GuessTool()
                case .scrap: ScrapTool()
                case .survivors: SurvivorsTool()
                case .bosses: BossesTool()
                case .clock: ClockTool()
                case .saved: SavedTool()
                case .goal: GoalTool()
                case .printer: PrinterTool()
                case .starters: StartersTool()
                case .timer: TimerTool()
                case .elites: ElitesTool()
                case .whatIf: WhatIfTool()
                case .duel: DuelTool()
                case .draft: DraftTool()
                case .roulette: RouletteTool()
                case .nameItem: NameItemTool()
                case .toughness: ToughnessTool()
                case .enemyBook: EnemyBookTool()
                case .survivorBook: SurvivorBookTool()
                case .luck: LuckTool()
                case .chestOdds: ChestOddsTool()
                case .shopping: ShoppingTool()
                case .runLog: RunLogTool()
                case .tierList: TierListTool()
                case .chests: ChestsTool()
                case .pairs: PairsTool()
                }
            }
            .padding()
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .screenBackground(store.build.survivor)
        .navigationTitle(Text(tool.title))
        .toolbarTitleDisplayMode(.inline)
        .toolbar { UndoButton() }
    }
}

// MARK: Shared pieces

/// Which build a tool is talking about.
struct BuildLine: View {
    @Environment(Store.self) private var store

    var body: some View {
        HStack(spacing: 12) {
            GameArt(path: "survivors/\(store.build.survivor)").frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 1) {
                Text("\(store.name(ofSurvivor: store.build.survivor)), \(store.report?.skillName ?? "")").font(.subheadline.weight(.semibold))
                Text("^[\(store.build.itemCount) item](inflect: true), level \(store.build.level)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\((store.report?.headline ?? 0).damage) DPS").display(.title3).monospacedDigit().foregroundStyle(.tint).contentTransition(.numericText())
        }
        .panel(padding: 12)
        .accessibilityElement(children: .combine)
    }
}

/// A line in a ranking: picture, name, number and a bar.
struct RankRow: View {
    let icon: String
    let title: String
    let detail: String?
    let value: String
    let fraction: Double
    let color: Color
    var isCurrent = false

    var body: some View {
        HStack(spacing: 12) {
            GameArt(path: icon).frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).fontWeight(isCurrent ? .bold : .regular)
                        if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Text(value).display(.headline).monospacedDigit()
                }
                Bar(fraction: fraction)
            }
        }
        .tint(color)
        .padding(10)
        .background(.white.opacity(isCurrent ? 0.09 : 0), in: .rect(cornerRadius: 14))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

/// Items with their counts, in the order given.
struct ItemPile: View {
    let items: [(item: Catalog.Item, count: Int)]
    @ScaledMetric private var tile = 46.0

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tile), spacing: 9)], alignment: .leading, spacing: 11) {
            ForEach(items, id: \.item.id) { entry in
                ItemArt(id: entry.item.id, name: entry.item.name, color: entry.item.color, size: tile)
                    .overlay(alignment: .bottomTrailing) { if entry.count > 1 { CountBadge(count: entry.count, color: entry.item.color).offset(x: 4, y: 4) } }
                    .accessibilityElement()
                    .accessibilityLabel("\(entry.item.name), \(entry.count)")
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }
}

struct WideButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) { Text(title).fontWeight(.semibold).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 36) }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
    }
}
