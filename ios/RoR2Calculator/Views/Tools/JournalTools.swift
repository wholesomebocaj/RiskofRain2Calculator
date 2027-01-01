import SwiftUI

/// Tick items off as they turn up in the game.
struct ShoppingTool: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let list = store.shopping {
            progress(list)
            items(list)
            WideButton(title: "Use what I have as my build") { store.load(list.buildSoFar) }
                .disabled(list.foundCount == 0 || store.build == list.buildSoFar)
            Button("Start another list", role: .destructive) { store.shopping = nil }.buttonStyle(.bordered).buttonBorderShape(.capsule)
            Footnote("Tap an item each time you pick one up. Hold it to take one back.")
        } else {
            choices
        }
    }

    @ViewBuilder private var choices: some View {
        Text("Pick the build you're going for. Tick things off as you find them, and it keeps track of what's left.").foregroundStyle(.secondary).multilineTextAlignment(.center)
        if store.build.itemCount > 0 { choice(String(localized: "Your build now"), store.build) }
        ForEach(store.saved.filter { $0.build.itemCount > 0 }) { choice($0.name, $0.build) }
        if store.build.itemCount == 0, store.saved.allSatisfy({ $0.build.itemCount == 0 }) {
            ContentUnavailableView("No builds with items", systemImage: "cart", description: Text("Add some items to your build, or load a starter build, then come back."))
        }
    }

    private func choice(_ name: String, _ build: Build) -> some View {
        Button { store.shopping = ShoppingList(name: name, goal: build) } label: {
            HStack(spacing: 14) {
                GameArt(path: "survivors/\(build.survivor)").frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).display(.title3)
                    Text("^[\(build.itemCount) item](inflect: true)").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .panel(padding: 12)
            .contentShape(.rect)
        }
        .buttonStyle(TileButtonStyle())
    }

    private func progress(_ list: ShoppingList) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(list.name).display(.title2)
                Spacer()
                Text("\(list.foundCount) of \(list.goal.itemCount)").display(.title3).monospacedDigit().contentTransition(.numericText())
            }
            Bar(fraction: Double(list.foundCount) / Double(max(1, list.goal.itemCount)))
            if list.isDone { Text("That's everything. Go and win.").foregroundStyle(Color.up) }
        }
        .tint(.survivor(list.goal.survivor))
        .panel()
        .animation(.snappy, value: list)
        .sensoryFeedback(.selection, trigger: list.foundCount)
        .sensoryFeedback(.success, trigger: list.isDone) { _, isDone in isDone }
    }

    private func items(_ list: ShoppingList) -> some View {
        VStack(spacing: 2) {
            ForEach(store.catalog.items.filter { list.goal.items[$0.id] != nil }) { item in
                let found = list.count(item.id), wanted = list.goal.items[item.id] ?? 0
                Button { store.shopping?.add(item.id, 1) } label: {
                    HStack(spacing: 12) {
                        ItemArt(id: item.id, name: item.name, color: item.color, size: 44)
                        Text(item.name).strikethrough(found == wanted).foregroundStyle(found == wanted ? .secondary : .primary)
                        Spacer()
                        Text("\(found) / \(wanted)").display(.headline).monospacedDigit().contentTransition(.numericText())
                        Image(systemName: found == wanted ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(found == wanted ? Color.up : .secondary).accessibilityHidden(true)
                    }
                    .padding(8)
                    .contentShape(.rect)
                }
                .buttonStyle(TileButtonStyle())
                .contextMenu {
                    Button("Take one back", systemImage: "minus") { store.shopping?.add(item.id, -1) }.disabled(found == 0)
                    Button("Got them all", systemImage: "checkmark") { store.shopping?.add(item.id, wanted) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(item.name)
                .accessibilityValue("\(found) of \(wanted)")
            }
        }
        .panel(padding: 6)
        .animation(.snappy, value: list)
    }
}

/// Every run you've written down, and how you're doing.
struct RunLogTool: View {
    @Environment(Store.self) private var store
    @State private var editing: RunEntry?
    @State private var filter: RunClock.Difficulty?

    var body: some View {
        let runs = store.runs.filter { filter == nil || $0.difficulty == filter }
        let record = RunRecord(runs)
        WideButton(title: "Add a run") { editing = RunEntry(survivor: store.build.survivor, difficulty: store.timer.difficulty) }
            .sheet(item: $editing) { RunEditor(run: $0).presentationBackground(Color.sheet) }
        if store.runs.isEmpty {
            ContentUnavailableView("No runs yet", systemImage: "book.closed", description: Text("Add one here, or end a run on the run timer and it's written down for you."))
        } else {
            Picker("Difficulty", selection: $filter) {
                Text("All").tag(RunClock.Difficulty?.none)
                ForEach(RunClock.Difficulty.allCases) { Text($0.name).tag(RunClock.Difficulty?.some($0)) }
            }
            .pickerStyle(.segmented)
            RecordGrid(record: record)
            if runs.count > 1 { SurvivorRecords(runs: runs) }
            Block("Runs") {
                LazyVStack(spacing: 10) {
                    ForEach(runs) { run in
                        Button { editing = run } label: { RunCard(run: run, survivor: store.name(ofSurvivor: run.survivor)) }
                            .buttonStyle(TileButtonStyle())
                            .contextMenu {
                                if let build = run.build { Button("Use this build", systemImage: "square.and.arrow.down") { store.load(build) } }
                                Button("Delete", systemImage: "trash", role: .destructive) { withAnimation(.snappy) { store.deleteRun(run.id) } }
                            }
                    }
                }
                Footnote("Tap a run to change it. Hold it to delete it or load its build.")
            }
        }
    }
}

private struct RecordGrid: View {
    let record: RunRecord
    @ScaledMetric private var statWidth = 92.0

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: statWidth), alignment: .topLeading)], alignment: .leading, spacing: 18) {
            Stat(name: "Runs", value: record.runs.formatted())
            Stat(name: "Won", value: record.wins.formatted())
            Stat(name: "Win rate", value: record.winRate.percent)
            Stat(name: "Wins in a row", value: record.streak.formatted())
            if let fastest = record.fastestWin { Stat(name: "Fastest win", value: RunCard.time(fastest)) }
            Stat(name: "Time played", value: RunCard.time(record.minutes))
        }
        .panel()
    }
}

