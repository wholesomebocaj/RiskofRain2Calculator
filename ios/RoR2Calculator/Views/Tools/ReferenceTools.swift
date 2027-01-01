import SwiftUI

/// How much punishment this build can take.
struct ToughnessTool: View {
    @Environment(Store.self) private var store
    @State private var options = Toughness.Options()
    @State private var answer: Toughness?
    @ScaledMetric private var statWidth = 92.0

    private struct Question: Equatable { let build: Build; let options: Toughness.Options }

    var body: some View {
        let enemy = store.catalog.enemies.first { $0.id == store.build.target.enemy }?.name ?? ""
        BuildLine().task(id: Question(build: store.build, options: options)) {
            guard let found = try? await store.lab.toughness(store.build, options), !Task.isCancelled else { return }
            answer = found
        }
        if let answer {
            VStack(spacing: 2) {
                Text(answer.hits.damage).font(.system(size: 76, weight: .black)).fontWidth(.condensed).monospacedDigit().foregroundStyle(.tint).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                Text("hits from \(enemy), level \(store.build.target.level), to kill you").foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .animation(.snappy, value: answer.hits)
            .accessibilityElement(children: .combine)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: statWidth), alignment: .topLeading)], alignment: .leading, spacing: 18) {
                Stat(name: "Health", value: answer.health.damage)
                Stat(name: "Shield", value: answer.shield.damage)
                Stat(name: "Armor", value: answer.armor.damage)
                Stat(name: "Chance to block", value: answer.block.percent)
                Stat(name: "Health per second", value: answer.regen.damage)
                Stat(name: "Each hit does", value: answer.taken.damage)
            }
            .panel()
        }
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                HStack { Text("Attack strength"); Spacer(); Text(options.strength.percent).display(.headline).monospacedDigit() }.accessibilityHidden(true)
                Slider(value: $options.strength, in: 0.5...10, step: 0.5) { Text("Attack strength") }.accessibilityValue(Text(options.strength.percent))
            }
            Divider()
            Toggle("Not hit for 7 seconds", isOn: $options.rested)
            Toggle("Sprinting", isOn: $options.sprinting)
        }
        .panel()
        if let better = answer?.better, !better.isEmpty {
            Block("What would help most") {
                VStack(spacing: 2) {
                    ForEach(better.prefix(8)) { gain in
                        if let item = store.catalog.itemsByID[gain.id] {
                            Button { store.add(item.id) } label: {
                                RankRow(icon: "items/\(item.id)", title: item.name, detail: nil, value: gain.gain.signedPercent, fraction: gain.gain / better[0].gain, color: item.color)
                            }
                            .buttonStyle(TileButtonStyle())
                            .accessibilityHint("Adds one")
                        }
                    }
                }
                .panel(padding: 6)
                .animation(.snappy, value: better)
                Footnote("How much more of this attack you could take with one more. Tap to add it.")
            }
        }
        Footnote("Counts health, shield, armor, Repulsion Armor Plates and Tougher Times, with Infusions full. It leaves out healing, barrier, elite damage, one-shot protection and survivors' own defensive skills.")
    }
}

struct EnemyBookTool: View {
    @Environment(Store.self) private var store
    @State private var facts: [EnemyFacts] = []
    @State private var order = Order.health
    @State private var bossesOnly = false

    private enum Order { case health, damage, name }
    private struct Question: Equatable { let level: Int; let elite: String }

    var body: some View {
        let target = store.build.target
        VStack(spacing: 16) {
            LevelRow(title: "Enemy level", id: "enemy-level", path: \.target.level)
            Divider()
            Picker("Sort by", selection: $order) {
                Text("Health").tag(Order.health)
                Text("Damage").tag(Order.damage)
                Text("Name").tag(Order.name)
            }
            .pickerStyle(.segmented)
            Toggle("Bosses only", isOn: $bossesOnly)
        }
        .panel()
        .task(id: Question(level: target.level, elite: target.elite)) {
            guard let found = try? await store.lab.enemyBook(level: target.level, elite: target.elite), !Task.isCancelled else { return }
            facts = found
        }
        let shown = sorted
        let most = shown.map(value).max() ?? 1
        LazyVStack(spacing: 2) {
            ForEach(shown) { enemy in
                Button { store.edit { $0.target.enemy = enemy.id } } label: {
                    RankRow(icon: "enemies/\(enemy.id)", title: enemy.name, detail: "\(enemy.armor.damage) armor, \(order == .damage ? "\(enemy.health.damage) health" : "\(enemy.damage.damage) damage")",
                            value: value(enemy).damage, fraction: value(enemy) / most, color: .survivor(store.build.survivor), isCurrent: enemy.id == target.enemy)
                }
                .buttonStyle(TileButtonStyle())
                .accessibilityHint("Makes this your target")
            }
        }
        .panel(padding: 6)
        Footnote("Tap an enemy to make it your target. Health includes the elite type chosen on the Build tab. Damage is what a 100% attack does, before elite bonuses.")
    }

