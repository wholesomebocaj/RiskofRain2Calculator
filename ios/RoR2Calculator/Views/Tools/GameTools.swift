import SwiftUI

/// Ten rounds, three items each, against the computer.
struct DraftTool: View {
    @Environment(Store.self) private var store
    @AppStorage("draftWins") private var wins = 0
    @AppStorage("draftLosses") private var losses = 0
    @AppStorage("dailyDraft") private var daily = ""
    @State private var deal: Deal?
    @State private var draft: Draft?
    @State private var build: Build?
    @State private var dps = 0.0
    @State private var round = 0
    @State private var rival: DraftRival?
    @State private var isChoosing = false

    private struct Deal: Equatable { let id = UUID(); let seed: Int32; let isDaily: Bool }
    private static let rounds = 10

    /// The same for everyone on the same date, e.g. 20270101.
    private static var today: Int32 {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now)
        return Int32((parts.year ?? 0) * 10000 + (parts.month ?? 0) * 100 + (parts.day ?? 0))
    }
    private var hasPlayedToday: Bool { daily.hasPrefix("\(Self.today):") }

    var body: some View {
        if let draft, let build {
            header(build)
            if round < draft.offers.count {
                offer(draft.offers[round], of: draft)
            } else if let rival {
                result(build, rival)
            } else {
                ProgressView()
            }
        } else {
            intro
        }
        Color.clear.frame(height: 0).task(id: deal) { await begin() }
    }

    @ViewBuilder private var intro: some View {
        Text("You get a survivor and ten choices of three items. Build more damage than the computer, which always grabs whatever helps most right now.").foregroundStyle(.secondary).multilineTextAlignment(.center)
        HStack {
            Stat(name: "Won", value: wins.formatted())
            Spacer()
            Stat(name: "Lost", value: losses.formatted())
        }
        .panel()
        WideButton(title: hasPlayedToday ? "Play today's again" : "Today's draft") { deal = Deal(seed: Self.today, isDaily: true) }
        if hasPlayedToday { Text("Today you got \(daily.split(separator: ":").last ?? "")% of the computer's damage.").font(.subheadline).foregroundStyle(.secondary) }
        Button("Random draft") { deal = Deal(seed: .random(in: .min ... .max), isDaily: false) }.buttonStyle(.bordered).buttonBorderShape(.capsule)
        Footnote("Today's draft is the same for everyone who plays it. Only your first go counts towards your record.")
    }

    private func header(_ build: Build) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                GameArt(path: "survivors/\(build.survivor)").frame(width: 56, height: 56).clipShape(.rect(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.name(ofSurvivor: build.survivor)).display(.title2)
                    Text(round < Self.rounds ? "Round \(round + 1) of \(Self.rounds)" : "All picked").foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(dps.damage) DPS").display(.title2).monospacedDigit().foregroundStyle(.tint).contentTransition(.numericText())
            }
            if !build.items.isEmpty { ItemPile(items: store.catalog.items.compactMap { item in build.items[item.id].map { (item, $0) } }) }
        }
        .tint(.survivor(build.survivor))
        .panel()
        .animation(.snappy, value: build)
        .animation(.snappy, value: dps)
        .sensoryFeedback(trigger: rival) { _, new in new.map { hasBeaten($0) ? .success : .error } }
    }

    /// Matching the computer counts as beating it.
    private func hasBeaten(_ rival: DraftRival) -> Bool { dps >= rival.dps * 0.9999 }

    private func offer(_ ids: [String], of draft: Draft) -> some View {
        VStack(spacing: 10) {
            ForEach(ids, id: \.self) { id in
                if let item = store.catalog.itemsByID[id] {
                    Button { Task { await choose(id, in: draft) } } label: {
                        HStack(spacing: 14) {
                            ItemArt(id: id, name: item.name, color: item.color, size: 62)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.headline).foregroundStyle(item.color)
                                Text(item.text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                        }
                        .panel(padding: 12)
                        .contentShape(.rect)
                    }
                    .buttonStyle(TileButtonStyle())
                }
            }
        }
        .id(round)
        .transition(.opacity)
        .disabled(isChoosing)
        .sensoryFeedback(.selection, trigger: round)
    }

    @ViewBuilder private func result(_ build: Build, _ rival: DraftRival) -> some View {
        let hasWon = hasBeaten(rival), isTie = abs(dps / rival.dps - 1) < 1e-4
        Text(isTie ? "Dead heat!" : hasWon ? "You win!" : "The computer wins.").display(.largeTitle).foregroundStyle(hasWon ? Color.up : .down)
        VStack(spacing: 2) {
            let top = max(dps, rival.dps)
            RankRow(icon: "survivors/\(build.survivor)", title: String(localized: "You"), detail: nil, value: dps.damage, fraction: dps / top, color: .survivor(build.survivor), isCurrent: hasWon)
            RankRow(icon: "items/empathy-cores", title: String(localized: "The computer"), detail: nil, value: rival.dps.damage, fraction: rival.dps / top, color: .gray, isCurrent: !hasWon)
        }
        .panel(padding: 6)
        Block("What the computer took") {
            ItemPile(items: store.catalog.items.compactMap { item in
                let count = rival.picks.count { $0 == item.id }
                return count > 0 ? (item, count) : nil
            })
            .panel()
        }
        WideButton(title: "Play again") { deal = Deal(seed: .random(in: .min ... .max), isDaily: false) }
        Button("Use your draft as a build") { store.load(build) }.buttonStyle(.bordered).buttonBorderShape(.capsule).disabled(store.build == build)
    }

    private func begin() async {
        guard let deal, let found = try? await store.lab.draft(seed: deal.seed, rounds: Self.rounds) else { return }
        let start = try? await store.lab.summary(found.build)
        guard !Task.isCancelled else { return }
        rival = nil
        round = 0
        build = found.build
        dps = start?.dps ?? 0
        draft = found
    }

    private func choose(_ id: String, in draft: Draft) async {
        guard !isChoosing, var next = build else { return }
        isChoosing = true
        defer { isChoosing = false }
        next.items[id, default: 0] += 1
        guard let summary = try? await store.lab.summary(next) else { return }
        withAnimation(.snappy) {
            build = summary.build
            dps = summary.dps
            round += 1
        }
        guard round == draft.offers.count, let answer = try? await store.lab.rival(draft) else { return }
        let counts = deal?.isDaily != true || !hasPlayedToday
        if counts { if hasBeaten(answer) { wins += 1 } else { losses += 1 } }
        if deal?.isDaily == true, !hasPlayedToday { daily = "\(Self.today):\(Int((dps / answer.dps * 100).rounded()))" }
        withAnimation(.snappy) { rival = answer }
    }
}

