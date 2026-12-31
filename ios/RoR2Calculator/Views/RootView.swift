import SwiftUI

struct RootView: View {
    enum Page: Hashable { case build, items, results, saved }

    @Environment(\.horizontalSizeClass) private var width
    @Environment(Store.self) private var store
    @State private var page = Page.build

    var body: some View {
        // One TabView in both layouts, so folding or resizing never loses your place.
        let isWide = width == .regular
        HStack(spacing: 0) {
            TabView(selection: $page) {
                Tab("Build", systemImage: "person.fill", value: .build) { NavigationStack { BuildView() } }
                Tab("Items", systemImage: "square.grid.2x2.fill", value: .items) { NavigationStack { ItemsView() } }
                if !isWide {
                    Tab("Results", systemImage: "chart.bar.fill", value: .results) { NavigationStack { ResultsView(showsUndo: true) } }
                }
                Tab("Saved", systemImage: "bookmark.fill", value: .saved) { NavigationStack { SavedView() } }
            }
            // Build and Results already lead with this number.
            .tabViewBottomAccessory(isEnabled: !isWide && page == .items) { DPSBar { page = .results } }
            if isWide {
                Divider().ignoresSafeArea()
                NavigationStack { ResultsView(showsUndo: false) }.frame(maxWidth: 420)
            }
        }
        .tint(.survivor(store.build.survivor))
        .onChange(of: isWide) { if isWide, page == .results { page = .build } }
        .overlay {
            if let failure = store.failure {
                ContentUnavailableView {
                    Label("Something went wrong", systemImage: "exclamationmark.triangle")
                } description: { Text(failure) } actions: { if store.canUndo { Button("Undo") { store.undo() }.buttonStyle(.borderedProminent) } }
                    .background(Color.ground)
            }
        }
    }
}

/// The current DPS, visible while picking items.
private struct DPSBar: View {
    let showResults: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        Button(action: showResults) {
            HStack(spacing: 10) {
                if let report = store.report {
                    if let icon = report.skills.first(where: { $0.id == report.build.skill })?.icon { GameArt(path: icon).frame(width: 28, height: 28).clipShape(.rect(cornerRadius: 7)) }
                    Text(report.skillName).lineLimit(1)
                    Spacer()
                    Text("\(report.headline.damage) DPS").display(.title3).monospacedDigit().contentTransition(.numericText()).foregroundStyle(.tint)
                }
            }
            .padding(.horizontal)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)   // the system fixes this bar's height
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: store.report?.headline)
        .accessibilityHint("Shows the full results")
    }
}

/// Undo sits in the same place on every editing screen.
struct UndoButton: View {
    @Environment(Store.self) private var store
    var body: some View {
        Button("Undo", systemImage: "arrow.uturn.backward") { store.undo() }.disabled(!store.canUndo)
    }
}
