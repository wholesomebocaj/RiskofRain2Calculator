import Charts
import SwiftUI

struct ElitesTool: View {
    @Environment(Store.self) private var store
    @State private var elites: [EliteTime] = []

    var body: some View {
        BuildLine().task(id: store.build) {
            guard let found = try? await store.lab.eliteTimes(store.build), !Task.isCancelled else { return }
            elites = found
        }
        let target = store.catalog.enemies.first { $0.id == store.build.target.enemy }?.name ?? ""
        let longest = elites.compactMap(\.ttk).max() ?? 1
        Block("Time to kill \(target), level \(store.build.target.level)") {
            VStack(spacing: 2) {
                ForEach(elites) { elite in
                    Button { store.edit { $0.target.elite = elite.id } } label: {
                        RankRow(icon: "enemies/\(store.build.target.enemy)", title: elite.name, detail: nil, value: elite.ttk?.seconds ?? "Never", fraction: (elite.ttk ?? longest) / longest, color: .survivor(store.build.survivor), isCurrent: elite.id == store.build.target.elite)
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityHint("Makes the target this elite")
                }
            }
            .panel(padding: 6)
            .animation(.snappy, value: elites)
            Footnote("Elites have the same armor and far more health. Tap one to make it your target.")
        }
    }
}

/// How damage changes with your level or with the size of the crowd.
struct WhatIfTool: View {
    @Environment(Store.self) private var store
    @State private var axis = Axis.level
    @State private var points: [WhatIf] = []
    @State private var selected: Int?

    private enum Axis: String { case level, count }
    private struct Question: Equatable { let build: Build; let axis: Axis }

    var body: some View {
        BuildLine()
        Picker("Change", selection: $axis) {
            Text("Your level").tag(Axis.level)
            Text("Enemies nearby").tag(Axis.count)
        }
        .pickerStyle(.segmented)
        .onChange(of: axis) { points = []; selected = nil }
        .task(id: Question(build: store.build, axis: axis)) {
            guard let found = try? await store.lab.whatIf(store.build, axis: axis.rawValue), !Task.isCancelled else { return }
            points = found
        }
        if let first = points.first, let last = points.last {
            let current = axis == .level ? store.build.level : store.build.target.count
            let shown = min(max(selected ?? current, first.value), last.value)
            let point = points[shown - first.value]
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(point.dps.damage) DPS").display(.title).foregroundStyle(.tint)
                    Spacer()
                    Text(axis == .level ? "level \(shown)" : "^[\(shown) enemy](inflect: true)").foregroundStyle(.secondary)
                }
                .monospacedDigit()
                Chart {
                    ForEach(points) { LineMark(x: .value("Value", $0.value), y: .value("DPS", $0.dps)).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round)) }
                    PointMark(x: .value("Value", shown), y: .value("DPS", point.dps)).symbolSize(110)
                }
                .foregroundStyle(.tint)
                .damageAxes()
                .chartXScale(domain: first.value...last.value)
                .chartXSelection(value: $selected)
                .frame(height: 220)
            }
            .panel()
            WideButton(title: axis == .level ? "Set your level to \(shown)" : "Set enemies to \(shown)") {
                store.edit { if axis == .level { $0.level = shown } else { $0.target.count = shown } }
                selected = nil
            }
            .disabled(shown == current)
            Footnote(axis == .level ? "Drag along the line to look around." : "Damage to everything nearby, added up. A flat line means this skill and these items only hit one enemy.")
        } else {
            ProgressView()
        }
    }
}

/// Two builds side by side against the current target.
struct DuelTool: View {
    @Environment(Store.self) private var store
    @State private var left: UUID?
    @State private var right: UUID?
    @State private var reports: (left: Report, right: Report)?

    private struct Question: Equatable { let left, right: Build? }