/// Work out an item from its outline.
struct NameItemTool: View {
    @Environment(Store.self) private var store
    @AppStorage("nameBest") private var best = 0
    @State private var streak = 0
    @State private var answer: Catalog.Item?
    @State private var options: [Catalog.Item] = []
    @State private var choice: String?

    var body: some View {
        HStack {
            Stat(name: "Streak", value: streak.formatted())
            Spacer()
            Stat(name: "Best", value: best.formatted())
        }
        .panel()
        .animation(.snappy, value: streak)
        .onChange(of: store.catalog.items.count, initial: true) { if answer == nil { deal() } }
        if let answer {
            Group {
                if let image = GameIcon.image("items/\(answer.id)") {
                    Image(uiImage: image).renderingMode(choice == nil ? .template : .original).resizable().interpolation(.high).scaledToFit()
                }
            }
            .foregroundStyle(.white.opacity(0.9))
            .frame(width: 180, height: 180)
            .accessibilityElement()
            .accessibilityLabel(choice == nil ? "The outline of an item" : answer.name)
            VStack(spacing: 10) {
                ForEach(options) { item in
                    Button { choose(item.id) } label: {
                        Text(item.name).font(.headline).frame(maxWidth: .infinity, minHeight: 30)
                            .padding(12)
                            .background(fill(item), in: .rect(cornerRadius: 16))
                            .contentShape(.rect)
                    }
                    .buttonStyle(TileButtonStyle())
                    .disabled(choice != nil)
                }
            }
            .sensoryFeedback(trigger: choice) { _, new in new == nil ? nil : new == answer.id ? .success : .error }
            if let choice {
                Text(choice == answer.id ? "Right!" : "It was \(answer.name).").display(.title3).foregroundStyle(choice == answer.id ? Color.up : .down)
                WideButton(title: "Next", action: deal)
            }
        }
    }

