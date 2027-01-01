import Charts
import SwiftUI

struct ItemsView: View {
    @Environment(Store.self) private var store
    @State private var search = ""
    @State private var tier: Tier?
    @AppStorage("showsEveryItem") private var showsEveryItem = false
    @AppStorage("itemsPerTap") private var perTap = 1
    @State private var showsFavourites = false
    @AppStorage("sortsItemsByGain") private var sortsByGain = false
    @State private var detail: Catalog.Item?
    /// Each item's gain when the list was last put in order. Kept still while you tap, so tiles don't move under your finger.
    @State private var order: [String: Double] = [:]
    @State private var needsOrder = true

    private struct Situation: Equatable { let survivor: String; let skill: String?; let target: Build.Target; let sortsByGain: Bool }

    var body: some View {
        // Shown on each tile, so the grid itself says what's worth picking up.
        let gains = Dictionary(store.suggestions.map { ($0.id, $0.gain) }, uniquingKeysWith: { a, _ in a })
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                Inventory(detail: $detail)
                TierFilter(selection: $tier, showsFavourites: $showsFavourites)
                if sortsByGain {
                    let items = sections.flatMap(\.items).sorted { (order[$0.id] ?? 0, $1.name) > (order[$1.id] ?? 0, $0.name) }
                    if !items.isEmpty { ItemGrid(title: "Best first", color: .white, items: items, gains: gains, perTap: perTap, detail: $detail) }
                } else {
                    ForEach(sections, id: \.tier) { section in
                        ItemGrid(title: section.tier.name, color: section.tier.color, items: section.items, gains: gains, perTap: perTap, detail: $detail)
                    }
                }
                if tier == nil && !showsFavourites { EquipmentGrid(search: search) }
                if sections.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .screenBackground(store.build.survivor)
        .navigationTitle("Items")
        .toolbarTitleDisplayMode(.inlineLarge)
        .searchable(text: $search, prompt: "Name or effect")
        .onChange(of: Situation(survivor: store.build.survivor, skill: store.build.skill, target: store.build.target, sortsByGain: sortsByGain)) {
            needsOrder = true
            putInOrder()
        }
        .onChange(of: store.isRanking, initial: true) { putInOrder() }
        .toolbar {
            ToolbarItem { UndoButton() }
            ToolbarItem {
                Menu("More", systemImage: "ellipsis") {
                    Picker("Each tap adds", selection: $perTap) { ForEach([1, 5, 10], id: \.self) { Text($0, format: .number).tag($0) } }.pickerStyle(.menu)
                    Toggle("Best for this build first", isOn: $sortsByGain)
                    if sortsByGain { Button("Sort again", systemImage: "arrow.up.arrow.down") { needsOrder = true; putInOrder() } }
                    Toggle("Show items with no effect on damage", isOn: $showsEveryItem)
                    Section {
                        Button("Add ten random items", systemImage: "dice") { Task { await store.addRandomItems() } }
                        Button("Double every stack", systemImage: "multiply") { store.doubleItems() }.disabled(store.build.items.isEmpty)
                        Button("Halve every stack", systemImage: "divide") { store.halveItems() }.disabled(store.build.items.isEmpty)
                    }
                    Button("Clear items", systemImage: "trash", role: .destructive) { store.clearItems() }
                        .disabled(store.build.items.isEmpty && store.build.equipment == nil)
                }
            }
        }
        .sheet(item: $detail) { ItemDetail(item: $0).presentationDetents([.fraction(0.72), .large]).presentationBackground(Color.sheet) }
    }

    private func putInOrder() {
        guard needsOrder, !store.isRanking, !store.suggestions.isEmpty else { return }
        needsOrder = false
        withAnimation(.snappy) { order = Dictionary(store.suggestions.map { ($0.id, $0.gain) }, uniquingKeysWith: { a, _ in a }) }
    }