    private func value(_ enemy: EnemyFacts) -> Double { order == .damage ? enemy.damage : enemy.health }
    private var sorted: [EnemyFacts] {
        let list = bossesOnly ? facts.filter(\.boss) : facts
        return order == .name ? list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } : list.sorted { value($0) > value($1) }
    }
}

struct SurvivorBookTool: View {
    @Environment(Store.self) private var store
    @State private var facts: [SurvivorFacts] = []
    @State private var order = Order.health

    private enum Order: CaseIterable { case health, damage, armor, regen, speed }

    var body: some View {
        VStack(spacing: 16) {
            LevelRow(title: "Level", id: "level", path: \.level)
            Divider()
            Picker("Compare", selection: $order) {
                Text("Health").tag(Order.health)
                Text("Damage").tag(Order.damage)
                Text("Armor").tag(Order.armor)
                Text("Regen").tag(Order.regen)
                Text("Speed").tag(Order.speed)
            }
            .pickerStyle(.segmented)
        }
        .panel()
        .task(id: store.build.level) {
            guard let found = try? await store.lab.survivorBook(level: store.build.level), !Task.isCancelled else { return }
            facts = found
        }
        let most = max(facts.map(value).max() ?? 1, 1e-9)
        VStack(spacing: 2) {
            ForEach(facts.sorted { (value($0), $1.name) > (value($1), $0.name) }) { survivor in
                Button { store.setSurvivor(survivor.id) } label: {
                    RankRow(icon: "survivors/\(survivor.id)", title: survivor.name, detail: nil, value: value(survivor).damage, fraction: value(survivor) / most, color: .survivor(survivor.id), isCurrent: survivor.id == store.build.survivor)
                }
                .buttonStyle(TileButtonStyle())
                .accessibilityHint("Switches to this survivor")
            }
        }
        .panel(padding: 6)
        .animation(.snappy, value: order)
        Footnote("With no items. Regen is health per second on Rainstorm. Tap a survivor to play them.")
    }

    private func value(_ survivor: SurvivorFacts) -> Double {
        switch order {
        case .health: survivor.health
        case .damage: survivor.damage
        case .armor: survivor.armor
        case .regen: survivor.regen
        case .speed: survivor.speed
        }
    }
}

/// What a chance really comes to, with proc coefficients and luck.
struct LuckTool: View {
    @Environment(Store.self) private var store
    @State private var odds = HitOdds()
    @ScaledMetric private var statWidth = 130.0

