import SwiftUI

/// Endless chests, and a record of everything that's come out of them.
struct ChestsTool: View {
    @Environment(Store.self) private var store
    @State private var latest: Found?
    @State private var isOpening = false
    @State private var isClearing = false
    @ScaledMetric private var tile = 44.0

    private struct Found: Equatable { let id = UUID(); let item: Catalog.Item; let isNew: Bool }
    private struct Kind: Identifiable { let id: String; let name: LocalizedStringKey; let cost: Int }
    private static let kinds = [Kind(id: "small", name: "Small", cost: 25), Kind(id: "large", name: "Large", cost: 50), Kind(id: "legendary", name: "Legendary", cost: 400)]

    var body: some View {
        let pool = store.catalog.items.filter { ["common", "uncommon", "legendary"].contains($0.rarity) }
        let history = store.chests
        VStack(spacing: 10) {
            if let latest {
                ItemArt(id: latest.item.id, name: latest.item.name, color: latest.item.color, size: 132)
                    .id(latest.id)
                    .transition(.asymmetric(insertion: .scale(scale: 0.4).combined(with: .opacity), removal: .identity))
                Text(latest.item.name).display(.title).foregroundStyle(latest.item.color).multilineTextAlignment(.center)
                Text(latest.isNew ? "New!" : "You've had ^[\(history.found[latest.item.id] ?? 1) of these](inflect: true)").font(.subheadline).foregroundStyle(latest.isNew ? Color.up : .secondary)
            } else {
                Image(systemName: "shippingbox.fill").font(.system(size: 80)).foregroundStyle(.tint).frame(height: 132).accessibilityHidden(true)
                Text("Open a chest").display(.title)
                Text("It's free. The gold is only for show.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 210)
        .panel()
        .accessibilityElement(children: .combine)
        .sensoryFeedback(trigger: latest) { _, new in new.map { $0.item.rarity == "legendary" ? .success : .impact } }
        HStack(spacing: 10) {
            ForEach(Self.kinds) { kind in
                Button { Task { await open(kind) } } label: {
                    VStack(spacing: 0) {
                        Text(kind.name).fontWeight(.semibold)
                        Text("$\(kind.cost)").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Open a \(Text(kind.name)) chest")
            }
        }
        HStack(alignment: .top) {
            Stat(name: "Opened", value: history.opened.formatted())
            Spacer()
            Stat(name: "Gold spent", value: Double(history.gold).damage)
            Spacer()
            Stat(name: "Since a legendary", value: history.drought.formatted())
        }
        .panel()
        let found = pool.count { history.found[$0.id] != nil }
        Block("Collection: \(found) of \(pool.count)") {
            VStack(alignment: .leading, spacing: 16) {
                ForEach([Tier.legendary, .uncommon, .common]) { tier in
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tile), spacing: 8)], alignment: .leading, spacing: 10) {
                        ForEach(pool.filter { $0.rarity == tier.rawValue }) { item in CollectionTile(item: item, count: history.found[item.id] ?? 0, size: tile) }
                    }
                }
            }
            .panel(padding: 12)
        }
        Button("Start over", role: .destructive) { isClearing = true }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).disabled(history.opened == 0)
            .confirmationDialog("Empty your collection?", isPresented: $isClearing, titleVisibility: .visible) {
                Button("Empty it", role: .destructive) { store.chests = ChestHistory(); latest = nil }
            }
        Footnote("The same odds as the game, with everything unlocked.")
    }

    private func open(_ kind: Kind) async {
        guard !isOpening else { return }
        isOpening = true
        defer { isOpening = false }
        guard let id = try? await store.lab.openChest(seed: .random(in: .min ... .max), kind: kind.id), let item = store.catalog.itemsByID[id] else { return }
        let isNew = store.chests.found[id] == nil
        withAnimation(.spring(duration: 0.35, bounce: 0.4)) {
            store.chests.add(id, isLegendary: item.rarity == "legendary", cost: kind.cost)
            latest = Found(item: item, isNew: isNew)
        }
    }
}

private struct CollectionTile: View {
    let item: Catalog.Item
    let count: Int
    let size: Double

    var body: some View {
        ZStack {
            if count > 0 {
                ItemArt(id: item.id, name: item.name, color: item.color, size: size)
                    .overlay(alignment: .bottomTrailing) { if count > 1 { CountBadge(count: count, color: item.color).offset(x: 4, y: 4) } }
            } else if let image = GameIcon.image("items/\(item.id)") {
                Image(uiImage: image).renderingMode(.template).resizable().scaledToFit().foregroundStyle(.white.opacity(0.13)).padding(size * 0.07)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(count > 0 ? "\(item.name), \(count)" : "Not found yet")
    }
}

/// Find the eight matching pairs.
struct PairsTool: View {
    @Environment(Store.self) private var store
    @AppStorage("pairsBest") private var best = 0
    @State private var cards: [Card] = []
    @State private var open: [Int] = []
    @State private var moves = 0

    private struct Card: Identifiable { let id: Int; let item: Catalog.Item; var isMatched = false }
    private var isDone: Bool { !cards.isEmpty && cards.allSatisfy(\.isMatched) }

    var body: some View {
        HStack {
            Stat(name: "Goes", value: moves.formatted())
            Spacer()
            Stat(name: "Best", value: best == 0 ? "None" : best.formatted())
        }
        .panel()
        .onChange(of: store.catalog.items.count, initial: true) { if cards.isEmpty { deal() } }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(cards) { card in
                let isUp = card.isMatched || open.contains(card.id)
                Button { turn(card.id) } label: { PairCard(item: card.item, isUp: isUp, isMatched: card.isMatched) }
                    .buttonStyle(TileButtonStyle())
                    .disabled(isUp)
                    .accessibilityLabel(isUp ? card.item.name : "Card \(card.id + 1), face down")
            }
        }
        .frame(maxWidth: 480)
        .sensoryFeedback(.selection, trigger: open)
        .sensoryFeedback(.success, trigger: isDone) { _, isDone in isDone }
        // Shows a wrong pair for a moment, then turns it back.
        .task(id: open) {
            guard open.count == 2 else { return }
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { open = [] }
        }
        if isDone { Text("Done in ^[\(moves) go](inflect: true)!").display(.title2).foregroundStyle(Color.up) }
        WideButton(title: isDone ? "Play again" : "Deal again", action: deal)
    }

    private func turn(_ id: Int) {
        // A third tap hides the wrong pair straight away, so quick players never wait.
        var next = open.count == 2 ? [] : open
        next.append(id)
        if next.count == 2 {
            moves += 1
            if cards[next[0]].item == cards[next[1]].item {
                for index in next { cards[index].isMatched = true }
                next = []
                if isDone { best = best == 0 ? moves : min(best, moves) }
            }
        }
        withAnimation(.snappy) { open = next }
    }

    private func deal() {
        let items = store.catalog.items.shuffled().prefix(8)
        let deck = (items + items).shuffled()
        withAnimation(.snappy) {
            cards = deck.enumerated().map { Card(id: $0.offset, item: $0.element) }
            open = []
            moves = 0
        }
    }
}

private struct PairCard: View {
    let item: Catalog.Item
    let isUp: Bool
    let isMatched: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(isUp ? item.color.opacity(0.22) : .white.opacity(0.09))
            .strokeBorder(isMatched ? item.color : .white.opacity(0.08), lineWidth: isMatched ? 2.5 : 1)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if isUp { GameArt(path: "items/\(item.id)").padding(8) } else { Image(systemName: "questionmark").font(.title.weight(.heavy)).foregroundStyle(.tertiary) }
            }
            .contentShape(.rect)
    }
}
