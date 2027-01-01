import SwiftUI

struct BuildView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                VStack(spacing: 14) {
                    Hero()
                    SurvivorStrip()
                    VStack(spacing: 14) { LevelRow(title: "Level", id: "level", path: \.level) }.panel()
                    if let options = store.report?.survivorOptions, !options.isEmpty { ControlsPanel(controls: options, path: \.options) }
                }
                SkillsBlock()
                if let effects = store.report?.conditions, !effects.isEmpty {
                    Block("Active effects") { ControlsPanel(controls: effects, path: \.conditions) }
                }
                TargetBlock()
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .screenBackground(store.build.survivor)
        .navigationTitle("Build")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            ToolbarItem { Button("Clear build") { store.clear() }.disabled(!store.canClear).accessibilityHint("Removes every item and resets the levels, effects and target") }
            ToolbarSpacer(.fixed)
            ToolbarItemGroup {
                UndoButton()
                SettingsButton()
            }
        }
    }
}

/// The survivor, standing on the edge of the panel, with what the build does.
private struct Hero: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 60.0

    var body: some View {
        let survivor = store.build.survivor
        VStack(alignment: .leading, spacing: 0) {
            Text(store.name(ofSurvivor: survivor)).display(.largeTitle).accessibilityAddTraits(.isHeader)
            Text(store.report?.skillName ?? " ").foregroundStyle(.white.opacity(0.75))
            Spacer(minLength: 22)
            Text(store.report?.headline.damage ?? " ")
                .font(.system(size: numberSize, weight: .black)).fontWidth(.condensed).monospacedDigit()
                .foregroundStyle(.tint).lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                // An overlay, so it never pushes the page around.
                .overlay(alignment: .topLeading) { ChangeBadge().fixedSize().offset(y: -12) }
            Text(caption).font(.subheadline).foregroundStyle(.white.opacity(0.75))
        }
        .padding(.trailing, textSize.isAccessibilitySize ? 0 : 150)   // room for the portrait
        .shadow(color: .ground.opacity(0.7), radius: 6)
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, minHeight: 176, alignment: .leading)
        .padding(18)
        .background(alignment: .bottomTrailing) {
            Portrait(survivor: survivor, size: 204)
                .offset(x: 12)
                .opacity(textSize.isAccessibilitySize ? 0.35 : 1)
                .id(survivor)
                .transition(.asymmetric(insertion: .offset(x: 40).combined(with: .opacity), removal: .opacity))
        }
        .background {
            LinearGradient(colors: [.survivor(survivor).opacity(0.10), .survivor(survivor).opacity(0.42)], startPoint: .leading, endPoint: .trailing)
        }
        .clipShape(.rect(cornerRadius: 26))
        .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.1)) }
        .animation(.snappy(duration: 0.35), value: survivor)
        .animation(.snappy, value: store.report?.headline)
    }

    private var caption: String {
        guard let report = store.report else { return " " }
        let dps = report.enemies > 1 ? "DPS across \(report.enemies) enemies" : "DPS"
        guard let ttk = report.ttk else { return dps }
        return dps + (ttk < 0.05 ? "\nKills instantly" : "\nKills in \(ttk.seconds)")
    }
}

private struct SurvivorStrip: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Button { store.setSurvivor(store.catalog.survivors.filter { $0.id != store.build.survivor }.randomElement()?.id ?? store.build.survivor) } label: {
                        Image(systemName: "dice.fill").font(.title2).foregroundStyle(.secondary).frame(width: 58, height: 58)
                            .background(.white.opacity(0.055), in: .rect(cornerRadius: 14))
                            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.07)) }
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityLabel("Random survivor")
                    ForEach(store.catalog.survivors) { survivor in
                        SurvivorTile(survivor: survivor, isSelected: survivor.id == store.build.survivor) { store.setSurvivor(survivor.id) }
                    }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -16)
            .sensoryFeedback(.selection, trigger: store.build.survivor)
            .onChange(of: store.build.survivor) { withAnimation { scroll.scrollTo(store.build.survivor, anchor: .center) } }
            .onChange(of: store.catalog.survivors.count, initial: true) { scroll.scrollTo(store.build.survivor, anchor: .center) }
        }
    }
}

