import Foundation
import Testing
import UIKit
@testable import RoR2Calculator

private final class Marker {}
private struct Fixture: Decodable { let build: Build; let dps, groupDps: Double; let bestItem: String; let bestGain: Double }

private func isClose(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-9 * max(1, abs(b)) }

@Test func givesTheSameNumbersAsTheWebsite() async throws {
    let url = try #require(Bundle(for: Marker.self).url(forResource: "fixtures", withExtension: "json"))
    let engine = Engine()
    for fixture in try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: url)) {
        let report = try await engine.evaluate(fixture.build)
        #expect(isClose(report.dps, fixture.dps) && isClose(report.groupDps, fixture.groupDps))
        #expect(report.build == fixture.build)
        var ranked: [Suggestion] = []
        for tier in Tier.allCases { ranked += try await engine.rank(fixture.build, rarity: tier.rawValue) }
        let best = try #require(ranked.max { $0.gain < $1.gain })
        #expect(best.id == fixture.bestItem && isClose(best.gain, fixture.bestGain))
    }
}

@Test func everyDamageItemHasASymbolAndEveryTierIsKnown() async throws {
    for item in try await Engine().catalog().items {
        #expect(Tier(rawValue: item.rarity) != nil, "\(item.id)")
        if item.modelled { #expect(Glyphs.items[item.id].flatMap { UIImage(systemName: $0) } != nil, "\(item.id)") }
    }
}

@Test func everythingHasAnIcon() async throws {
    let engine = Engine(), catalog = try await engine.catalog()
    var paths = catalog.items.map { "items/" + $0.id } + catalog.survivors.map { "survivors/" + $0.id } + catalog.survivors.map { "portraits/" + $0.id } + catalog.enemies.map { "enemies/" + $0.id } + catalog.equipment.map { "equipment/" + $0.id }
    for survivor in catalog.survivors {
        for items in [[:], ["visions-of-heresy": 1, "hooks-of-heresy": 1, "essence-of-heresy": 1]] {
            paths += try await engine.evaluate(Build(survivor: survivor.id, items: items, skill: nil)).skills.map(\.icon)
        }
    }
    for path in Set(paths) { #expect(GameIcon.image(path) != nil, "\(path)") }
}

@Test func everyAppIconIsInTheApp() throws {
    let icons = try #require(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
    let alternates = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
    #expect(Set(alternates.keys) == Set(AppIcon.allCases.compactMap(\.alternateName)))
    for icon in AppIcon.allCases { #expect(UIImage(named: icon.preview) != nil, "\(icon.rawValue)") }
}

@Test func linksRoundTripAndJunkIsRejected() async throws {
    let engine = Engine()
    var build = Build(survivor: "loader", level: 14, items: ["crowbar": 3], equipment: "royal-capacitor", skill: "charged-gauntlet")
    build.options["velocity"] = .number(120)
    build.conditions["watch"] = .on(false)
    let report = try await engine.evaluate(build)
    #expect(try await engine.decodeLink("#" + report.link) == report.build)
    #expect(try await engine.decodeLink("#hello") == nil)
}

@MainActor @Test func editingUndoingAndSaving() async throws {
    let name = "tests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = Store(defaults: defaults)
    await store.start()
    store.add("ukulele", 2)
    store.add("polylute")
    try await wait { store.report?.build == store.build && store.build.items == ["polylute": 3] }
    store.undo()
    #expect(store.build.items == ["ukulele": 2])
    store.edit(slider: "level") { $0.level = 20 }
    store.edit(slider: "level") { $0.level = 30 }
    store.undo()
    #expect(store.build.level == 10, "a slider drag is one undo step")
    store.edit { $0.survivor = "loader"; $0.skill = "charged-gauntlet"; $0.equipment = "royal-capacitor"; $0.target.count = 5; $0.conditions["watch"] = .on(false) }
    let before = store.build
    store.clear()
    #expect(store.build == Build(survivor: "loader", skill: "charged-gauntlet") && !store.canClear)
    store.undo()
    #expect(store.build == before && store.canClear, "clearing can be undone")
    store.save(as: "Test")
    #expect(Store(defaults: defaults).saved.map(\.name) == ["Test"])
    try await wait { !store.isRanking && !store.suggestions.isEmpty && !store.skillDPS.isEmpty }
}

@MainActor private func wait(until isDone: () -> Bool) async throws {
    for _ in 0..<500 where !isDone() { try await Task.sleep(for: .milliseconds(20)) }
    #expect(isDone())
}
