import SwiftUI

/// The results on a page of their own, where there's no room to show them beside the build.
struct ResultsView: View {
    var body: some View {
        ResultsList()
            .navigationTitle("Results")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem { UndoButton() }
                ToolbarItem { ShareMenu() }
            }
    }
}

struct ResultsList: View {
    @Environment(Store.self) private var store
    @State private var tips: [Tip] = []

    var body: some View {
        ScrollView {
            if let report = store.report {
                VStack(spacing: 26) {
                    VStack(spacing: 12) {
                        Headline(report: report)
                        StatGrid(report: report)
                        Comparison(headline: report.headline)
                    }
                    if !tips.isEmpty { TipsBlock(tips: tips) }
                    SuggestionsBlock()
                    SourcesBlock(report: report)
                    HitsBlock(report: report)
                    if !report.onKill.isEmpty { KillsBlock(kills: report.onKill) }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
        }
        .screenBackground(store.build.survivor)
        .task(id: store.build) {
            guard let found = try? await store.lab.tips(store.build), !Task.isCancelled else { return }
            withAnimation(.snappy) { tips = found }
        }
    }
}

private struct Headline: View {
    let report: Report
    @Environment(Store.self) private var store
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 76.0

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 8) {
                if let icon = report.skills.first(where: { $0.id == report.build.skill })?.icon { GameArt(path: icon).frame(width: 28, height: 28).clipShape(.rect(cornerRadius: 7)) }
                Text("\(store.name(ofSurvivor: report.build.survivor)), \(report.skillName)").font(.subheadline).foregroundStyle(.secondary)
            }
            Text(report.headline.damage)
                .font(.system(size: numberSize, weight: .black)).fontWidth(.condensed).monospacedDigit()
                .foregroundStyle(.tint).lineLimit(1).minimumScaleFactor(0.4).contentTransition(.numericText())
            Text(report.enemies > 1 ? "DPS across \(report.enemies) enemies, \(report.dps.damage) on the target" : "DPS").foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .overlay(alignment: .bottomTrailing) { ChangeBadge() }
        .animation(.snappy, value: report.headline)
        .accessibilityElement(children: .combine)
    }
}

private struct StatGrid: View {
    let report: Report
    @ScaledMetric private var statWidth = 92.0

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: statWidth), alignment: .topLeading)], alignment: .leading, spacing: 18) {
            Stat(name: "To kill", value: report.ttk?.seconds ?? "Never")
            if let ttk = report.ttk { Stat(name: "Uses to kill", value: max(1, (ttk / report.cycle - 1e-9).rounded(.up)).damage) }
            if report.cycle < 1 { Stat(name: "Uses per second", value: (1 / report.cycle).damage) } else { Stat(name: "Between uses", value: report.cycle.seconds) }
            Stat(name: "Damage per use", value: report.perUse.damage)
            Stat(name: "Damage stat", value: report.damage.damage)
            if report.build.survivor == "railgunner" { Stat(name: "Weak point crit", value: report.critMult.multiplier) } else { Stat(name: "Crit chance", value: report.crit.percent) }
            Stat(name: "Attack speed", value: report.attackSpeed.multiplier)
        }
        .panel()
    }
}

private struct Comparison: View {
    let headline: Double
    @Environment(Store.self) private var store

    var body: some View {
        if let baseline = store.baseline {
            let change = headline / baseline.dps - 1
            HStack {
                VStack(alignment: .leading) {
                    Text(abs(change) < 0.0005 ? "No change" : change.signedPercent).display(.title2).foregroundStyle(change >= 0 ? Color.up : .down).contentTransition(.numericText())
                    Text("compared with \(baseline.name)").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Stop") { store.clearBaseline() }.buttonStyle(.bordered).accessibilityLabel("Stop comparing")
            }
            .panel()
            .animation(.snappy, value: change)
        } else {
            Button { store.pinBaseline() } label: {
                Label("Compare changes to this build", systemImage: "arrow.left.arrow.right").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
    }
}

/// Anything odd or easily missed about the build.
private struct TipsBlock: View {
    let tips: [Tip]

    var body: some View {
        Block("Worth knowing") {
            VStack(spacing: 14) {
                ForEach(tips) { tip in
                    HStack(spacing: 12) {
                        RowIcon(path: tip.icon, id: tip.icon)
                        Text(tip.text).font(.subheadline)
                        Spacer(minLength: 0)
                    }
                }
            }
            .panel()
        }
    }
}

private struct SuggestionsBlock: View {
    @Environment(Store.self) private var store
    @AppStorage("suggestsRareTiers") private var includesRare = false
    @AppStorage("suggestedTier") private var tierName = ""

    var body: some View {
        let list = store.suggestions.filter { suggestion in
            let rarity = store.catalog.itemsByID[suggestion.id]?.rarity ?? ""
            return tierName.isEmpty ? includesRare || !["meal", "hallowed"].contains(rarity) : rarity == tierName
        }.prefix(12)
        Block(title: "Best next item") {
            if store.isRanking { ProgressView().controlSize(.small) }
            Menu("Options", systemImage: tierName.isEmpty ? "ellipsis" : "line.3.horizontal.decrease.circle.fill") {
                Picker("Show", selection: $tierName) {
                    Text("Every tier").tag("")
                    ForEach(Tier.allCases) { Text($0.name).tag($0.rawValue) }
                }
                if tierName.isEmpty { Toggle("Include meals and Hallowed items", isOn: $includesRare) }
            }
                .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 32).contentShape(.rect)
        } content: {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(list) { suggestion in
                        if let item = store.catalog.itemsByID[suggestion.id] {
                            SuggestionCard(item: item, suggestion: suggestion) { store.add(item.id) }
                        }
                    }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -16)
            .opacity(store.isRanking ? 0.5 : 1)
            .animation(.snappy, value: store.suggestions)
            Footnote(list.isEmpty && !store.isRanking ? "Nothing here would add damage to this build." : "What one more would add to this build. Tap to pick it up.")
        }
    }
}

private struct SuggestionCard: View {
    let item: Catalog.Item
    let suggestion: Suggestion
    let add: () -> Void
    @ScaledMetric private var width = 124.0

