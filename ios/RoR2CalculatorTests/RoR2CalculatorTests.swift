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
    paths += Tool.allCases.map(\.art)
    for path in Set(paths) { #expect(GameIcon.image(path) != nil, "\(path)") }
}

@Test func everyAppIconIsInTheApp() throws {
    let icons = try #require(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
    let alternates = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
    #expect(Set(alternates.keys) == Set(AppIcon.allCases.compactMap(\.alternateName)))
    for icon in AppIcon.allCases { #expect(UIImage(named: icon.preview) != nil, "\(icon.rawValue)") }
}

@Test func panesFitTheScreenAndMeetAtTheFold() {
    for width in stride(from: 616.0, through: 1400, by: 1) {
        let panes = Panes(width: width)
        #expect(abs(panes.page + panes.gap + panes.results - width) < 0.001 && panes.results >= 320 && panes.results <= 420)
    }
    // An open iPhone Duo on its side: 951 points, less the 84 the bars take from one edge.
    let flat = Panes(width: 867, fold: CGRect(x: 455.5, y: 0, width: 40, height: 600))
    #expect(flat.page == 475 && flat.gap == 1 && flat.results == 391)
    let folded = Panes(width: 867, fold: CGRect(x: 455.5, y: 0, width: 40, height: 600), isFolded: true)
    #expect(folded.page == 455.5 && folded.gap == 40 && folded.results == 371.5)
    #expect(Panes(width: 867, fold: CGRect(x: 0, y: 300, width: 867, height: 40), isFolded: true) == Panes(width: 867), "a fold across the screen doesn't move the columns")
}

@Test func runClockFollowsTheWiki() {
    #expect(RunClock().enemyLevel == 13)   // Rainstorm, alone, 20 minutes and 4 stages in
    #expect(RunClock(players: 4, minutes: 0).enemyLevel == 1)
    #expect(RunClock(difficulty: .monsoon, minutes: 90).enemyLevel == 99)
}

@Test func toolsAnswerAndTheRangeAveragesOut() async throws {
    let engine = Engine()
    let build = Build(level: 14, items: ["atg-missile-mk-1": 3, "sticky-bomb": 4, "lens-makers-glasses": 6, "medkit": 1], skill: "double-tap")
    let report = try await engine.evaluate(build)
    #expect(try await isClose(engine.summary(build).dps, report.headline))
    let pick = try #require(try await engine.pick(build, tiers: ["common"]))
    #expect(pick.dps > report.headline && pick.build.itemCount == build.itemCount + 1)
    #expect(try await engine.pick(build, tiers: []) == nil)
    #expect(try await engine.best(build, survivor: "loader").dps > 0)
    #expect(try await engine.bossTimes(build).count > 20)
    #expect(try await engine.worth(build).first { $0.id == "medkit" }?.one == 0)
    #expect(try await engine.killTimes(build, levels: [1, 50]).count == 2)
    #expect(try await engine.loot(seed: -5, stages: 2, chests: 3).found.count == 8)
    let volley = Volley(report)
    var generator = SystemRandomNumberGenerator(), total = 0.0
    for _ in 0..<100_000 { total += volley.roll(using: &generator).reduce(0) { $0 + $1.amount } }
    #expect(abs(total / 100_000 / (report.headline * report.cycle) - 1) < 0.05)
}

@Test func timerCountsPausesAndKeepsGoing() throws {
    let start = Date(timeIntervalSince1970: 1_000_000)
    var timer = RunTimer()
    timer.start(at: start)
    timer.stages = 4
    #expect(timer.enemyLevel(at: start.addingTimeInterval(1200)) == 13)
    timer.pause(at: start.addingTimeInterval(1200))
    #expect(timer.elapsed(at: start.addingTimeInterval(9999)) == 1200)
    timer.start(at: start.addingTimeInterval(9999))
    let reopened = try JSONDecoder().decode(RunTimer.self, from: JSONEncoder().encode(timer))
    #expect(reopened.elapsed(at: start.addingTimeInterval(10_059)) == 1260)
    #expect(RunTimer().name(at: start) == "Easy")
}

@Test func moreToolsAnswer() async throws {
    let engine = Engine()
    let build = Build(items: ["crowbar": 2, "medkit": 3, "kjaros-band": 1])
    #expect(try await engine.eliteTimes(build).count == 7)
    #expect(try await engine.whatIf(build, axis: "level").count == 99)
    #expect(try await engine.whatIf(build, axis: "count").count == 30)
    #expect(try await engine.printer(build, tier: "common").count == 5)
    #expect(try await !engine.tips(build).isEmpty)
    #expect(try await engine.starters().count == 8)
    let draft = try await engine.draft(seed: 20_270_101, rounds: 10)
    #expect(try await draft == engine.draft(seed: 20_270_101, rounds: 10))
    #expect(try await engine.rival(draft).picks.count == 10)
}

@Test func buildsSavedByOlderVersionsStillOpen() throws {
    let old = #"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Old","build":{"survivor":"loader","level":9,"items":{},"options":{},"conditions":{},"target":{"enemy":"beetle","level":1,"elite":"none","count":1,"health":"full"}}}]"#
    let saved = try JSONDecoder().decode([SavedBuild].self, from: Data(old.utf8))
    #expect(saved.first?.name == "Old" && saved.first?.note == nil && saved.first?.isPinned == nil)
}

@Test func referenceToolsAnswer() async throws {
    let engine = Engine(), catalog = try await engine.catalog()
    let bare = try await engine.toughness(Build(level: 1), .init())
    #expect(bare.health == 110 && bare.shield == 0 && !bare.better.isEmpty)
    #expect(try await engine.enemyBook(level: 20, elite: "none").count == catalog.enemies.count)
    #expect(try await engine.survivorBook(level: 20).count == catalog.survivors.count)
    #expect(try await engine.chestOdds(["legendary": 1], item: "").anyLegendary == 1)
    let id = try await engine.openChest(seed: 3, kind: "legendary")
    #expect(catalog.itemsByID[id]?.rarity == "legendary")
    #expect(try await engine.readList("3x Crowbar, Ukulele", onto: Build())?.build.items == ["crowbar": 3, "ukulele": 1])
    #expect(try await engine.readList("nothing here", onto: Build()) == nil)
}

@Test func shoppingListStopsAtTheGoal() {
    var list = ShoppingList(name: "Test", goal: Build(items: ["crowbar": 2]))
    for _ in 0..<5 { list.add("crowbar", 1) }
    list.add("ukulele", 1)
    #expect(list.found == ["crowbar": 2] && list.isDone)
}

@Test func recordsAddUp() {
    let start = Date(timeIntervalSince1970: 0)
    let runs = [(true, 40), (false, 10), (true, 30), (true, 35)].enumerated().map { RunEntry(date: start.addingTimeInterval(Double($0.offset)), hasWon: $0.element.0, minutes: $0.element.1) }
    let record = RunRecord(runs)
    #expect(record.wins == 3 && record.streak == 2 && record.fastestWin == 30 && record.minutes == 115)
}

@Test func luckRerolls() {
    #expect(abs(HitOdds(chance: 0.1, luck: 1).perHit - 0.19) < 1e-9)
    #expect(abs(HitOdds(chance: 0.1, luck: -1).perHit - 0.01) < 1e-9)
    #expect(HitOdds(chance: 0.1).hits(toBe: 0.5) == 7)
}

@Test func countdownLandsOnTheNextLevel() throws {
    let start = Date(timeIntervalSince1970: 0)
    var timer = RunTimer()
    timer.stages = 3
    timer.start(at: start)
    let now = start.addingTimeInterval(900), wait = try #require(timer.untilNextLevel(at: now))
    #expect(timer.enemyLevel(at: now.addingTimeInterval(wait + 0.1)) == timer.enemyLevel(at: now) + 1)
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
    store.redo()
    #expect(!store.canClear && !store.canRedo, "redo clears it again")
    store.undo()
    store.save(as: "Test")
    #expect(Store(defaults: defaults).saved.map(\.name) == ["Test"])
    try await wait { !store.isRanking && !store.suggestions.isEmpty && !store.skillDPS.isEmpty }
}

@MainActor private func wait(until isDone: () -> Bool) async throws {
    for _ in 0..<500 where !isDone() { try await Task.sleep(for: .milliseconds(20)) }
    #expect(isDone())
}
