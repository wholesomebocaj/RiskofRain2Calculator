import SwiftUI

/// Runs alongside the game and says what level the enemies are right now.
struct TimerTool: View {
    @Environment(Store.self) private var store
    @AppStorage("keepsAwake") private var keepsAwake = false
    @State private var isResetting = false

    var body: some View {
        @Bindable var store = store
        TimelineView(.periodic(from: .now, by: 1)) { context in
            TimerFace(timer: store.timer, now: context.date) { level in store.edit { $0.target.level = level } }
        }
        HStack(spacing: 10) {
            Button { store.timer.isRunning ? store.timer.pause(at: .now) : store.timer.start(at: .now) } label: {
                Label(store.timer.isRunning ? "Pause" : store.timer.hasStarted ? "Carry on" : "Start", systemImage: store.timer.isRunning ? "pause.fill" : "play.fill")
                    .fontWeight(.semibold).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            Button { store.timer.stages += 1 } label: { Text("Next stage").fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 44) }
                .buttonStyle(.bordered)
                .disabled(!store.timer.hasStarted)
        }
        .buttonBorderShape(.capsule)
        .sensoryFeedback(.impact, trigger: store.timer.stages)
        .sensoryFeedback(.selection, trigger: store.timer.isRunning)
        VStack(spacing: 16) {
            DifficultyPicker(selection: $store.timer.difficulty)
            HStack {
                Text("Stages cleared").accessibilityHidden(true)
                Spacer()
                CountControl(name: "stage", count: store.timer.stages, range: 0...99) { store.timer.stages += $0 }
            }
            Divider()
            HStack {
                Text("Players").accessibilityHidden(true)
                Spacer()
                CountControl(name: "player", count: store.timer.players, range: 1...4) { store.timer.players += $0 }
            }
            Divider()
            Toggle("Keep the screen on", isOn: $keepsAwake)
        }
        .panel()
        Button("End this run", role: .destructive) { isResetting = true }
            .buttonStyle(.bordered).buttonBorderShape(.capsule)
            .disabled(!store.timer.hasStarted && store.timer.stages == 0)
            .confirmationDialog("End this run?", isPresented: $isResetting, titleVisibility: .visible) {
                Button("I won") { store.endRun(hasWon: true) }
                Button("I died") { store.endRun(hasWon: false) }
                Button("Don't log it", role: .destructive) { store.endRun(hasWon: nil) }
            } message: { Text("The timer goes back to zero. Wins and deaths go in your run log, with the build you have open.") }
        Footnote("Press Next stage each time you leave through the teleporter. The game's clock stops in the Bazaar Between Time, so pause here too. It keeps counting if you close the app.")
    }
}

private struct TimerFace: View {
    let timer: RunTimer
    let now: Date
    let setTarget: (Int) -> Void
    @Environment(Store.self) private var store

    var body: some View {
        let level = timer.enemyLevel(at: now)
        VStack(spacing: 4) {
            Text(timer.name(at: now)).display(.title2).foregroundStyle(.tint)
            Text(Duration.seconds(Int(timer.elapsed(at: now))).formatted(.time(pattern: timer.elapsed(at: now) >= 3600 ? .hourMinuteSecond : .minuteSecond)))
                .font(.system(size: 76, weight: .black)).fontWidth(.condensed).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text("Enemies are level \(level)").font(.headline).monospacedDigit().contentTransition(.numericText())
            if let wait = timer.untilNextLevel(at: now) {
                Text("Level \(level + 1) in \(Duration.seconds(Int(wait.rounded(.up))).formatted(.time(pattern: .minuteSecond)))").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
            Button("Use for your target") { setTarget(level) }
                .buttonStyle(.bordered).buttonBorderShape(.capsule).padding(.top, 10)
                .disabled(store.build.target.level == level)
        }
        .frame(maxWidth: .infinity)
        .panel()
        .animation(.snappy, value: level)
    }
}

struct DifficultyPicker: View {
    @Binding var selection: RunClock.Difficulty
    var body: some View {
        Picker("Difficulty", selection: $selection) { ForEach(RunClock.Difficulty.allCases) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
    }
}

/// What to feed a 3D printer, and what you'd want to come out.
struct PrinterTool: View {
    @Environment(Store.self) private var store
    @State private var tier = Tier.common
    @State private var answer: Printer?

    private struct Question: Equatable { let build: Build; let tier: Tier }

    var body: some View {
        BuildLine()
        Picker("Tier", selection: $tier) { ForEach([Tier.common, .uncommon, .legendary, .boss]) { Text($0.name).tag($0) } }
            .pickerStyle(.segmented)
            .task(id: Question(build: store.build, tier: tier)) {
                guard let found = try? await store.lab.printer(store.build, tier: tier.rawValue), !Task.isCancelled else { return }
                answer = found
            }
        if let answer {
            if answer.options.isEmpty {
                ContentUnavailableView("Nothing to print with", systemImage: "printer", description: Text("You aren't holding any items from this tier."))
            } else {
                let top = max(answer.options[0].dps, answer.now)
                Block("^[\(answer.count) item](inflect: true) turned into") {
                    VStack(spacing: 2) {
                        ForEach(answer.options) { option in
                            if let item = store.catalog.itemsByID[option.id] {
                                Button { store.load(option.build) } label: {
                                    RankRow(icon: "items/\(option.id)", title: item.name, detail: nil, value: (option.dps / answer.now - 1).signedPercent, fraction: option.dps / top, color: item.color, isCurrent: option.build == store.build)
                                }
                                .buttonStyle(TileButtonStyle())
                                .accessibilityHint("Swaps the whole tier for this item")
                            }
                        }
                    }
                    .panel(padding: 6)
                    .animation(.snappy, value: answer)
                    Footnote("What happens to your DPS if you print everything you hold from this tier into one item. Tap one to try it, and undo to go back.")
                }
            }
        } else {
            ProgressView()
        }
    }
}

/// The fewest pickups that get a kill under a chosen time.
struct GoalTool: View {
    @Environment(Store.self) private var store
    @State private var seconds = 10.0
    @State private var tiers: Set<Tier> = [.common, .uncommon, .legendary]
    @State private var run: Run?
    @State private var picks: [Pick] = []
    @State private var outcome: Outcome?