    private var sections: [(tier: Tier, items: [Catalog.Item])] {
        Tier.allCases.compactMap { t in
            guard tier == nil || tier == t else { return nil }
            let items = store.catalog.items.filter {
                $0.rarity == t.rawValue && ($0.modelled || showsEveryItem || showsFavourites) && (!showsFavourites || store.favourites.contains($0.id)) &&
                    (search.isEmpty || $0.name.localizedStandardContains(search) || $0.text.localizedStandardContains(search))
            }
            return items.isEmpty ? nil : (t, items)
        }
    }
}

/// What you're carrying, like the bar along the top of the game's screen.
private struct Inventory: View {
    @Binding var detail: Catalog.Item?
    @Environment(Store.self) private var store
    @ScaledMetric private var tile = 46.0

    var body: some View {
        let held = store.catalog.items.filter { store.build.items[$0.id] != nil }
        VStack(alignment: .leading, spacing: 12) {
            if held.isEmpty && store.build.equipment == nil {
                Text("Nothing picked up yet. Tap an item to add it, or hold it for details.").foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: tile), spacing: 9)], alignment: .leading, spacing: 11) {
                    if let equipment = store.build.equipment {
                        Button { store.edit { $0.equipment = nil } } label: {
                            GameArt(path: "equipment/\(equipment)").padding(3).frame(width: tile, height: tile)
                                .background(Color.equipment.opacity(0.22), in: .rect(cornerRadius: tile * 0.24))
                                .overlay { RoundedRectangle(cornerRadius: tile * 0.24).strokeBorder(Color.equipment.opacity(0.6)) }
                        }
                        .buttonStyle(TileButtonStyle())
                        .accessibilityLabel("Remove \(store.catalog.equipment.first { $0.id == equipment }?.name ?? "")")
                    }
                    ForEach(held) { item in
                        let count = store.build.items[item.id] ?? 0
                        Button { detail = item } label: {
                            ItemArt(id: item.id, name: item.name, color: item.color, size: tile)
                                .overlay(alignment: .bottomTrailing) { if count > 1 { CountBadge(count: count, color: item.color).offset(x: 4, y: 4) } }
                        }
                        .buttonStyle(TileButtonStyle())
                        .accessibilityLabel("\(item.name), \(count) held")
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(.snappy, value: store.build.items)
                Text("^[\(store.build.itemCount) item](inflect: true)").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .panel()
    }
}

private struct TierFilter: View {
    @Binding var selection: Tier?
    @Binding var showsFavourites: Bool
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if showsFavourites || !store.favourites.isEmpty {
                    Button { withAnimation(.snappy) { showsFavourites.toggle() } } label: {
                        Image(systemName: showsFavourites ? "star.fill" : "star").font(.subheadline.weight(.semibold))
                            .foregroundStyle(showsFavourites ? .black : .white)
                            .frame(width: 44, height: 36)
                            .background(.white.opacity(showsFavourites ? 1 : 0.13), in: .capsule)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityLabel("Favourites only")
                    .accessibilityAddTraits(showsFavourites ? .isSelected : [])
                }
                chip("All", color: .white, tier: nil)
                ForEach(Tier.allCases) { chip($0.name, color: $0.color, tier: $0) }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func chip(_ name: LocalizedStringKey, color: Color, tier: Tier?) -> some View {
        let isSelected = selection == tier
        return Button { withAnimation(.snappy) { selection = tier } } label: {
            Text(name).font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? .black : color)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(color.opacity(isSelected ? 1 : 0.13), in: .capsule)
                .frame(minHeight: 44)
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ItemGrid: View {
    let title: LocalizedStringKey
    let color: Color
    let items: [Catalog.Item]
    let gains: [String: Double]
    let perTap: Int
    @Binding var detail: Catalog.Item?
    @Environment(Store.self) private var store
    @ScaledMetric private var tileWidth = 78.0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).display(.title3).foregroundStyle(color).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 8, alignment: .top)], spacing: 14) {
                ForEach(items) { item in
                    ItemTile(item: item, color: item.color, count: store.build.items[item.id] ?? 0, gain: gains[item.id], perTap: perTap, isFavourite: store.favourites.contains(item.id)) { store.add(item.id, $0) } showDetail: { detail = item } toggleFavourite: { store.toggleFavourite(item.id) }
                }
            }
        }
    }
}