    var body: some View {
        if store.saved.isEmpty {
            ContentUnavailableView("Nothing to compare yet", systemImage: "bookmark", description: Text("Save a build, then come back to put it up against another."))
        } else {
            HStack(spacing: 10) {
                picker("First build", $left)
                Text("vs").foregroundStyle(.secondary)
                picker("Second build", $right)
            }
            .onAppear { if right == nil { right = store.saved.first?.id } }
            .task(id: Question(left: build(left), right: build(right))) { await compare() }
            if let reports {
                stats(reports.left, reports.right)
                differences(reports.left.build, reports.right.build)
            } else {
                ProgressView()
            }
            Footnote("Both face the target on your Build tab.")
        }
    }

    /// Nil stands for the build you're working on.
    private func picker(_ title: LocalizedStringKey, _ selection: Binding<UUID?>) -> some View {
        Picker(title, selection: selection) {
            Text("Your build now").tag(UUID?.none)
            ForEach(store.saved) { Text($0.name).tag(UUID?.some($0.id)) }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.055), in: .capsule)
    }

    private func build(_ id: UUID?) -> Build? {
        var build = id == nil ? store.build : store.saved.first { $0.id == id }?.build
        build?.target = store.build.target
        return build
    }

    private func compare() async {
        guard let a = build(left), let b = build(right) else { return }
        guard let first = try? await store.lab.evaluate(a), let second = try? await store.lab.evaluate(b), !Task.isCancelled else { return }
        reports = (first, second)
    }

    private func stats(_ a: Report, _ b: Report) -> some View {
        VStack(spacing: 14) {
            HStack {
                corner(a)
                Spacer()
                corner(b)
            }
            row("DPS", a.headline, b.headline) { $0.damage }
            row("Time to kill", a.ttk ?? .infinity, b.ttk ?? .infinity, lowerWins: true) { $0.isFinite ? $0.seconds : String(localized: "Never") }
            row("Damage per use", a.perUse, b.perUse) { $0.damage }
            row("Damage stat", a.damage, b.damage) { $0.damage }
            row("Crit chance", a.crit, b.crit) { $0.percent }
            row("Attack speed", a.attackSpeed, b.attackSpeed) { $0.multiplier }
            row("Items", Double(a.build.itemCount), Double(b.build.itemCount), lowerWins: nil) { Int($0).formatted() }
        }
        .panel()
    }

    private func corner(_ report: Report) -> some View {
        VStack(spacing: 4) {
            GameArt(path: "survivors/\(report.build.survivor)").frame(width: 64, height: 64).clipShape(.rect(cornerRadius: 14))
            Text(report.skillName).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: 120)
    }

    /// `lowerWins` is nil when neither is better.
    private func row(_ name: LocalizedStringKey, _ a: Double, _ b: Double, lowerWins: Bool? = false, format: (Double) -> String) -> some View {
        let isTie = a == b || abs(a - b) < 1e-9 * max(abs(a), abs(b)) || lowerWins == nil
        let leftWins = lowerWins == true ? a < b : a > b
        return HStack {
            Text(format(a)).display(.title3).foregroundStyle(!isTie && leftWins ? Color.up : .primary).frame(maxWidth: .infinity, alignment: .leading)
            Text(name).font(.caption).foregroundStyle(.secondary)
            Text(format(b)).display(.title3).foregroundStyle(!isTie && !leftWins ? Color.up : .primary).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func differences(_ a: Build, _ b: Build) -> some View {
        let items = store.catalog.items.filter { a.items[$0.id] != b.items[$0.id] }
        if !items.isEmpty {
            Block("Where they differ") {
                VStack(spacing: 10) {
                    ForEach(items) { item in
                        HStack(spacing: 12) {
                            Text(a.items[item.id] ?? 0, format: .number).display(.headline).frame(minWidth: 34, alignment: .leading)
                            Spacer()
                            ItemArt(id: item.id, name: item.name, color: item.color, size: 32)
                            Text(item.name).font(.subheadline)
                            Spacer()
                            Text(b.items[item.id] ?? 0, format: .number).display(.headline).frame(minWidth: 34, alignment: .trailing)
                        }
                        .monospacedDigit()
                        .accessibilityElement(children: .combine)
                    }
                }
                .panel()
            }
        }
    }
}