    private struct Run: Equatable { let id = UUID(); let build: Build; let seconds: Double; let tiers: [String] }
    private enum Outcome { case already, reached, tooFar }
    private static let limit = 60

    var body: some View {
        let target = store.catalog.enemies.first { $0.id == store.build.target.enemy }?.name ?? ""
        BuildLine()
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                HStack { Text("Kill \(target) in"); Spacer(); Text(seconds.seconds).display(.headline).monospacedDigit() }.accessibilityHidden(true)
                Slider(value: $seconds, in: 1...60, step: 1) { Text("Time to kill") }.accessibilityValue(Text(seconds.seconds))
            }
            LabeledContent("Right now", value: store.report?.ttk?.seconds ?? String(localized: "Never"))
            TierChips(selection: $tiers)
        }
        .panel()
        if run == nil {
            WideButton(title: "Work it out") { run = Run(build: store.build, seconds: seconds, tiers: tiers.map(\.rawValue)) }.disabled(tiers.isEmpty)
        } else {
            Button("Stop") { run = nil }.buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
        if let message {
            Text(message).display(.title2).multilineTextAlignment(.center)
        }
        if let last = picks.last {
            VStack(alignment: .leading, spacing: 14) {
                Text("Pick up, in this order").font(.subheadline).foregroundStyle(.secondary)
                ItemPile(items: PickPile.items(picks, in: store.catalog))
                Text("\(last.ttk?.seconds ?? "Never"), at \(last.dps.damage) DPS").monospacedDigit().contentTransition(.numericText())
            }
            .panel()
            .animation(.snappy, value: picks)
            WideButton(title: "Use this build") { store.load(last.build) }.disabled(store.build == last.build)
        }
        Footnote("Takes the most helpful item each time, on top of what you already hold.")
            .task(id: run) { await search() }
            .sensoryFeedback(.selection, trigger: picks.count)
    }

    private var message: LocalizedStringKey? {
        switch outcome {
        case .already: "You're already there."
        case .reached: "^[\(picks.count) more item](inflect: true) will do it."
        case .tooFar: "Not with these tiers. Here's how close you'd get."
        case nil: nil
        }
    }

    private func search() async {
        guard let run else { return }
        picks = []
        outcome = nil
        guard var now = try? await store.lab.summary(run.build) else { self.run = nil; return }
        if let time = now.ttk, time <= run.seconds { outcome = .already; self.run = nil; return }
        var result = Outcome.tooFar
        for _ in 0..<Self.limit {
            guard let pick = try? await store.lab.pick(now.build, tiers: run.tiers), !Task.isCancelled else { break }
            picks.append(pick)
            now = Summary(build: pick.build, dps: pick.dps, ttk: pick.ttk, skillName: now.skillName)
            if let time = pick.ttk, time <= run.seconds { result = .reached; break }
        }
        guard !Task.isCancelled else { return }
        outcome = result
        self.run = nil
    }
}

/// Items in the order they were first picked, with how many of each.
enum PickPile {
    static func items(_ picks: [Pick], in catalog: Catalog) -> [(item: Catalog.Item, count: Int)] {
        var order: [String] = [], counts: [String: Int] = [:]
        for pick in picks {
            if counts[pick.id] == nil { order.append(pick.id) }
            counts[pick.id, default: 0] += 1
        }
        return order.compactMap { id in catalog.itemsByID[id].map { ($0, counts[id] ?? 1) } }
    }
}

/// Ready-made builds, each around one idea.
struct StartersTool: View {
    @Environment(Store.self) private var store
    @State private var starters: [Starter] = []

    var body: some View {
        Footnote("Tap one to load it, then make it your own. Undo brings your old build back.")
            .task { starters = (try? await store.lab.starters()) ?? [] }
        if starters.isEmpty { ProgressView() }
        ForEach(starters) { starter in
            Button { store.load(starter.build) } label: { StarterCard(starter: starter, isCurrent: starter.build == store.build) }
                .buttonStyle(TileButtonStyle())
        }
    }
}

private struct StarterCard: View {
    let starter: Starter
    let isCurrent: Bool
    @Environment(Store.self) private var store

    var body: some View {
        let color = Color.survivor(starter.build.survivor)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                GameArt(path: "survivors/\(starter.build.survivor)").frame(width: 56, height: 56).clipShape(.rect(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 2) {
                    Text(starter.name).display(.title3)
                    Text(starter.about).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
            }
            ItemPile(items: store.catalog.items.compactMap { item in starter.build.items[item.id].map { (item, $0) } })
            Text("\(store.name(ofSurvivor: starter.build.survivor)), \(starter.dps.damage) DPS").font(.subheadline.weight(.semibold)).foregroundStyle(color)
        }
        .panel()
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(color, lineWidth: isCurrent ? 2.5 : 0) }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
    }
}