private struct SurvivorTile: View {
    let survivor: Catalog.Named
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        let color = Color.survivor(survivor.id)
        Button(action: select) {
            ZStack {
                if GameIcon.image("survivors/\(survivor.id)") != nil { GameArt(path: "survivors/\(survivor.id)") } else { Text(survivor.name.prefix(2)).bold() }
            }
            .frame(width: 58, height: 58)
            .background(color.opacity(isSelected ? 0.4 : 0.12))
            .clipShape(.rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(isSelected ? color : .white.opacity(0.07), lineWidth: isSelected ? 2.5 : 1) }
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityLabel(survivor.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SkillsBlock: View {
    @Environment(Store.self) private var store
    @ScaledMetric private var cardWidth = 150.0

    var body: some View {
        let skills = store.report?.skills ?? []
        let best = skills.compactMap { store.skillDPS[$0.id] }.max() ?? 0
        Block("Skills") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: cardWidth), spacing: 10)], spacing: 10) {
                ForEach(skills) { skill in
                    SkillCard(skill: skill, dps: store.skillDPS[skill.id], best: best, isSelected: skill.id == store.build.skill) { store.setSkill(skill.id) }
                }
            }
            .sensoryFeedback(.selection, trigger: store.build.skill)
            if let options = store.report?.skillOptions, !options.isEmpty { ControlsPanel(controls: options, path: \.options) }
            if let notes = store.report?.notes, !notes.isEmpty { Footnote(notes.joined(separator: "\n")) }
        }
    }
}

private struct SkillCard: View {
    let skill: Report.Skill
    let dps: Double?
    let best: Double
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    GameArt(path: skill.icon).frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 11))
                    Spacer()
                    Text(dps?.damage ?? " ").display(.title2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(skill.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(skill.slot.capitalized).font(.caption).foregroundStyle(.secondary)
                }
                Bar(fraction: best > 0 ? (dps ?? 0) / best : 0)
            }
            .padding(12)
            .background(isSelected ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.white.opacity(0.055)), in: .rect(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.white.opacity(0.07)), lineWidth: isSelected ? 2 : 1) }
            .contentShape(.rect)
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(skill.name), \(skill.slot)")
        .accessibilityValue("\((dps ?? 0).damage) DPS")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: Target

private struct TargetBlock: View {
    @Environment(Store.self) private var store
    @State private var isChoosing = false

