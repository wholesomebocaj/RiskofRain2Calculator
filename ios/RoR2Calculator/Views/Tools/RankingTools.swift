import SwiftUI

/// Every survivor with the same items, filling in as they're worked out.
struct SurvivorsTool: View {
    @Environment(Store.self) private var store
    @State private var results: [SurvivorBest] = []

    var body: some View {
        BuildLine().task(id: store.build) { await rank() }
        let top = results.first?.dps ?? 1
        Block("Best skill for each survivor") {
            VStack(spacing: 2) {
                ForEach(results) { result in
                    Button { store.edit { $0.survivor = result.id; $0.skill = result.skill } } label: {
                        RankRow(icon: "survivors/\(result.id)", title: store.name(ofSurvivor: result.id), detail: result.skillName, value: result.dps.damage, fraction: result.dps / top, color: .survivor(result.id), isCurrent: result.id == store.build.survivor)
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityHint("Switches to this survivor")
                }
                if results.count < store.catalog.survivors.count { ProgressView().padding() }
            }
            .panel(padding: 6)
            .animation(.snappy, value: results)
            Footnote("DPS against the current target at the current level. Tap someone to play them. Every hit is assumed to land, so skills that are hard to aim look better here than they play.")
        }
    }

    private func rank() async {
        let build = store.build
        // Keep the old list on screen while it refreshes, unless there isn't one.
        var found: [SurvivorBest] = []
        let showsProgress = results.isEmpty
        for survivor in store.catalog.survivors {
            guard let best = try? await store.lab.best(build, survivor: survivor.id) else { continue }
            guard !Task.isCancelled else { return }
            found.append(best)
            if showsProgress { results = found.sorted { $0.dps > $1.dps } }
        }
        results = found.sorted { $0.dps > $1.dps }
    }
}

struct BossesTool: View {
    @Environment(Store.self) private var store
    @State private var bosses: [BossTime] = []

    var body: some View {
        BuildLine().task(id: store.build) {
            try? await Task.sleep(for: .milliseconds(80))   // let the level slider settle
            guard !Task.isCancelled, let found = try? await store.lab.bossTimes(store.build), !Task.isCancelled else { return }
            bosses = found.sorted { ($0.ttk ?? .infinity) < ($1.ttk ?? .infinity) }
        }
        if bosses.isEmpty {
            ProgressView()
        } else {
            let longest = bosses.compactMap(\.ttk).max() ?? 1
            VStack(spacing: 2) {
                Text(bosses.allSatisfy { $0.ttk != nil } ? bosses.compactMap(\.ttk).reduce(0, +).seconds : "Never").display(.largeTitle).foregroundStyle(.tint).contentTransition(.numericText())
                Text("to beat all \(bosses.count), one after another").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            VStack(spacing: 14) { LevelRow(title: "Enemy level", id: "boss-level", path: \.target.level) }.panel()
            Block("Quickest first") {
                VStack(spacing: 2) {
                    ForEach(bosses) { boss in
                        Button { store.edit { $0.target.enemy = boss.id } } label: {
                            RankRow(icon: "enemies/\(boss.id)", title: boss.name, detail: nil, value: boss.ttk?.seconds ?? "Never", fraction: (boss.ttk ?? longest) / longest, color: .survivor(store.build.survivor), isCurrent: boss.id == store.build.target.enemy)
                        }
                        .buttonStyle(TileButtonStyle())
                        .accessibilityHint("Makes this the target")
                    }
                }
                .panel(padding: 6)
                .animation(.snappy, value: bosses)
                Footnote("Each one alone, from full health. Tap a boss to make it your target.")
            }
        }
    }
}

/// Saved builds and the current one against the current target.
struct SavedTool: View {
    @Environment(Store.self) private var store
    @State private var results: [Entry] = []

    private struct Entry: Identifiable, Equatable { let id: UUID; let name: String; let build: Build; let summary: Summary; let isCurrent: Bool }
    private struct Question: Equatable { let build: Build; let saved: [SavedBuild] }
    private static let current = UUID()

    var body: some View {
        let target = store.catalog.enemies.first { $0.id == store.build.target.enemy }?.name ?? ""
        let top = results.first?.summary.dps ?? 1
        Block("Against \(target), level \(store.build.target.level)") {
            VStack(spacing: 2) {
                ForEach(results) { entry in
                    Button { store.load(entry.build) } label: {
                        RankRow(icon: "survivors/\(entry.build.survivor)", title: entry.name, detail: entry.summary.skillName + (entry.summary.ttk.map { ", kills in \($0.seconds)" } ?? ""), value: entry.summary.dps.damage, fraction: entry.summary.dps / top, color: .survivor(entry.build.survivor), isCurrent: entry.isCurrent)
                    }
                    .buttonStyle(TileButtonStyle())
                    .disabled(entry.isCurrent)
                    .accessibilityHint("Loads this build")
                }
            }
            .panel(padding: 6)
            .animation(.snappy, value: results)
            Footnote(store.saved.isEmpty ? "Save some builds and they'll be ranked here." : "Everyone faces the target you've set on the Build tab, so the numbers are fair. Tap a build to load it.")
        }
        .task(id: Question(build: store.build, saved: store.saved)) { await rank() }
    }

    private func rank() async {
        let target = store.build.target
        var found: [Entry] = []
        let all = [(Self.current, String(localized: "Your build now"), store.build)] + store.saved.map { ($0.id, $0.name, $0.build) }
        for (id, name, build) in all {
            var build = build
            build.target = target
            guard let summary = try? await store.lab.summary(build) else { continue }
            guard !Task.isCancelled else { return }
            found.append(Entry(id: id, name: name, build: build, summary: summary, isCurrent: id == Self.current))
        }
        results = found.sorted { $0.summary.dps > $1.summary.dps }
    }
}
