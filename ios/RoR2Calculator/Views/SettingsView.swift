import SwiftUI
import UniformTypeIdentifiers

/// The colours the app icon comes in. `tools/app-icons.py` draws them under the same names.
enum AppIcon: String, CaseIterable, Identifiable {
    case classic = "Classic", midnight = "Midnight", ember = "Ember", amber = "Amber", gold = "Gold", cherry = "Cherry", bubblegum = "Bubblegum", grape = "Grape"
    case void = "Void", ocean = "Ocean", ice = "Ice", mint = "Mint", acid = "Acid", terminal = "Terminal", graphite = "Graphite", snow = "Snow"

    var id: Self { self }
    var preview: String { "IconPreview-\(rawValue)" }
    /// The name iOS knows it by. The default icon has none.
    var alternateName: String? { self == .classic ? nil : "AppIcon-\(rawValue)" }

    @MainActor static var current: AppIcon {
        let name = UIApplication.shared.alternateIconName
        return allCases.first { $0.alternateName == name } ?? .classic
    }
}

struct SettingsButton: View {
    var body: some View {
        NavigationLink { SettingsView() } label: { Label("Settings", systemImage: "gearshape.fill") }
    }
}

struct SettingsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                Block("App icon") { IconPicker().panel() }
                LookAndFeel()
                BackupBlock()
                CoffeeLink()
                Block("How the maths works") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Each hit rolls every on-hit item using its proc coefficient and your luck. Whatever procs can proc the remaining items, but an item appears only once in a chain. The target then applies crits, armor and the rest. Chances are averaged, so DPS is what you'd see over a long fight.")
                        Text("Every hit is assumed to land, and damage falloff is ignored. Items that depend on the situation count as active unless you switch them off under Active effects.")
                        Text("Damage from allies, drones and minions is not counted.")
                    }
                    .panel()
                }
                Block("Credits") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("This is an unofficial fan-made calculator for Risk of Rain 2. It is not affiliated with or endorsed by Gearbox, 2K or Take-Two. The game and its artwork belong to their owners.")
                        Link("Game data and icons from the Risk of Rain 2 Wiki", destination: URL(string: "https://riskofrain2.wiki.gg")!)
                        Link("Source code on GitHub", destination: URL(string: "https://github.com/wholesomebocaj/RiskofRain2Calculator")!)
                    }
                    .panel()
                }
                Block("Privacy") { Text("Your builds stay on this device. The app collects nothing.").panel() }
            }
            .padding()
            .frame(maxWidth: 700)   // a comfortable line length on iPad
            .frame(maxWidth: .infinity)
        }
        .screenBackground(store.build.survivor)
        .navigationTitle("Settings")
        .toolbarTitleDisplayMode(.inline)
    }
}

private struct LookAndFeel: View {
    @AppStorage("background") private var background = Backdrop.Style.survivor
    @AppStorage("keepsAwake") private var keepsAwake = false

    var body: some View {
        Block("Screen") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Background").accessibilityHidden(true)
                Picker("Background", selection: $background) { ForEach(Backdrop.Style.allCases) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
                Divider()
                Toggle("Keep the screen on", isOn: $keepsAwake)
            }
            .panel()
            Footnote("Keeping the screen on is handy when your phone is propped up beside the game. It uses more battery.")
        }
    }
}

/// Saves every saved build to a file, and reads one back.
private struct BackupBlock: View {
    @Environment(Store.self) private var store
    @State private var isOpening = false
    @State private var message: LocalizedStringKey?

    var body: some View {
        Block("Backup") {
            VStack(alignment: .leading, spacing: 14) {
                ShareLink(item: BackupFile(backup: Backup(builds: store.saved, runs: store.runs)), preview: SharePreview("RoR2 backup")) { Label("Back up to a file", systemImage: "square.and.arrow.up") }
                    .disabled(store.saved.isEmpty && store.runs.isEmpty)
                Divider()
                Button("Bring back from a file", systemImage: "square.and.arrow.down") { isOpening = true }
            }
            .panel()
            Footnote("The file holds your saved builds and your run log. Bringing it back adds what you don't already have, and never replaces or deletes anything.")
        }
        .fileImporter(isPresented: $isOpening, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            Task { await open(url) }
        }
        .alert("Backup", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } }), presenting: message) { _ in } message: { Text($0) }
    }

    private func open(_ url: URL) async {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let added = await store.restore(data) else {
            message = "That file isn't a backup from this app."
            return
        }
        message = added == (0, 0) ? "You already have everything in that file." : "Added ^[\(added.builds) build](inflect: true) and ^[\(added.runs) run](inflect: true)."
    }
}

private struct BackupFile: Transferable {
    let backup: Backup
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try JSONEncoder().encode($0.backup) }.suggestedFileName("RoR2 backup.json")
    }
}

private struct CoffeeLink: View {
    var body: some View {
        Link(destination: URL(string: "https://buymeacoffee.com/wholesomebocaj")!) {
            HStack(spacing: 14) {
                Image(systemName: "cup.and.saucer.fill").font(.title2).foregroundStyle(.tint).accessibilityHidden(true)
                Text("Buy me a coffee").font(.headline).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.right").foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .panel()
            .contentShape(.rect)
        }
        .buttonStyle(TileButtonStyle())
    }
}

private struct IconPicker: View {
    @State private var current = AppIcon.current
    @State private var hasFailed = false
    @ScaledMetric private var tile = 70.0

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tile), spacing: 8)], spacing: 16) {
            ForEach(AppIcon.allCases) { icon in
                IconTile(icon: icon, isSelected: icon == current) { choose(icon) }
            }
        }
        .sensoryFeedback(.selection, trigger: current)
        .alert("The icon couldn't be changed", isPresented: $hasFailed) {} message: { Text("Please try again.") }
    }

    private func choose(_ icon: AppIcon) {
        guard icon != current else { return }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateName)
                current = icon
            } catch { hasFailed = true }
        }
    }
}

private struct IconTile: View {
    let icon: AppIcon
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: 7) {
                Image(icon.preview).resizable().interpolation(.high).frame(width: 60, height: 60)
                    .clipShape(.rect(cornerRadius: 14))
                    .padding(4)
                    .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.tint, lineWidth: 2.5).opacity(isSelected ? 1 : 0) }
                Text(icon.rawValue).font(.caption).fontWeight(isSelected ? .bold : .regular)
                    .foregroundStyle(isSelected ? .primary : .secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(TileButtonStyle())
        .animation(.snappy, value: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(icon.rawValue)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