    var body: some View {
        let target = store.build.target
        Block("Target") {
            TargetPresets()
            VStack(spacing: 16) {
                Button { isChoosing = true } label: {
                    HStack(spacing: 14) {
                        GameArt(path: "enemies/\(target.enemy)").frame(width: 72, height: 72).clipShape(.rect(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.catalog.enemies.first { $0.id == target.enemy }?.name ?? "").display(.title2)
                            if let health = store.report?.targetHealth { Text("\(health.damage) health").font(.subheadline).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").foregroundStyle(.secondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Chooses another enemy")
                Divider()
                LevelRow(title: "Enemy level", id: "enemy-level", path: \.target.level)
                Divider()
                HStack {
                    Text("Enemies nearby").accessibilityHidden(true)
                    Spacer()
                    CountControl(name: "enemy", count: target.count, range: 1...30) { delta in store.edit { $0.target.count += delta } }
                }
                Divider()
                HStack {
                    Text("Elite").accessibilityHidden(true)
                    Spacer()
                    Picker("Elite", selection: binding(\.elite)) { ForEach(store.catalog.elites) { Text($0.name).tag($0.id) } }
                }
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    Text("Measure damage against").accessibilityHidden(true)
                    Picker("Measure damage against", selection: binding(\.health)) {
                        Text("Whole fight").tag("fight")
                        Text("Full health").tag("full")
                        Text("25% health").tag("low")
                    }
                    .pickerStyle(.segmented)
                }
            }
            .panel()
        }
        .sheet(isPresented: $isChoosing) { EnemyPicker().presentationBackground(Color.sheet) }
    }

    private func binding<T>(_ path: WritableKeyPath<Build.Target, T>) -> Binding<T> {
        Binding(get: { store.build.target[keyPath: path] }, set: { value in store.edit { $0.target[keyPath: path] = value } })
    }
}

/// Common fights, one tap away.
private struct TargetPresets: View {
    @Environment(Store.self) private var store

    private struct Preset: Identifiable { let id: String; let name: LocalizedStringKey; let target: Build.Target }
    private static let presets = [
        Preset(id: "first", name: "First boss", target: .init(enemy: "beetle-queen", level: 3)),
        Preset(id: "pack", name: "Elite pack", target: .init(enemy: "lemurian", level: 10, elite: "tier1", count: 6)),
        Preset(id: "mid", name: "Mid run", target: .init(enemy: "stone-titan", level: 15)),
        Preset(id: "mithrix", name: "Mithrix", target: .init(enemy: "mithrix", level: 25)),
        Preset(id: "voidling", name: "Voidling", target: .init(enemy: "voidling", level: 35)),
        Preset(id: "loop", name: "Deep loop", target: .init(enemy: "elder-lemurian", level: 70, elite: "tier2", count: 4)),
    ]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Self.presets) { preset in
                    let isOn = store.build.target == preset.target
                    Button { store.edit { $0.target = preset.target } } label: {
                        HStack(spacing: 8) {
                            GameArt(path: "enemies/\(preset.target.enemy)").frame(width: 28, height: 28).clipShape(.rect(cornerRadius: 7))
                            Text(preset.name).font(.subheadline.weight(.semibold))
                        }
                        .padding(.leading, 8).padding(.trailing, 14)
                        .frame(minHeight: 44)
                        .background(isOn ? AnyShapeStyle(.tint.opacity(0.25)) : AnyShapeStyle(.white.opacity(0.055)), in: .capsule)
                        .overlay { Capsule().strokeBorder(.tint, lineWidth: isOn ? 2 : 0) }
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
    }
}

private struct EnemyPicker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @ScaledMetric private var tileWidth = 92.0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    group("Bosses", isBoss: true)
                    group("Everything else", isBoss: false)
                }
                .padding()
            }
            .searchable(text: $search, prompt: "Enemy name")
            .navigationTitle("Choose a target")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", role: .close) { dismiss() } } }
        }
        .tint(.survivor(store.build.survivor))
    }

    @ViewBuilder private func group(_ title: LocalizedStringKey, isBoss: Bool) -> some View {
        let enemies = store.catalog.enemies.filter { $0.boss == isBoss && (search.isEmpty || $0.name.localizedStandardContains(search)) }
        if !enemies.isEmpty {
            Block(title) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 10, alignment: .top)], spacing: 10) {
                    ForEach(enemies) { enemy in
                        let isSelected = enemy.id == store.build.target.enemy
                        Button {
                            store.edit { $0.target.enemy = enemy.id }
                            dismiss()
                        } label: {
                            VStack(spacing: 6) {
                                GameArt(path: "enemies/\(enemy.id)").frame(width: 66, height: 66).clipShape(.rect(cornerRadius: 12))
                                Text(enemy.name).font(.caption).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity)
                            .background(isSelected ? AnyShapeStyle(.tint.opacity(0.22)) : AnyShapeStyle(.white.opacity(0.055)), in: .rect(cornerRadius: 16))
                            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.tint, lineWidth: isSelected ? 2 : 0) }
                        }
                        .buttonStyle(TileButtonStyle())
                        .accessibilityLabel(enemy.name)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }
    }
}
