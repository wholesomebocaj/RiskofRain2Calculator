import SwiftUI
import UniformTypeIdentifiers

/// A picture of a build, drawn only when it's actually shared.
struct BuildPicture: Transferable {
    let report: Report
    let survivor: String
    let items: [Catalog.Item]
    let target: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.png() }.suggestedFileName("RoR2 build.png")
    }

    @MainActor private func png() throws -> Data {
        let renderer = ImageRenderer(content: BuildPoster(picture: self).environment(\.colorScheme, .dark))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}

private struct BuildPoster: View {
    let picture: BuildPicture

    var body: some View {
        let report = picture.report, color = Color.survivor(report.build.survivor)
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(picture.survivor).font(.system(size: 34, weight: .heavy)).fontWidth(.condensed)
                    Text("\(report.skillName), level \(report.build.level)").font(.system(size: 15)).foregroundStyle(.white.opacity(0.7))
                    Text(report.headline.damage).font(.system(size: 64, weight: .black)).fontWidth(.condensed).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 8)
                    Text(caption).font(.system(size: 15)).foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
                GameArt(path: "portraits/\(report.build.survivor)").frame(width: 150, height: 150)
            }
            if !picture.items.isEmpty || report.build.equipment != nil { inventory(report) }
            Text("riskofrain2calculator.netlify.app").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
        }
        .padding(22)
        .frame(width: 400)
        .background(Color.ground)
        .overlay(alignment: .top) { color.frame(height: 6) }
        .foregroundStyle(.white)
    }

    private var caption: String {
        guard let time = picture.report.ttk else { return "DPS" }
        return "DPS, kills \(picture.target) in \(time.seconds)"
    }

    private func inventory(_ report: Report) -> some View {
        // A plain grid: the renderer doesn't scroll, so lazy containers could be cut short.
        let tiles = (report.build.equipment.map { [Tile.equipment($0)] } ?? []) + picture.items.map { Tile.item($0, report.build.items[$0.id] ?? 1) }
        return Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 9) {
            ForEach(Array(stride(from: 0, to: tiles.count, by: 7)), id: \.self) { start in
                GridRow {
                    ForEach(tiles[start..<min(start + 7, tiles.count)]) { tile in
                        switch tile {
                        case .equipment(let id):
                            GameArt(path: "equipment/\(id)").padding(3).frame(width: 44, height: 44).background(Color.equipment.opacity(0.25), in: .rect(cornerRadius: 10))
                        case .item(let item, let count):
                            ItemArt(id: item.id, name: item.name, color: item.color, size: 44)
                                .overlay(alignment: .bottomTrailing) { if count > 1 { CountBadge(count: count, color: item.color).offset(x: 3, y: 3) } }
                        }
                    }
                }
            }
        }
    }

    private enum Tile: Identifiable {
        case equipment(String), item(Catalog.Item, Int)
        var id: String { switch self { case .equipment(let id): "equipment/" + id; case .item(let item, _): item.id } }
    }
}

/// Share the build as a link or as a picture.
struct ShareMenu: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let report = store.report, let url = store.shareURL {
            let name = store.name(ofSurvivor: report.build.survivor)
            let picture = BuildPicture(
                report: report, survivor: name,
                items: store.catalog.items.filter { report.build.items[$0.id] != nil },
                target: store.catalog.enemies.first { $0.id == report.build.target.enemy }?.name ?? "the target")
            Menu("Share", systemImage: "square.and.arrow.up") {
                ShareLink(item: url) { Label("Link", systemImage: "link") }
                ShareLink(item: picture, preview: SharePreview("\(name) build")) { Label("Picture", systemImage: "photo") }
            }
        }
    }
}