    var body: some View {
        Button(action: add) {
            VStack(spacing: 8) {
                ItemArt(id: item.id, name: item.name, color: item.color, size: 68)
                Text(suggestion.gain.signedPercent).display(.title2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                VStack(spacing: 1) {
                    Text(item.name).font(.caption.weight(.medium)).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
                    if suggestion.converts { Text("Corrupts items").font(.caption2).foregroundStyle(item.color) }
                }
            }
            .padding(12)
            .frame(width: width)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(LinearGradient(colors: [item.color.opacity(0.2), item.color.opacity(0.05)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(item.color.opacity(0.25)) }
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
        .accessibilityValue("\(suggestion.gain.signedPercent) DPS\(suggestion.converts ? ", corrupts items you hold" : "")")
        .accessibilityHint("Adds one")
        .accessibilityAddTraits(.isButton)
    }
}

private struct SourcesBlock: View {
    let report: Report

    var body: some View {
        let largest = report.sources.first?.value ?? 1
        Block("Where the damage comes from") {
            VStack(spacing: 14) {
                ForEach(report.sources) { source in
                    HStack(spacing: 12) {
                        RowIcon(path: source.icon, id: source.id)
                        VStack(spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(source.name)
                                Spacer()
                                Text(source.value.damage).display(.headline)
                                Text((source.value / report.headline).formatted(.percent.precision(.fractionLength(0)))).font(.subheadline).foregroundStyle(.secondary).frame(minWidth: 40, alignment: .trailing)
                            }
                            .monospacedDigit()
                            Bar(fraction: source.value / largest)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .panel()
            if !report.multipliers.isEmpty {
                DisclosureGroup("Multipliers on the target") {
                    VStack(spacing: 8) { ForEach(report.multipliers, id: \.label) { LabeledContent($0.label, value: $0.value.multiplier) } }.padding(.top, 10)
                }
                .panel()
            }
        }
    }
}

private struct HitsBlock: View {
    let report: Report
    @ScaledMetric private var statWidth = 64.0

    var body: some View {
        Block("Damage numbers") {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(report.hits) { hit in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(abs(hit.count - 1) < 0.01 ? hit.label : "\(hit.label) ×\(hit.count.formatted(.number.precision(.fractionLength(0...1))))").font(.subheadline.weight(.semibold))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: statWidth), alignment: .leading)], alignment: .leading) {
                            Stat(name: "Normal", value: hit.normal?.damage ?? "None")
                            Stat(name: "Crit", value: hit.critical?.damage ?? "None")
                            Stat(name: "Damage", value: hit.percent.percent)
                            Stat(name: "Proc", value: hit.proc.formatted())
                        }
                    }
                    if hit.id != report.hits.last?.id { Divider() }
                }
            }
            .panel()
            Footnote(report.build.target.health == "low" ? "Per hit, against the target at 25% health." : "Per hit, against the target at full health.")
        }
    }
}

private struct KillsBlock: View {
    let kills: [Report.Kill]

    var body: some View {
        Block("On each kill") {
            VStack(spacing: 14) {
                ForEach(kills) { kill in
                    HStack(spacing: 12) {
                        RowIcon(path: "items/\(kill.id)", id: kill.id)
                        VStack(alignment: .leading) {
                            Text(kill.name)
                            Text(kill.note).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(kill.damage.damage).display(.headline).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .panel()
            Footnote("Before armor. Not included in DPS.")
        }
    }
}
