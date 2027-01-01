import Foundation
import JavaScriptCore

/// Runs the website's damage engine (Resources/engine.js) away from the main thread.
actor Engine {
    enum Failure: Error { case missingScript, script(String) }

    private var bridge: JSValue?

    func catalog() throws -> Catalog { try decode(call("catalog")) }
    func evaluate(_ build: Build) throws -> Report { try decode(call("evaluate", json(build))) }
    func rank(_ build: Build, rarity: String) throws -> [Suggestion] { try decode(call("rank", json(build), rarity)) }
    func curve(_ build: Build, item: String) throws -> [Double] { try decode(call("curve", json(build), item)) }
    func dps(_ build: Build, skill: String) throws -> Double { try call("skillDps", json(build), skill).toDouble() }

    // MARK: Tools

    /// Nil when no item from these tiers would help.
    func pick(_ build: Build, tiers: [String]) throws -> Pick? { try decode(call("pick", json(build), tiers.joined(separator: ","))) }
    func summary(_ build: Build) throws -> Summary { try decode(call("summary", json(build))) }
    func best(_ build: Build, survivor: String) throws -> SurvivorBest { try decode(call("survivorBest", json(build), survivor)) }
    func bossTimes(_ build: Build) throws -> [BossTime] { try decode(call("bossTimes", json(build))) }
    func worth(_ build: Build) throws -> [Worth] { try decode(call("worth", json(build))) }
    func killTimes(_ build: Build, levels: [Int]) throws -> [Double?] { try decode(call("killTimes", json(build), String(decoding: JSONEncoder().encode(levels), as: UTF8.self))) }
    func eliteTimes(_ build: Build) throws -> [EliteTime] { try decode(call("eliteTimes", json(build))) }
    /// `axis` is "level" or "count".
    func whatIf(_ build: Build, axis: String) throws -> [WhatIf] { try decode(call("whatIf", json(build), axis)) }
    func printer(_ build: Build, tier: String) throws -> Printer { try decode(call("printer", json(build), tier)) }
    func tips(_ build: Build) throws -> [Tip] { try decode(call("tips", json(build))) }
    func draft(seed: Int32, rounds: Int) throws -> Draft { try decode(call("draft", seed, rounds)) }
    func rival(_ draft: Draft) throws -> DraftRival { try decode(call("draftRival", json(draft.build), String(decoding: JSONEncoder().encode(draft.offers), as: UTF8.self))) }
    func starters() throws -> [Starter] { try decode(call("starters")) }
    func loot(seed: Int32, stages: Int, chests: Int) throws -> Loot { try decode(call("loot", seed, stages, chests)) }

    func toughness(_ build: Build, _ options: Toughness.Options) throws -> Toughness { try decode(call("toughness", json(build), text(options))) }
    func enemyBook(level: Int, elite: String) throws -> [EnemyFacts] { try decode(call("enemyBook", level, elite)) }
    func survivorBook(level: Int) throws -> [SurvivorFacts] { try decode(call("survivorBook", level)) }
    /// `kind` is "small", "large" or "legendary".
    func openChest(seed: Int32, kind: String) throws -> String { try call("openChest", seed, kind).toString() }
    func chestOdds(_ counts: [String: Int], item: String) throws -> ChestOdds { try decode(call("chestOdds", text(counts), item)) }
    /// Reads a list like "3x Crowbar, Ukulele". Nil when nothing in it is an item.
    func readList(_ list: String, onto build: Build) throws -> ItemList? { try decode(call("readList", list, json(build))) }

    /// Reads the part after `#` in a website link. Nil when it isn't a build.
    func decodeLink(_ fragment: String) throws -> Build? {
        let value = try call("decode", fragment)
        return value.isString ? try decode(value) : nil
    }

    private func call(_ name: String, _ arguments: Any...) throws -> JSValue {
        let bridge = try loadedBridge()
        guard let result = bridge.invokeMethod(name, withArguments: arguments) else { throw Failure.script(name) }
        if let error = bridge.context.exception {
            bridge.context.exception = nil
            throw Failure.script("\(name): \(error)")
        }
        return result
    }

    private func loadedBridge() throws -> JSValue {
        if let bridge { return bridge }
        guard let url = Bundle.main.url(forResource: "engine", withExtension: "js"), let context = JSContext() else { throw Failure.missingScript }
        // The default handler swallows errors; keep them so `call` can throw.
        context.exceptionHandler = { context, error in context?.exception = error }
        context.evaluateScript(try String(contentsOf: url, encoding: .utf8))
        guard let value = context.evaluateScript("engine"), value.isObject else { throw Failure.missingScript }
        bridge = value
        return value
    }

    private func json(_ build: Build) throws -> String { try text(build) }
    private func text(_ value: some Encodable) throws -> String { String(decoding: try JSONEncoder().encode(value), as: UTF8.self) }
    private func decode<T: Decodable>(_ value: JSValue) throws -> T { try JSONDecoder().decode(T.self, from: Data(value.toString().utf8)) }
}
