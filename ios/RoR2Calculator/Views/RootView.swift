import SwiftUI

struct RootView: View {
    enum Page: Hashable { case build, items, results, tools, saved }

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(Store.self) private var store
    @State private var page = Page.build
    @State private var width = 0.0
    @State private var toolPath: [Tool] = []
    @AppStorage("keepsAwake") private var keepsAwake = false

    var body: some View {
        let isWide = sizeClass == .regular && width >= Panes.minimumWidth
        // One TabView in both layouts, so folding or resizing never loses your place.
        // It spans the window, so the system can move its bars to the side on iPhone Duo.
        TabView(selection: $page) {
            Tab("Build", systemImage: "person.fill", value: .build) { NavigationStack { WithResults(isWide: isWide) { BuildView() } } }
            Tab("Items", systemImage: "square.grid.2x2.fill", value: .items) { NavigationStack { WithResults(isWide: isWide) { ItemsView() } } }
            if !isWide {
                Tab("Results", systemImage: "chart.bar.fill", value: .results) { NavigationStack { ResultsView() } }
            }
            Tab("Tools", systemImage: "wrench.and.screwdriver.fill", value: .tools) { NavigationStack(path: $toolPath) { WithResults(isWide: isWide) { ToolsView() } } }
            Tab("Saved", systemImage: "bookmark.fill", value: .saved) { NavigationStack { WithResults(isWide: isWide) { SavedView() } } }
        }
        // Build and Results already lead with this number.
        .tabViewBottomAccessory(isEnabled: !isWide && page == .items) { DPSBar { page = .results } }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .tint(.survivor(store.build.survivor))
        .onChange(of: keepsAwake, initial: true) { UIApplication.shared.isIdleTimerDisabled = keepsAwake }
        .onChange(of: Navigator.shared.request, initial: true) {
            guard let tool = Navigator.shared.request else { return }
            Navigator.shared.request = nil
            page = .tools
            toolPath = [tool]
        }
        .onChange(of: Navigator.shared.wantsResults) {
            guard Navigator.shared.wantsResults else { return }
            Navigator.shared.wantsResults = false
            if !isWide { page = .results }
        }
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

/// A page with the results beside it when there's room.
private struct WithResults<Page: View>: View {
    let isWide: Bool
    @ViewBuilder let page: Page
    @Environment(Store.self) private var store

    var body: some View {
        GeometryReader { proxy in
            let panes = isWide ? Self.panes(in: proxy) : nil
            HStack(spacing: 0) {
                page.frame(width: panes?.page)
                if let panes {
                    Divider().frame(width: panes.gap).ignoresSafeArea()
                    ResultsList().frame(width: panes.results)
                        .toolbar { ToolbarItem { ShareMenu() } }
                }
            }
        }
        .screenBackground(store.build.survivor)
    }

    private static func panes(in proxy: GeometryProxy) -> Panes {
        if #available(iOS 27.1, *), let fold = proxy.reservedRegions(kind: .division, options: .includeInactive).first {
            return Panes(width: proxy.size.width, fold: fold.frame, isFolded: fold.isActive)
        }
        return Panes(width: proxy.size.width)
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
                    ChangeBadge()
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

/// Undo sits in the same place on every editing screen. Hold it to redo.
struct UndoButton: View {
    @Environment(Store.self) private var store
    var body: some View {
        Menu("Undo", systemImage: "arrow.uturn.backward") {
            Button("Undo", systemImage: "arrow.uturn.backward") { store.undo() }.disabled(!store.canUndo)
            Button("Redo", systemImage: "arrow.uturn.forward") { store.redo() }.disabled(!store.canRedo)
        } primaryAction: { store.undo() }
            .disabled(!store.canUndo && !store.canRedo)
    }
}

/// What the last change did to your damage, for a couple of seconds.
struct ChangeBadge: View {
    @Environment(Store.self) private var store
    var body: some View {
        ZStack {
            if let change = store.change {
                Text(change.signedPercent).font(.subheadline.weight(.heavy)).monospacedDigit()
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(change > 0 ? Color.up : .down, in: .capsule)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy, value: store.change)
    }
}