private struct SurvivorRecords: View {
    let runs: [RunEntry]
    @Environment(Store.self) private var store

    var body: some View {
        let groups = Dictionary(grouping: runs, by: \.survivor).map { (id: $0.key, record: RunRecord($0.value)) }.sorted { ($0.record.runs, $1.id) > ($1.record.runs, $0.id) }
        if groups.count > 1 {
            Block("By survivor") {
                VStack(spacing: 2) {
                    ForEach(groups, id: \.id) { group in
                        RankRow(icon: "survivors/\(group.id)", title: store.name(ofSurvivor: group.id), detail: nil, value: "\(group.record.wins) of \(group.record.runs) won", fraction: group.record.winRate, color: .survivor(group.id))
                    }
                }
                .panel(padding: 6)
            }
        }
    }
}

private struct RunCard: View {
    let run: RunEntry
    let survivor: String

    static func time(_ minutes: Int) -> String { Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow)) }

    var body: some View {
        HStack(spacing: 14) {
            GameArt(path: "survivors/\(run.survivor)").frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(survivor).display(.title3)
                    Spacer()
                    Text(run.hasWon ? "Won" : "Died").font(.subheadline.weight(.heavy)).foregroundStyle(run.hasWon ? Color.up : .down)
                }
                Text("\(Text(run.difficulty.name)), \(Self.time(run.minutes)), ^[\(run.stages) stage](inflect: true)").font(.subheadline).foregroundStyle(.secondary)
                Text(run.date, format: .dateTime.day().month().year()).font(.caption).foregroundStyle(.secondary)
                if !run.note.isEmpty { Text(run.note).font(.subheadline).lineLimit(3).multilineTextAlignment(.leading).padding(.top, 2) }
            }
        }
        .panel(padding: 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct RunEditor: View {
    @State var run: RunEntry
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Result", selection: $run.hasWon) { Text("Won").tag(true); Text("Died").tag(false) }.pickerStyle(.segmented)
                    Picker("Survivor", selection: $run.survivor) { ForEach(store.catalog.survivors) { Text($0.name).tag($0.id) } }
                    Picker("Difficulty", selection: $run.difficulty) { ForEach(RunClock.Difficulty.allCases) { Text($0.name).tag($0) } }
                }
                Section {
                    LabeledContent("Minutes") { TextField("Minutes", value: $run.minutes, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    Stepper("Stages cleared: \(run.stages)", value: $run.stages, in: 0...999)
                    DatePicker("Date", selection: $run.date, in: ...Date.now, displayedComponents: .date)
                }
                Section { TextField("What happened?", text: $run.note, axis: .vertical).lineLimit(2...6) }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Run")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        run.minutes = min(99_999, max(0, run.minutes))
                        store.log(run)
                        dismiss()
                    }
                }
            }
        }
        .tint(.survivor(run.survivor))
    }
}

// MARK: Tier list

/// Your own S to D ranking of survivors or items.
struct TierListTool: View {
    @Environment(Store.self) private var store
    @State private var group: Tier?
    @State private var row = 0
    @State private var isClearing = false
    @ScaledMetric private var tile = 52.0

    fileprivate static let letters = ["S", "A", "B", "C", "D"]
    fileprivate static let colors = [Color(hex: 0xFF7F7F), Color(hex: 0xFFBF7F), Color(hex: 0xFFE97F), Color(hex: 0xB5E37A), Color(hex: 0x8FC7F2)]

    private var entries: [RankedEntry] {
        guard let group else { return store.catalog.survivors.map { RankedEntry(path: "survivors/\($0.id)", name: $0.name, color: .survivor($0.id)) } }
        return store.catalog.items.filter { $0.rarity == group.rawValue }.map { RankedEntry(path: "items/\($0.id)", name: $0.name, color: $0.color) }
    }

