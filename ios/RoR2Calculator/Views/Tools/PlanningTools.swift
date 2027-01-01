import Charts
import SwiftUI

/// Picks the best item over and over, showing each one as it's found.
struct AutoBuildTool: View {
    @Environment(Store.self) private var store
    @State private var count = 10
    @State private var tiers: Set<Tier> = [.common, .uncommon, .legendary]
    @State private var startsEmpty = true
    @State private var picks: [Pick] = []
    @State private var start: Summary?
    @State private var run: Run?
    @State private var isFinished = false

    private struct Run: Equatable { let id = UUID(); let build: Build; let count: Int; let tiers: [String] }

    var body: some View {
        BuildLine()
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Items to pick").accessibilityHidden(true)
                Picker("Items to pick", selection: $count) { ForEach([5, 10, 20, 30], id: \.self) { Text($0, format: .number).tag($0) } }.pickerStyle(.segmented)
            }
            TierChips(selection: $tiers)
            Toggle("Start with no items", isOn: $startsEmpty)
        }
        .panel()
        if run == nil {
            WideButton(title: picks.isEmpty ? "Find the best items" : "Find them again", action: begin).disabled(tiers.isEmpty)
        } else {
            Button("Stop") { run = nil }.buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
        if let last = picks.last, let start {
            result(last, start: start)
        } else if isFinished {
            Text("Nothing in those tiers adds damage to this skill.").foregroundStyle(.secondary)
        }
        Footnote("Each pick is the one that helps most at that moment, for the chosen skill and target. It's a strong build, though not always the very best combination.")
            .task(id: run) { await search() }
            .sensoryFeedback(.selection, trigger: picks.count)
    }

    @ViewBuilder private func result(_ last: Pick, start: Summary) -> some View {
        Block("The build") {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(last.dps.damage) DPS").display(.largeTitle).foregroundStyle(.tint).contentTransition(.numericText())
                    Spacer()
                    Text("from \(start.dps.damage)").foregroundStyle(.secondary)
                }
                .monospacedDigit()
                ItemPile(items: pile)
                Chart {
                    ForEach(Array(([start.dps] + picks.map(\.dps)).enumerated()), id: \.offset) { index, dps in
                        LineMark(x: .value("Items", index), y: .value("DPS", dps)).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                }
                .foregroundStyle(.tint)
                .chartXScale(domain: 0...max(1, picks.count))
                .damageAxes()
                .frame(height: 140)
                .accessibilityLabel("DPS after each pickup")
            }
            .panel()
            .animation(.snappy, value: picks)
        }
        WideButton(title: "Use this build") { store.load(last.build) }.disabled(store.build == last.build)
    }

    private var pile: [(item: Catalog.Item, count: Int)] {
        var order: [String] = [], counts: [String: Int] = [:]
        for pick in picks {
            if counts[pick.id] == nil { order.append(pick.id) }
            counts[pick.id, default: 0] += 1
        }
        return order.compactMap { id in store.catalog.itemsByID[id].map { ($0, counts[id] ?? 1) } }
    }

    private func begin() {
        var build = store.build
        if startsEmpty { build.items = [:] }
        run = Run(build: build, count: count, tiers: tiers.map(\.rawValue))
    }

    private func search() async {
        guard let run else { return }
        picks = []
        isFinished = false
        start = try? await store.lab.summary(run.build)
        var build = start?.build ?? run.build
        for _ in 0..<run.count {
            guard let pick = try? await store.lab.pick(build, tiers: run.tiers), !Task.isCancelled else { break }
            build = pick.build
            picks.append(pick)
        }
        guard !Task.isCancelled else { return }
        isFinished = true
        self.run = nil
    }
}

