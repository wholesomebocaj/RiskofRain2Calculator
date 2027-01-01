import SwiftUI

struct SavedView: View {
    @Environment(Store.self) private var store
    @State private var isNaming = false
    @State private var name = ""
    @State private var linkFailed = false
    @State private var renaming: SavedBuild?

    var body: some View {
        // A List, so builds can be swiped away.
        List {
            Group {
                HStack(spacing: 10) {
                    Button { name = store.name(ofSurvivor: store.build.survivor); isNaming = true } label: {
                        Label("Save this build", systemImage: "plus").fontWeight(.semibold).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    PasteButton(payloadType: String.self) { links in
                        Task { @MainActor in linkFailed = await !store.open(link: links.first ?? "") }
                    }
                    .buttonBorderShape(.capsule)
                    .tint(Color(white: 0.24))
                }
                Footnote("Paste opens a build link copied from the website or a friend.")
                if store.saved.isEmpty {
                    ContentUnavailableView("No saved builds", systemImage: "bookmark", description: Text("Save one to come back to it later.")).padding(.vertical, 30)
                }
                ForEach(store.saved) { saved in
                    Button { store.load(saved.build) } label: { SavedCard(saved: saved) }
                        .buttonStyle(TileButtonStyle())
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") { name = saved.name; renaming = saved }
                            Button("Replace with your build now", systemImage: "arrow.triangle.2.circlepath") { store.overwrite(saved.id) }
                            Button("Delete", systemImage: "trash", role: .destructive) { store.delete([saved.id]) }
                        }
                }
                .onDelete { offsets in store.delete(Set(offsets.map { store.saved[$0].id })) }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        }
        .listStyle(.plain)
        .screenBackground(store.build.survivor)
        .navigationTitle("Saved")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            UndoButton()
            SettingsButton()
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
        .alert("That isn't a build link", isPresented: $linkFailed) {} message: { Text("Copy a link from the calculator's website, then paste it here.") }
    }
}

private struct SavedCard: View {
    let saved: SavedBuild
    @Environment(Store.self) private var store
    @State private var summary: Summary?

    var body: some View {
        let color = Color.survivor(saved.build.survivor)
        let items = store.catalog.items.filter { saved.build.items[$0.id] != nil }
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(saved.name).display(.title2)
                Text("\(store.name(ofSurvivor: saved.build.survivor)), level \(saved.build.level)").font(.subheadline).foregroundStyle(.secondary)
                Text(summary.map { "\($0.dps.damage) DPS" } ?? " ").display(.title3).monospacedDigit().foregroundStyle(color)
            }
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
        .task(id: saved.build) { summary = try? await store.lab.summary(saved.build) }
        .accessibilityElement(children: .combine)
    }
}
