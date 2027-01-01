import SwiftUI

struct SavedView: View {
    @Environment(Store.self) private var store
    @State private var isNaming = false
    @State private var name = ""
    @State private var pasteResult: LocalizedStringKey?
    @State private var renaming: SavedBuild?
    @State private var noting: SavedBuild?
    @State private var search = ""
    @AppStorage("savedOrder") private var order = Order.newest
    @State private var summaries: [UUID: Summary] = [:]

    private enum Order: String { case newest, name, damage }

    /// Pinned builds always come first.
    private var shown: [SavedBuild] {
        let found = store.saved.filter { saved in
            search.isEmpty || saved.name.localizedStandardContains(search) || saved.note?.localizedStandardContains(search) == true
                || store.name(ofSurvivor: saved.build.survivor).localizedStandardContains(search)
        }
        let sorted = switch order {
        case .newest: found
        case .name: found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .damage: found.sorted { (summaries[$0.id]?.dps ?? 0) > (summaries[$1.id]?.dps ?? 0) }
        }
        return sorted.filter { $0.isPinned == true } + sorted.filter { $0.isPinned != true }
    }

    var body: some View {
        // A List, so builds can be swiped away.
        List {
            Group {
                HStack(spacing: 10) {
                    Button { name = store.suggestedName; isNaming = true } label: {
                        Label("Save this build", systemImage: "plus").fontWeight(.semibold).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    PasteButton(payloadType: String.self) { links in
                        Task { @MainActor in await paste(links.first ?? "") }
                    }
                    .buttonBorderShape(.capsule)
                    .tint(Color(white: 0.24))
                }
                Footnote("Paste opens a build link, or reads a list like \"3x Crowbar, Ukulele\".")
                if store.saved.isEmpty {
                    ContentUnavailableView("No saved builds", systemImage: "bookmark", description: Text("Save one to come back to it later.")).padding(.vertical, 30)
                }
                ForEach(shown) { saved in
                    Button { store.load(saved.build) } label: { SavedCard(saved: saved, summary: summaries[saved.id]) }
                        .buttonStyle(TileButtonStyle())
                        .swipeActions(edge: .leading) {
                            Button(saved.isPinned == true ? "Unpin" : "Pin", systemImage: saved.isPinned == true ? "pin.slash" : "pin") { store.togglePin(saved.id) }.tint(.orange)
                        }
                        .swipeActions(edge: .trailing) { Button("Delete", systemImage: "trash", role: .destructive) { store.delete([saved.id]) } }
                        .contextMenu {
                            Button(saved.isPinned == true ? "Unpin" : "Pin to the top", systemImage: saved.isPinned == true ? "pin.slash" : "pin") { store.togglePin(saved.id) }
                            Button("Rename", systemImage: "pencil") { name = saved.name; renaming = saved }
                            Button(saved.note == nil ? "Add a note" : "Edit the note", systemImage: "note.text") { name = saved.note ?? ""; noting = saved }
                            Button("Compare with your build", systemImage: "arrow.left.arrow.right") {
                                Task { await store.compare(with: saved); Navigator.shared.wantsResults = true }
                            }
                            Button("Duplicate", systemImage: "plus.square.on.square") { store.duplicate(saved.id) }
                            Button("Replace with your build now", systemImage: "arrow.triangle.2.circlepath") { store.overwrite(saved.id) }
                            Button("Delete", systemImage: "trash", role: .destructive) { store.delete([saved.id]) }
                        }
                }
                if shown.isEmpty, !store.saved.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        }
        .listStyle(.plain)
        .screenBackground(store.build.survivor)
        .navigationTitle("Saved")
        .toolbarTitleDisplayMode(.inlineLarge)
        .searchable(text: $search, prompt: "Name, note or survivor")
        .task(id: store.saved.map(\.build)) {
            for saved in store.saved {
                guard let summary = try? await store.lab.summary(saved.build) else { continue }
                guard !Task.isCancelled else { return }
                summaries[saved.id] = summary
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Menu("Sort", systemImage: "arrow.up.arrow.down") {
                    Picker("Sort", selection: $order) {
                        Text("Newest first").tag(Order.newest)
                        Text("By name").tag(Order.name)
                        Text("Most damage first").tag(Order.damage)
                    }
                }
                UndoButton()
                SettingsButton()
            }
        }
        .alert("Note", isPresented: Binding(get: { noting != nil }, set: { if !$0 { noting = nil } }), presenting: noting) { saved in
            TextField("What's it for?", text: $name, axis: .vertical)
            Button("Cancel", role: .cancel) {}
            Button("Save") { store.setNote(saved.id, to: name.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        .alert("Name this build", isPresented: $isNaming) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { store.save(as: trimmed) }
            }
        } message: { Text("Using an existing name replaces that build.") }
        .alert("Rename this build", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { saved in
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { store.rename(saved.id, to: trimmed) }
            }
        }
        .alert("Paste", isPresented: Binding(get: { pasteResult != nil }, set: { if !$0 { pasteResult = nil } }), presenting: pasteResult) { _ in } message: { Text($0) }
    }

    private func paste(_ text: String) async {
        switch await store.open(pasted: text) {
        case .build, .list(unknown: 0): break
        case .list(let unknown): pasteResult = "Loaded the items, but couldn't make sense of ^[\(unknown) entry](inflect: true)."
        case .nothing: pasteResult = "There's no build in that. Copy a link from the calculator's website, or a list of items with commas between them."
        }
    }
}

private struct SavedCard: View {
    let saved: SavedBuild
    @Environment(Store.self) private var store
    let summary: Summary?

    var body: some View {
        let color = Color.survivor(saved.build.survivor)
        let items = store.catalog.items.filter { saved.build.items[$0.id] != nil }
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(saved.name).display(.title2)
                    if saved.isPinned == true { Image(systemName: "pin.fill").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Pinned") }
                }
                Text("\(store.name(ofSurvivor: saved.build.survivor)), level \(saved.build.level)").font(.subheadline).foregroundStyle(.secondary)
                Text(summary.map { "\($0.dps.damage) DPS" } ?? " ").display(.title3).monospacedDigit().foregroundStyle(color)
            }
            if let note = saved.note { Text(note).font(.subheadline).lineLimit(3) }
            if items.isEmpty {
                Text("No items").font(.subheadline).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 5) {
                    ForEach(items.prefix(6)) { ItemArt(id: $0.id, name: $0.name, color: $0.color, size: 30) }
                    if items.count > 6 { Text("+\(items.count - 6)").font(.subheadline.bold()).foregroundStyle(.secondary) }
                }
            }
        }
        .shadow(color: .ground.opacity(0.6), radius: 5)
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .leading)
        .background(alignment: .bottomTrailing) { Portrait(survivor: saved.build.survivor, size: 124) }
        .background(LinearGradient(colors: [color.opacity(0.10), color.opacity(0.38)], startPoint: .leading, endPoint: .trailing))
        .clipShape(.rect(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.09)) }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