private struct TierChips: View {
    @Binding var selection: Set<Tier>

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Tier.allCases) { tier in
                    let isOn = selection.contains(tier)
                    Button { selection.formSymmetricDifference([tier]) } label: {
                        Text(tier.name).font(.subheadline.weight(.semibold))
                            .foregroundStyle(isOn ? .black : tier.color)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(tier.color.opacity(isOn ? 1 : 0.13), in: .capsule)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// What each item held is worth, worst first.
struct ScrapTool: View {
    @Environment(Store.self) private var store
    @State private var list: [Worth]?

    var body: some View {
        BuildLine().task(id: store.build) {
            guard let found = try? await store.lab.worth(store.build), !Task.isCancelled else { return }
            list = found.sorted { ($0.one, $0.id) < ($1.one, $1.id) }
        }
        if let list {
            if list.isEmpty {
                ContentUnavailableView("Nothing to scrap", systemImage: "trash", description: Text("Pick up some items first."))
            } else {
                block("Holding you back", list.filter { $0.one < -0.0005 }, note: "These lower the damage of this skill. They may still be worth it for other reasons.")
                block("Doing the work", list.filter { $0.one >= 0.0005 }.reversed(), note: "The damage you'd lose by giving up one. The bar shows losing the whole stack.")
                block("No effect on this skill's damage", list.filter { abs($0.one) < 0.0005 }, note: "Safe to scrap if damage is all you care about. Healing, movement and defence aren't counted.")
            }
        } else {
            ProgressView()
        }
    }

    @ViewBuilder private func block(_ title: LocalizedStringKey, _ items: [Worth], note: String) -> some View {
        if !items.isEmpty {
            Block(title) {
                VStack(spacing: 2) {
                    ForEach(items) { worth in
                        if let item = store.catalog.itemsByID[worth.id] { row(worth, item) }
                    }
                }
                .panel(padding: 6)
                .animation(.snappy, value: items)
                Footnote(note)
            }
        }
    }

    private func row(_ worth: Worth, _ item: Catalog.Item) -> some View {
        HStack(spacing: 0) {
            RankRow(icon: "items/\(item.id)", title: item.name, detail: worth.count > 1 ? "\(worth.count) held" : nil, value: abs(worth.one) < 0.0005 ? "0%" : (-worth.one).signedPercent, fraction: abs(worth.all), color: item.color)
            Button { store.add(item.id, -1) } label: { Image(systemName: "minus").font(.body.bold()).frame(width: 44, height: 44).contentShape(.rect) }
                .buttonStyle(TileButtonStyle())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Remove one \(item.name)")
        }
    }
}

/// Enemy levels over a run, and how long the target lasts as they climb.
struct ClockTool: View {
    @Environment(Store.self) private var store
    @State private var clock = RunClock()
    @State private var times: [Point] = []

    private struct Point: Identifiable, Equatable { let minutes: Double; let seconds: Double; var id: Double { minutes } }
    private struct Question: Equatable { let build: Build; let difficulty: RunClock.Difficulty; let players: Int; let pace: Double }

    var body: some View {
        BuildLine()
        VStack(spacing: 2) {
            Text("Enemies are level").foregroundStyle(.secondary)
            Text(clock.enemyLevel, format: .number).font(.system(size: 76, weight: .black)).fontWidth(.condensed).monospacedDigit().foregroundStyle(.tint).contentTransition(.numericText())
            Text("^[\(Int(clock.minutes)) minute](inflect: true) in, ^[\(clock.stagesCleared) stage](inflect: true) cleared").foregroundStyle(.secondary)
        }
        .animation(.snappy, value: clock)
        .accessibilityElement(children: .combine)
        VStack(spacing: 16) {
            Picker("Difficulty", selection: $clock.difficulty) {
                Text("Drizzle").tag(RunClock.Difficulty.drizzle)
                Text("Rainstorm").tag(RunClock.Difficulty.rainstorm)
                Text("Monsoon").tag(RunClock.Difficulty.monsoon)
            }
            .pickerStyle(.segmented)
            slider("Time in the run", "^[\(Int(clock.minutes)) minute](inflect: true)", $clock.minutes, 0...90)
            slider("Time on each stage", "^[\(Int(clock.pace)) minute](inflect: true)", $clock.pace, 2...12)
            HStack {
                Text("Players").accessibilityHidden(true)
                Spacer()
                CountControl(name: "player", count: clock.players, range: 1...4) { clock.players += $0 }
            }
        }
        .panel()
        if !times.isEmpty { chart }
        WideButton(title: "Set the target to level \(clock.enemyLevel)") { store.edit { $0.target.level = clock.enemyLevel } }.disabled(store.build.target.level == clock.enemyLevel)
        Footnote("The chart keeps your build as it is now, so a rising line shows how much stronger you need to get. Final bosses such as Mithrix also gain extra health during a run, which isn't counted.")
            .task(id: Question(build: store.build, difficulty: clock.difficulty, players: clock.players, pace: clock.pace)) { await plot() }
    }

    private func slider(_ title: LocalizedStringKey, _ value: LocalizedStringKey, _ binding: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(spacing: 4) {
            HStack { Text(title); Spacer(); Text(value).font(.headline).monospacedDigit() }.accessibilityHidden(true)
            Slider(value: binding, in: range, step: 1) { Text(title) }.accessibilityValue(Text(value))
        }
    }

    private var chart: some View {
        Block("Time to kill \(store.catalog.enemies.first { $0.id == store.build.target.enemy }?.name ?? "the target")") {
            let now = times.last { $0.minutes <= clock.minutes } ?? times[0]
            VStack(alignment: .leading, spacing: 12) {
                Text(now.seconds.seconds).display(.title2).monospacedDigit().contentTransition(.numericText())
                Chart {
                    ForEach(times) { LineMark(x: .value("Minutes", $0.minutes), y: .value("Seconds", $0.seconds)).interpolationMethod(.stepEnd).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round)) }
                    PointMark(x: .value("Minutes", now.minutes), y: .value("Seconds", now.seconds)).symbolSize(110)
                }
                .foregroundStyle(.tint)
                .chartXScale(domain: 0...90)
                .chartXAxis { AxisMarks(values: [0, 30, 60, 90]) { value in AxisValueLabel { Text("\(value.as(Int.self) ?? 0) min") } } }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { value in AxisGridLine().foregroundStyle(.white.opacity(0.08)); AxisValueLabel { Text((value.as(Double.self) ?? 0).seconds) } } }
                .frame(height: 170)
            }
            .panel()
        }
    }

    private func plot() async {
        try? await Task.sleep(for: .milliseconds(80))   // let a slider settle
        guard !Task.isCancelled else { return }
        let minutes = stride(from: 0.0, through: 90, by: 1).map { $0 }
        let levels = minutes.map(clock.enemyLevel(at:))
        let distinct = Array(Set(levels)).sorted()
        guard let found = try? await store.lab.killTimes(store.build, levels: distinct), !Task.isCancelled else { return }
        let byLevel = Dictionary(uniqueKeysWithValues: zip(distinct, found))
        times = zip(minutes, levels).compactMap { minute, level in (byLevel[level] ?? nil).map { Point(minutes: minute, seconds: $0) } }
    }
}

extension View {
    /// Quiet axes for a chart whose vertical scale is damage.
    func damageAxes() -> some View {
        chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { value in AxisGridLine().foregroundStyle(.white.opacity(0.08)); AxisValueLabel { Text((value.as(Double.self) ?? 0).damage) } } }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in AxisValueLabel() } }
    }
}