    var body: some View {
        let entries = entries
        let rows = Self.letters.indices.map { index in entries.filter { store.ranks[$0.path] == index } }
        let unranked = entries.filter { store.ranks[$0.path] == nil }
        Picker("What to rank", selection: $group) {
            Text("Survivors").tag(Tier?.none)
            ForEach(Tier.allCases) { tier in Text("\(Text(tier.name)) items").tag(Tier?.some(tier)) }
        }
        .pickerStyle(.menu)
        VStack(spacing: 6) {
            ForEach(Self.letters.indices, id: \.self) { index in
                HStack(spacing: 8) {
                    Button { row = index } label: {
                        Text(Self.letters[index]).display(.title).foregroundStyle(.black)
                            .frame(width: 52).frame(minHeight: tile + 8, maxHeight: .infinity)
                            .background(Self.colors[index], in: .rect(cornerRadius: 12))
                            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white, lineWidth: row == index ? 3 : 0) }
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityLabel("Row \(Self.letters[index])")
                    .accessibilityAddTraits(row == index ? .isSelected : [])
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tile), spacing: 6)], alignment: .leading, spacing: 6) {
                        ForEach(rows[index]) { entry in tileButton(entry) { store.ranks[entry.path] = nil } }
                    }
                    .frame(maxWidth: .infinity, minHeight: tile + 8, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)   // so the letter is as tall as its row
                .padding(4)
                .background(.white.opacity(0.055), in: .rect(cornerRadius: 16))
            }
        }
        .animation(.snappy, value: store.ranks)
        .sensoryFeedback(.selection, trigger: store.ranks)
        if !unranked.isEmpty {
            Block("Tap to put in row \(Self.letters[row])") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: tile), spacing: 8)], spacing: 8) {
                    ForEach(unranked) { entry in tileButton(entry) { store.ranks[entry.path] = row } }
                }
                .panel(padding: 12)
                .animation(.snappy, value: store.ranks)
            }
        }
        HStack(spacing: 10) {
            ShareLink(item: TierListPicture(title: title, rows: rows), preview: SharePreview("My tier list")) { Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 32) }
                .disabled(rows.allSatisfy(\.isEmpty))
            Button("Start over", role: .destructive) { isClearing = true }
                .disabled(rows.allSatisfy(\.isEmpty))
                .confirmationDialog("Clear this tier list?", isPresented: $isClearing, titleVisibility: .visible) {
                    Button("Clear it", role: .destructive) { for entry in entries { store.ranks[entry.path] = nil } }
                }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        Footnote("Tap a letter to choose a row, then tap pictures to put them in it. Tap one again to take it out.")
    }

    private var title: String {
        guard let group else { return String(localized: "Survivors") }
        return group.rawValue.capitalized + " items"
    }

    private func tileButton(_ entry: RankedEntry, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            GameArt(path: entry.path).padding(3).frame(width: tile, height: tile)
                .background(entry.color.opacity(0.2), in: .rect(cornerRadius: 12))
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityLabel(entry.name)
    }
}

private struct RankedEntry: Identifiable, Hashable, Sendable {
    let path, name: String
    let color: Color
    var id: String { path }
}

private struct TierListPicture: Transferable {
    let title: String
    let rows: [[RankedEntry]]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.png() }.suggestedFileName("RoR2 tier list.png")
    }

    @MainActor private func png() throws -> Data {
        let renderer = ImageRenderer(content: TierListPoster(picture: self).environment(\.colorScheme, .dark))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}

private struct TierListPoster: View {
    let picture: TierListPicture
    private static let perRow = 7

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(picture.title).font(.system(size: 30, weight: .heavy)).fontWidth(.condensed).padding(.bottom, 6)
            ForEach(picture.rows.indices, id: \.self) { index in
                HStack(spacing: 8) {
                    Text(TierListTool.letters[index]).font(.system(size: 30, weight: .heavy)).fontWidth(.condensed).foregroundStyle(.black)
                        .frame(width: 48).frame(minHeight: 48, maxHeight: .infinity).background(TierListTool.colors[index], in: .rect(cornerRadius: 10))
                    icons(picture.rows[index])
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(4)
                .background(.white.opacity(0.06), in: .rect(cornerRadius: 13))
            }
            Text("riskofrain2calculator.netlify.app").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.45)).padding(.top, 8)
        }
        .padding(20)
        .frame(width: 440)
        .background(Color.ground)
        .foregroundStyle(.white)
    }

    private func icons(_ row: [RankedEntry]) -> some View {
        // Not lazy, because the renderer could cut a lazy grid short.
        Grid(alignment: .leading, horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(Array(stride(from: 0, to: row.count, by: Self.perRow)), id: \.self) { start in
                GridRow {
                    ForEach(row[start..<min(start + Self.perRow, row.count)]) { entry in
                        GameArt(path: entry.path).padding(3).frame(width: 42, height: 42).background(entry.color.opacity(0.2), in: .rect(cornerRadius: 9))
                    }
                }
            }
        }
    }
}
