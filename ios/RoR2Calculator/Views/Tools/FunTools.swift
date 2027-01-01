import SwiftUI

/// Tap to use the skill once, hold to keep using it at its real speed.
struct RangeTool: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var volley: Volley?
    @State private var health = 0.0
    @State private var pops: [Pop] = []
    @State private var kills = 0
    @State private var biggest = 0.0
    @State private var total = 0.0
    @State private var hits = 0
    @GestureState private var isHolding = false

    private struct Pop: Identifiable { let id = UUID(); let text: String; let color: Color; let isCritical: Bool; let start: CGPoint; let drift: Double; let born: Date }
    private static let life = 0.9

    var body: some View {
        let target = store.build.target.enemy
        let full = store.report?.targetHealth ?? 1
        BuildLine()
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                HStack {
                    Text(store.catalog.enemies.first { $0.id == target }?.name ?? "").display(.title2)
                    Spacer()
                    Text("\(max(0, health).damage) / \(full.damage)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                }
                Capsule().fill(.white.opacity(0.09)).frame(height: 12)
                    .overlay(alignment: .leading) { GeometryReader { Capsule().fill(Color(hex: 0xE5484D)).frame(width: $0.size.width * min(1, max(0, health / full))) } }
                    .accessibilityHidden(true)
            }
            GameArt(path: "enemies/\(target)")
                .frame(width: 190, height: 190)
                .clipShape(.rect(cornerRadius: 30))
                .scaleEffect(isHolding && !reducesMotion ? 0.95 : 1)
                .animation(.spring(duration: 0.15, bounce: 0.5), value: isHolding)
                .id(kills)
                .transition(.asymmetric(insertion: .scale(scale: 0.6).combined(with: .opacity), removal: .opacity))
                .frame(maxWidth: .infinity, minHeight: 250)
                .contentShape(.rect)
                .overlay { numbers.allowsHitTesting(false) }
                .gesture(DragGesture(minimumDistance: 0).updating($isHolding) { _, state, _ in state = true })
                .accessibilityElement()
                .accessibilityLabel("Target")
                .accessibilityHint("Attacks once")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { fire() }
            Text("Tap to attack. Hold to keep going at full speed.").font(.footnote).foregroundStyle(.secondary)
        }
        .panel()
        .animation(.snappy, value: kills)
        .sensoryFeedback(.impact(weight: .light), trigger: hits)
        .sensoryFeedback(.success, trigger: kills)
        .onChange(of: isHolding) { if isHolding { fire() } }
        .task(id: isHolding) { await attack() }
        .task(id: hits) {
            // Stops redrawing once the last number has faded.
            try? await Task.sleep(for: .seconds(Self.life + 0.5))
            if !Task.isCancelled { pops = [] }
        }
        .onChange(of: store.report?.build, initial: true) { reset() }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), alignment: .topLeading)], alignment: .leading, spacing: 18) {
            Stat(name: "Kills", value: kills.formatted())
            Stat(name: "Biggest number", value: biggest.damage)
            Stat(name: "Damage dealt", value: total.damage)
        }
        .panel()
        Button("Start again", action: reset).buttonStyle(.bordered).buttonBorderShape(.capsule)
        Footnote("Crits and items go off at random here, and average out to the DPS on your Results tab.")
    }

    private var numbers: some View {
        TimelineView(.animation(paused: pops.isEmpty)) { context in
            Canvas { canvas, size in
                for pop in pops {
                    let age = context.date.timeIntervalSince(pop.born) / Self.life
                    guard age >= 0, age < 1 else { continue }
                    let scale = reducesMotion ? 1 : 1 + 0.5 * max(0, 1 - age * 6)
                    var layer = canvas
                    layer.opacity = min(1, (1 - age) * 2.5)
                    layer.translateBy(x: pop.start.x * size.width + (reducesMotion ? 0 : pop.drift * age), y: pop.start.y * size.height - (reducesMotion ? 0 : 90 * age))
                    layer.scaleBy(x: scale, y: scale)
                    let text = Text(pop.text).font(.system(size: pop.isCritical ? 34 : 23, weight: .black)).fontWidth(.condensed)
                    layer.draw(text.foregroundStyle(.black.opacity(0.7)), at: CGPoint(x: 1.5, y: 2))
                    layer.draw(text.foregroundStyle(pop.color), at: .zero)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func attack() async {
        guard isHolding else { return }
        while !Task.isCancelled {
            // Anything faster than this is a blur, and hard on the phone.
            try? await Task.sleep(for: .seconds(max(0.06, store.report?.cycle ?? 1)))
            if !Task.isCancelled { fire() }
        }
    }

    private func fire() {
        guard let volley, let full = store.report?.targetHealth else { return }
        var generator = SystemRandomNumberGenerator()
        let now = Date.now
        let rolled = volley.roll(using: &generator)
        for (index, number) in rolled.enumerated() {
            health -= number.amount
            total += number.amount
            biggest = max(biggest, number.amount)
            let color = number.isCritical ? Color(hex: 0xFF5A4E) : store.catalog.itemsByID[number.source]?.color ?? .white
            pops.append(Pop(text: number.amount.damage, color: color, isCritical: number.isCritical, start: CGPoint(x: .random(in: 0.22...0.78), y: .random(in: 0.35...0.7)), drift: .random(in: -30...30), born: now.addingTimeInterval(Double(index) * 0.03)))
        }
        pops = pops.filter { now.timeIntervalSince($0.born) < Self.life }.suffix(60)
        hits += 1
        if health <= 0 {
            kills += 1
            health = full
        }
    }

    private func reset() {
        volley = store.report.map(Volley.init)
        health = store.report?.targetHealth ?? 0
        pops = []
        kills = 0
        biggest = 0
        total = 0
    }
}

/// Opens made-up chests and lays out what came of them.
struct FakeRunTool: View {
    @Environment(Store.self) private var store
    @State private var stages = 5.0
    @State private var chests = 6.0
    @State private var picksSurvivor = true
    @State private var roll: Roll?
    @State private var loot: Loot?
    @State private var shown = 0
    @State private var summary: Summary?

    private struct Roll: Equatable { let seed = Int32.random(in: .min ... .max); let stages, chests: Int; let picksSurvivor: Bool; let base: Build }

    var body: some View {
        VStack(spacing: 16) {
            slider("Stages cleared", $stages, 1...15)
            slider("Chests on each stage", $chests, 1...12)
            Toggle("Random survivor", isOn: $picksSurvivor)
        }
        .panel()
        WideButton(title: loot == nil ? "Start the run" : "Go again") { roll = Roll(stages: Int(stages), chests: Int(chests), picksSurvivor: picksSurvivor, base: store.build) }
            .task(id: roll) { await play() }
            .sensoryFeedback(.selection, trigger: shown)
        if let loot, let survivor = summary?.build.survivor {
            Block("How it went") {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        GameArt(path: "survivors/\(survivor)").frame(width: 64, height: 64).clipShape(.rect(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(store.name(ofSurvivor: survivor)).display(.title)
                            Text("^[\(min(shown, loot.found.count)) item](inflect: true)").foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
                        }
                        Spacer()
                        if shown >= loot.found.count, let summary {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(summary.dps.damage).display(.title).foregroundStyle(.tint)
                                Text("DPS").foregroundStyle(.secondary)
                            }
                            .transition(.scale.combined(with: .opacity))
                        }
                    }
                    ItemPile(items: pile(loot))
                }
                .tint(.survivor(survivor))
                .panel()
                .animation(.snappy, value: shown)
            }
            if shown >= loot.found.count, let summary {
                WideButton(title: "Use this build") { store.load(summary.build) }.disabled(store.build == summary.build)
            }
        }
        Footnote("Small chests with the game's own odds, then a teleporter reward on every stage. It assumes every item is unlocked.")
    }

    private func slider(_ title: LocalizedStringKey, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(spacing: 4) {
            HStack { Text(title); Spacer(); Text(value.wrappedValue, format: .number).display(.headline).monospacedDigit() }.accessibilityHidden(true)
            Slider(value: value, in: range, step: 1) { Text(title) }.accessibilityValue(Text(value.wrappedValue, format: .number))
        }
    }

    /// Rarest first, like showing off the good stuff.
    private func pile(_ loot: Loot) -> [(item: Catalog.Item, count: Int)] {
        let order: [String: Int] = ["legendary": 0, "boss": 1, "uncommon": 2, "common": 3]
        return Dictionary(loot.found.prefix(shown).map { ($0, 1) }, uniquingKeysWith: +)
            .compactMap { id, count in store.catalog.itemsByID[id].map { (item: $0, count: count) } }
            .sorted { (order[$0.item.rarity] ?? 9, -$0.count, $0.item.name) < (order[$1.item.rarity] ?? 9, -$1.count, $1.item.name) }
    }

    private func play() async {
        guard let roll else { return }
        guard let found = try? await store.lab.loot(seed: roll.seed, stages: roll.stages, chests: roll.chests) else { return }
        var build = roll.base
        if roll.picksSurvivor, found.survivor != build.survivor { build.survivor = found.survivor; build.skill = nil; build.options = [:] }
        build.items = Dictionary(found.found.map { ($0, 1) }, uniquingKeysWith: +)
        guard let best = try? await store.lab.best(build, survivor: build.survivor) else { return }
        build.skill = best.skill
        guard let result = try? await store.lab.summary(build), !Task.isCancelled else { return }
        shown = 0
        loot = found
        summary = result
        // Long runs speed up so the reveal never takes more than a few seconds.
        let pause = min(0.09, 3.0 / Double(max(1, found.found.count)))
        while shown < found.found.count {
            try? await Task.sleep(for: .seconds(pause))
            guard !Task.isCancelled else { return }
            shown += 1
        }
    }
}

/// Two items from the suggestions. Which adds more?
struct GuessTool: View {
    @Environment(Store.self) private var store
    @AppStorage("guessBest") private var best = 0
    @State private var streak = 0
    @State private var pair: [Suggestion] = []
    @State private var choice: String?

    private var answer: String? { pair.max { $0.gain < $1.gain }?.id }

    var body: some View {
        BuildLine()
        HStack {
            Stat(name: "Streak", value: streak.formatted())
            Spacer()
            Stat(name: "Best", value: best.formatted())
        }
        .panel()
        .animation(.snappy, value: streak)
        if pair.count == 2 {
            Text("Which adds more damage to this build?").display(.title2).multilineTextAlignment(.center)
            HStack(spacing: 12) {
                ForEach(pair) { suggestion in
                    if let item = store.catalog.itemsByID[suggestion.id] {
                        GuessCard(item: item, gain: choice == nil ? nil : suggestion.gain, isRight: suggestion.id == answer, isChosen: suggestion.id == choice) { choose(suggestion.id) }
                            .disabled(choice != nil)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .sensoryFeedback(trigger: choice) { _, new in new == nil ? nil : new == answer ? .success : .error }
            if let choice {
                Text(choice == answer ? "Right!" : "Not this time.").display(.title3).foregroundStyle(choice == answer ? Color.up : .down)
                WideButton(title: choice == answer ? "Next" : "Try again", action: deal)
            }
        } else if store.isRanking {
            ProgressView()
        } else {
            ContentUnavailableView("Not enough items to compare", systemImage: "questionmark", description: Text("Choose a skill that deals damage, then come back."))
        }
        Footnote("The answers are for your current build and target, so change either to get new questions.")
            .onChange(of: store.suggestions, initial: true) { if choice == nil { deal() } }
    }

    private func choose(_ id: String) {
        withAnimation(.snappy) { choice = id }
        streak = id == answer ? streak + 1 : 0
        best = max(best, streak)
    }

    /// Two items far enough apart to have a fair answer.
    private func deal() {
        let previous = Set(pair.map(\.id))
        let pool = store.suggestions.filter { !$0.converts }
        for _ in 0..<60 {
            let two = Array(pool.shuffled().prefix(2))
            guard two.count == 2 else { break }
            let ratio = max(two[0].gain, two[1].gain) / min(two[0].gain, two[1].gain)
            if ratio > 1.15, Set(two.map(\.id)) != previous {
                withAnimation(.snappy) { pair = two; choice = nil }
                return
            }
        }
        pair = []
        choice = nil
    }
}

private struct GuessCard: View {
    let item: Catalog.Item
    let gain: Double?
    let isRight: Bool
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 10) {
                ItemArt(id: item.id, name: item.name, color: item.color, size: 88)
                Text(item.name).font(.headline).multilineTextAlignment(.center)
                Text(item.text).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Spacer(minLength: 0)
                Text(gain?.signedPercent ?? "?").display(.title).monospacedDigit().foregroundStyle(gain == nil ? Color.secondary : isRight ? .up : .down).contentTransition(.numericText())
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.055), in: .rect(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(gain == nil ? item.color.opacity(0.3) : isRight ? Color.up : isChosen ? Color.down : .white.opacity(0.07), lineWidth: gain == nil ? 1 : 2.5) }
            .contentShape(.rect)
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityElement(children: .combine)
    }
}