    var body: some View {
        VStack(spacing: 2) {
            Text(odds.atLeastOnce.percent).font(.system(size: 76, weight: .black)).fontWidth(.condensed).monospacedDigit().foregroundStyle(.tint).contentTransition(.numericText())
            Text("chance it goes off within ^[\(Int(odds.hits)) hit](inflect: true)").foregroundStyle(.secondary)
        }
        .animation(.snappy, value: odds)
        .accessibilityElement(children: .combine)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: statWidth), alignment: .topLeading)], alignment: .leading, spacing: 18) {
            Stat(name: "On each hit", value: odds.perHit.percent)
            Stat(name: "Average wait", value: hits(odds.averageWait))
            Stat(name: "To be 50% sure", value: hits(odds.hits(toBe: 0.5)))
            Stat(name: "To be 95% sure", value: hits(odds.hits(toBe: 0.95)))
        }
        .panel()
        VStack(spacing: 16) {
            slider("Chance", $odds.chance, 0.01...1, step: 0.01, text: odds.chance.percent)
            slider("Proc coefficient", $odds.proc, 0.1...3, step: 0.1, text: odds.proc.formatted(.number.precision(.fractionLength(1))))
            if let procs = store.report.map({ Set($0.hits.map(\.proc).filter { $0 > 0 }).sorted() }), !procs.isEmpty {
                HStack {
                    Text("From your skill").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    ForEach(procs.prefix(4), id: \.self) { proc in
                        Button(proc.formatted()) { odds.proc = proc }.buttonStyle(.bordered).buttonBorderShape(.capsule).accessibilityLabel("Use \(proc.formatted())")
                    }
                }
            }
            slider("Hits", $odds.hits, 1...200, step: 1, text: odds.hits.damage)
            Divider()
            HStack {
                Text("Luck").accessibilityHidden(true)
                Spacer()
                CountControl(name: "luck", count: odds.luck, range: -5...20) { odds.luck += $0 }
            }
        }
        .panel()
        Footnote("Each 57 Leaf Clover is +1 luck, and each Purity is -1. Luck rerolls: +1 gives every failed roll another go.")
    }

    private func hits(_ count: Double?) -> String { count.map { "\($0.damage) \($0 == 1 ? "hit" : "hits")" } ?? String(localized: "Never") }

    private func slider(_ title: LocalizedStringKey, _ value: Binding<Double>, _ range: ClosedRange<Double>, step: Double, text: String) -> some View {
        VStack(spacing: 4) {
            HStack { Text(title); Spacer(); Text(text).display(.headline).monospacedDigit() }.accessibilityHidden(true)
            Slider(value: value, in: range, step: step) { Text(title) }.accessibilityValue(Text(text))
        }
    }
}

/// What to expect from the chests on a stage.
struct ChestOddsTool: View {
    @Environment(Store.self) private var store
    @State private var counts = ["small": 10, "large": 1, "legendary": 0]
    @State private var item = "57-leaf-clover"
    @State private var odds: ChestOdds?

    private struct Question: Equatable { let counts: [String: Int]; let item: String }

    var body: some View {
        VStack(spacing: 12) {
            row("Small chests", "small", 99)
            Divider()
            row("Large chests", "large", 50)
            Divider()
            row("Legendary chests", "legendary", 10)
        }
        .panel()
        .task(id: Question(counts: counts, item: item)) {
            guard let found = try? await store.lab.chestOdds(counts, item: item), !Task.isCancelled else { return }
            odds = found
        }
        if let odds {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(odds.anyLegendary.percent).display(.largeTitle).foregroundStyle(Tier.legendary.color).contentTransition(.numericText())
                    Text("chance of at least one legendary").foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                HStack(alignment: .top) {
                    Stat(name: "Common, on average", value: average(odds.common))
                    Spacer()
                    Stat(name: "Uncommon", value: average(odds.uncommon))
                    Spacer()
                    Stat(name: "Legendary", value: average(odds.legendary))
                }
            }
            .panel()
            .animation(.snappy, value: odds)
            Block("Hoping for one item") {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        if let chosen = store.catalog.itemsByID[item] { ItemArt(id: chosen.id, name: chosen.name, color: chosen.color, size: 56) }
                        Picker("Item", selection: $item) {
                            ForEach([Tier.common, .uncommon, .legendary]) { tier in
                                Section { ForEach(store.catalog.items.filter { $0.rarity == tier.rawValue }) { Text($0.name).tag($0.id) } } header: { Text(tier.name) }
                            }
                        }
                        .labelsHidden()
                        Spacer(minLength: 0)
                        Text(odds.item.percent).display(.title).monospacedDigit().contentTransition(.numericText())
                    }
                }
                .panel()
                .animation(.snappy, value: odds)
            }
        }
        Footnote("Uses the way the game really picks: every item goes into one list, weighted by rarity. It assumes every expansion and item is unlocked, and no Sale Star.")
    }

    private func average(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }

    private func row(_ title: LocalizedStringKey, _ kind: String, _ most: Int) -> some View {
        HStack {
            Text(title).accessibilityHidden(true)
            Spacer()
            CountControl(name: "\(kind) chest", count: counts[kind] ?? 0, range: 0...most) { counts[kind, default: 0] += $0 }
        }
    }
}