    private func fill(_ item: Catalog.Item) -> Color {
        guard let choice else { return .white.opacity(0.07) }
        if item.id == answer?.id { return .up.opacity(0.35) }
        return item.id == choice ? .down.opacity(0.35) : .white.opacity(0.04)
    }

    private func choose(_ id: String) {
        choice = id
        streak = id == answer?.id ? streak + 1 : 0
        best = max(best, streak)
    }

    private func deal() {
        guard let next = store.catalog.items.filter({ $0.id != answer?.id }).randomElement() else { return }
        // Wrong answers come from the same tier, so they're a fair match.
        let wrong = store.catalog.items.filter { $0.rarity == next.rarity && $0.id != next.id }.shuffled().prefix(3)
        choice = nil
        answer = next
        options = (wrong + [next]).shuffled()
    }
}

/// Picks who to play, how hard, and a rule to stick to.
struct RouletteTool: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var spin: UUID?
    @State private var survivor: Catalog.Named?
    @State private var difficulty = RunClock.Difficulty.monsoon
    @State private var rule = 0
    @State private var isSpinning = false

    private static let rules: [LocalizedStringKey] = [
        "No healing items.", "Leave every stage within five minutes.", "Take every lunar item you see.", "Activate every Shrine of the Mountain.",
        "Only your primary and secondary skills.", "Scrap every legendary you find.", "No equipment.", "Use every 3D printer once, whatever it makes.",
        "Skip every Large Chest.", "Clear the whole stage before starting the teleporter.", "No movement items.", "Swap to void items whenever you can.",
        "Never stand still while you're shooting.", "Only open chests after the teleporter is charged.", "Gamble at every Shrine of Chance until it runs out.", "No rules. Have fun.",
    ]

    var body: some View {
        VStack(spacing: 14) {
            GameArt(path: "portraits/\(survivor?.id ?? store.build.survivor)").frame(width: 220, height: 220)
            Text(survivor?.name ?? "Who's it going to be?").display(.largeTitle).multilineTextAlignment(.center)
            if survivor != nil {
                Text(difficulty.name).display(.title2).foregroundStyle(.tint)
                Text(Self.rules[rule]).font(.headline).multilineTextAlignment(.center).opacity(isSpinning ? 0 : 1)
            }
        }
        .frame(maxWidth: .infinity)
        .tint(.survivor(survivor?.id ?? store.build.survivor))
        .panel()
        .task(id: spin) { await roll() }
        .sensoryFeedback(.selection, trigger: survivor?.id)
        WideButton(title: survivor == nil ? "Spin" : "Spin again") { spin = UUID() }.disabled(isSpinning)
        if let survivor, !isSpinning {
            Button("Plan a build for \(survivor.name)") { store.setSurvivor(survivor.id) }
                .buttonStyle(.bordered).buttonBorderShape(.capsule).disabled(store.build.survivor == survivor.id)
        }
    }

    private func roll() async {
        guard spin != nil else { return }
        isSpinning = true
        defer { isSpinning = false }
        let everyone = store.catalog.survivors.filter { $0.id != "heretic" }
        // Slows down as it settles.
        for step in 0..<(reducesMotion ? 1 : 16) {
            survivor = everyone.filter { $0.id != survivor?.id }.randomElement()
            difficulty = RunClock.Difficulty.allCases.randomElement() ?? .monsoon
            try? await Task.sleep(for: .milliseconds(50 + step * step))
            guard !Task.isCancelled else { return }
        }
        rule = Self.rules.indices.filter { $0 != rule }.randomElement() ?? 0
    }
}