/// Tap to add one, hold for everything else.
private struct ItemTile: View {
    let item: Catalog.Item
    let color: Color
    let count: Int
    let gain: Double?
    let perTap: Int
    let isFavourite: Bool
    let change: (Int) -> Void
    let showDetail: () -> Void
    let toggleFavourite: () -> Void
    @ScaledMetric private var size = 66.0

    var body: some View {
        Button { change(perTap) } label: {
            VStack(spacing: 5) {
                ItemArt(id: item.id, name: item.name, color: color, size: size)
                    .overlay { RoundedRectangle(cornerRadius: size * 0.24).strokeBorder(color, lineWidth: count > 0 ? 2.5 : 0) }
                    .overlay(alignment: .topTrailing) { if count > 0 { CountBadge(count: count, color: color).offset(x: 6, y: -6).transition(.scale) } }
                Text(item.name).font(.caption2.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
                if let gain { Text(gain.signedPercent).font(.caption2.weight(.bold)).monospacedDigit().foregroundStyle(Color.up) }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(TileButtonStyle())
        .animation(.snappy, value: count)
        .sensoryFeedback(.impact(weight: .light), trigger: count)
        .contextMenu {
            Button("Details", systemImage: "chart.xyaxis.line", action: showDetail)
            Button(isFavourite ? "Remove from favourites" : "Add to favourites", systemImage: isFavourite ? "star.slash" : "star", action: toggleFavourite)
            Button("Add five", systemImage: "plus") { change(5) }
            if count > 0 {
                Button("Remove one", systemImage: "minus") { change(-1) }
                Button("Remove all", systemImage: "trash", role: .destructive) { change(-count) }
            }
        }
        .accessibilityLabel(count > 0 ? "\(item.name), \(count) held" : item.name)
        .accessibilityValue(gain.map { "\($0.signedPercent) DPS" } ?? "")
        .accessibilityHint("Adds \(perTap)")
    }
}

private struct EquipmentGrid: View {
    let search: String
    @Environment(Store.self) private var store
    @ScaledMetric private var tileWidth = 78.0
    @ScaledMetric private var size = 66.0

    var body: some View {
        let list = store.catalog.equipment.filter { search.isEmpty || $0.name.localizedStandardContains(search) }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Equipment").display(.title3).foregroundStyle(Color.equipment).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 8, alignment: .top)], spacing: 14) {
                    ForEach(list) { item in
                        let isHeld = store.build.equipment == item.id
                        Button { store.edit { $0.equipment = isHeld ? nil : item.id } } label: {
                            VStack(spacing: 5) {
                                GameArt(path: "equipment/\(item.id)").padding(5).frame(width: size, height: size)
                                    .background(Color.equipment.opacity(isHeld ? 0.35 : 0.14), in: .rect(cornerRadius: size * 0.24))
                                    .overlay { RoundedRectangle(cornerRadius: size * 0.24).strokeBorder(Color.equipment.opacity(isHeld ? 1 : 0.4), lineWidth: isHeld ? 2.5 : 1) }
                                Text(item.name).font(.caption2.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(.rect)
                        }
                        .buttonStyle(TileButtonStyle())
                        .sensoryFeedback(.selection, trigger: isHeld)
                        .accessibilityLabel(item.name)
                        .accessibilityHint(item.text)
                        .accessibilityAddTraits(isHeld ? .isSelected : [])
                    }
                }
                Footnote("You can carry one. Most add themselves to your skills, and the rest show up under Active effects.")
            }
        }
    }
}

private struct ItemDetail: View {
    let item: Catalog.Item
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var curve: [Double] = []
    @State private var selected: Int?

    var body: some View {
        let count = store.build.items[item.id] ?? 0
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ItemArt(id: item.id, name: item.name, color: item.color, size: 112).shadow(color: item.color.opacity(0.45), radius: 26)
                    VStack(spacing: 6) {
                        Text(item.name).display(.title).foregroundStyle(item.color).accessibilityAddTraits(.isHeader)
                        Text(store.report?.effects[item.id] ?? item.text).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    HStack {
                        CountControl(name: item.name, count: count) { store.add(item.id, $0) }
                        Spacer()
                        if let gain = store.suggestions.first(where: { $0.id == item.id })?.gain {
                            VStack(alignment: .trailing) {
                                Text(gain.signedPercent).display(.title3).monospacedDigit().foregroundStyle(Color.up)
                                Text("for one more").font(.caption).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .panel(padding: 12)
                    HStack(spacing: 8) {
                        ForEach([0, 1, 5, 10, 20], id: \.self) { preset in
                            Button { store.setCount(item.id, to: preset) } label: {
                                Text(preset, format: .number).display(.headline).frame(maxWidth: .infinity, minHeight: 44)
                                    .background(.white.opacity(count == preset ? 0.2 : 0.055), in: .rect(cornerRadius: 12))
                            }
                            .buttonStyle(TileButtonStyle())
                            .accessibilityLabel("Hold \(preset)")
                            .accessibilityAddTraits(count == preset ? .isSelected : [])
                        }
                    }
                    if item.modelled { chart(count: count).panel() }
                    if let url = URL(string: "https://riskofrain2.wiki.gg/wiki/" + (item.name.replacing(" ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")) {
                        Link("Read about it on the wiki", destination: url).padding(.vertical, 6)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", role: .close) { dismiss() } }
                ToolbarItem {
                    let isFavourite = store.favourites.contains(item.id)
                    Button(isFavourite ? "Remove from favourites" : "Add to favourites", systemImage: isFavourite ? "star.fill" : "star") { store.toggleFavourite(item.id) }
                }
            }
        }
        .tint(item.color)
        .task(id: store.build) { if item.modelled { curve = await store.curve(for: item.id) } }
    }

    @ViewBuilder private func chart(count: Int) -> some View {
        if let low = curve.min(), let high = curve.max(), high - low > high * 1e-6 {
            let shown = min(selected ?? count, curve.count - 1)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(curve[shown].damage) DPS").display(.title3)
                    Spacer()
                    Text("^[\(shown) stack](inflect: true)").foregroundStyle(.secondary)
                }
                .monospacedDigit()
                Chart {
                    ForEach(curve.indices, id: \.self) { n in
                        AreaMark(x: .value("Stacks", n), yStart: .value("Lowest", low), yEnd: .value("DPS", curve[n]))
                            .foregroundStyle(LinearGradient(colors: [item.color.opacity(0.35), item.color.opacity(0)], startPoint: .top, endPoint: .bottom))
                            .alignsMarkStylesWithPlotArea()
                        LineMark(x: .value("Stacks", n), y: .value("DPS", curve[n])).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                    PointMark(x: .value("Stacks", shown), y: .value("DPS", curve[shown])).symbolSize(110)
                }
                .foregroundStyle(item.color)
                .chartYScale(domain: low...high)
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { value in AxisGridLine().foregroundStyle(.white.opacity(0.08)); AxisValueLabel { Text((value.as(Double.self) ?? 0).damage) } } }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in AxisValueLabel() } }
                .chartXSelection(value: Binding(get: { selected }, set: { selected = $0.map { min(max($0, 0), curve.count - 1) } }))
                .frame(height: 170)
            }
        } else if curve.isEmpty {
            ProgressView().frame(maxWidth: .infinity, minHeight: 170)
        } else {
            Text("Stacking this changes nothing for the selected skill.").foregroundStyle(.secondary)
        }
    }
}
