import Foundation
import Observation

@MainActor @Observable
final class Store {
    private(set) var catalog = Catalog()
    private(set) var build: Build
    private(set) var report: Report?
    private(set) var suggestions: [Suggestion] = []
    private(set) var skillDPS: [String: Double] = [:]
    /// True while suggestions describe an earlier version of the build.
    private(set) var isRanking = false
    private(set) var failure: String?
    private(set) var saved: [SavedBuild] = []
    private(set) var favourites: Set<String> = []
    var timer = RunTimer() { didSet { write(timer, "timer") } }
    private(set) var baseline: (name: String, dps: Double)?
    /// How much the last edit changed the headline number, shown for a moment afterwards.
    private(set) var change: Double?
    private var undoStack: [Build] = []
    private var redoStack: [Build] = []

    // Two engines, so a slow ranking never holds up the main numbers.
    @ObservationIgnored private let live = Engine()
    @ObservationIgnored private let background = Engine()
    /// For the Tools tab, which can ask long questions.
    @ObservationIgnored let lab = Engine()
    @ObservationIgnored private var changeTask: Task<Void, Never>?
    @ObservationIgnored private var isEvaluating = false
    @ObservationIgnored private var adviceTask: Task<Void, Never>?
    @ObservationIgnored private var lastSliderID: String?
    @ObservationIgnored private let defaults: UserDefaults

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        build = Self.read(Build.self, "build", from: defaults) ?? Build()
        saved = Self.read([SavedBuild].self, "saved", from: defaults) ?? []
        favourites = Self.read(Set<String>.self, "favourites", from: defaults) ?? []
        timer = Self.read(RunTimer.self, "timer", from: defaults) ?? RunTimer()
    }

    func start() async {
        guard catalog.items.isEmpty else { return }
        do {
            catalog = try await live.catalog()
            recalculate()
        } catch { failure = "The calculator couldn't start. Try reinstalling the app." }
    }

    // MARK: Changing the build

    /// Every edit goes through here. Edits that share a `slider` id count as one undo step.
    func edit(slider: String? = nil, _ change: (inout Build) -> Void) {
        var next = build
        change(&next)
        guard next != build else { return }
        if slider == nil || slider != lastSliderID { undoStack = undoStack.suffix(99) + [build] }
        redoStack = []
        lastSliderID = slider
        build = next
        recalculate()
    }

    func undo() {
        guard let last = undoStack.popLast() else { return }
        redoStack.append(build)
        lastSliderID = nil
        build = last
        recalculate()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(build)
        lastSliderID = nil
        build = next
        recalculate()
    }

    func add(_ id: String, _ delta: Int = 1) {
        edit { $0.items[id] = Self.stack(($0.items[id] ?? 0) + delta) }
    }

    func setSkill(_ id: String) { edit { $0.skill = id } }
    func setSurvivor(_ id: String) { edit { $0.survivor = id; $0.skill = nil } }
    /// Back to a fresh build, keeping the survivor and skill you picked.
    func clear() { edit { $0 = Self.cleared($0) } }
    var canClear: Bool { build != Self.cleared(build) }
    private static func cleared(_ build: Build) -> Build { Build(survivor: build.survivor, skill: build.skill) }
    func setCount(_ id: String, to count: Int) { edit { $0.items[id] = Self.stack(count) } }
    func toggleFavourite(_ id: String) {
        favourites.formSymmetricDifference([id])
        write(favourites, "favourites")
    }
    func clearItems() { edit { $0.items = [:]; $0.equipment = nil } }

    private static func stack(_ n: Int) -> Int? { n > 0 ? min(n, 999) : nil }

    // MARK: Calculating

    /// Runs once at a time. If the build changes meanwhile, it runs again with the newest one.
    private func recalculate() {
        write(build, "build")
        adviceTask?.cancel()
        isRanking = true
        guard !isEvaluating else { return }
        isEvaluating = true
        Task {
            defer { isEvaluating = false }
            while true {
                let input = build
                do {
                    let result = try await live.evaluate(input)
                    guard input == build else { continue }
                    build = result.build   // the engine repairs builds, e.g. void items corrupting others
                    showChange(from: report, to: result)
                    report = result
                    failure = nil
                } catch {
                    guard input == build else { continue }
                    failure = "This build couldn't be calculated. Undo the last change and try again."
                    isRanking = false
                    return
                }
                break
            }
            write(build, "build")
            advise()
        }
    }

    /// Only for edits that keep the same survivor, skill and target, so the two numbers are comparable.
    private func showChange(from old: Report?, to new: Report) {
        changeTask?.cancel()
        change = nil
        guard let old, lastSliderID == nil, old.headline > 0, old.build != new.build,
              old.build.survivor == new.build.survivor, old.build.skill == new.build.skill, old.build.target == new.build.target else { return }
        let difference = new.headline / old.headline - 1
        guard abs(difference) >= 0.0005 else { return }
        change = difference
        changeTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { change = nil }
        }
    }

    private func advise() {
        let build = build, skills = report?.skills ?? []
        let tiers = Tier.allCases.map(\.rawValue)
        adviceTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(120))
                var dps: [String: Double] = [:]
                for skill in skills {
                    dps[skill.id] = try await background.dps(build, skill: skill.id)
                    try Task.checkCancellation()
                }
                skillDPS = dps
                var ranked: [Suggestion] = []
                for tier in tiers {
                    ranked += try await background.rank(build, rarity: tier)
                    try Task.checkCancellation()
                }
                suggestions = ranked.sorted { $0.gain > $1.gain }
                isRanking = false
            } catch is CancellationError {
            } catch { isRanking = false }
        }
    }

    func curve(for item: String) async -> [Double] { (try? await background.curve(build, item: item)) ?? [] }

    // MARK: Comparing and saving

    func pinBaseline() {
        guard let report else { return }
        baseline = (name(ofSurvivor: build.survivor) + ", " + report.skillName, report.headline)
    }
    func clearBaseline() { baseline = nil }

    func name(ofSurvivor id: String) -> String { catalog.survivors.first { $0.id == id }?.name ?? "" }

    func save(as name: String) {
        let old = saved.first { $0.name == name }
        saved.removeAll { $0.name == name }
        saved.insert(SavedBuild(name: name, build: build, note: old?.note, isPinned: old?.isPinned), at: 0)
        write(saved, "saved")
    }
    func rename(_ id: SavedBuild.ID, to name: String) { change(id) { $0.name = name } }
    func setNote(_ id: SavedBuild.ID, to note: String) { change(id) { $0.note = note.isEmpty ? nil : note } }
    func togglePin(_ id: SavedBuild.ID) { change(id) { $0.isPinned = $0.isPinned == true ? nil : true } }
    /// Puts the current build in place of a saved one, keeping its name.
    func overwrite(_ id: SavedBuild.ID) { change(id) { $0.build = build } }
    private func change(_ id: SavedBuild.ID, _ edit: (inout SavedBuild) -> Void) {
        guard let index = saved.firstIndex(where: { $0.id == id }) else { return }
        edit(&saved[index])
        write(saved, "saved")
    }

    /// Adds the builds from a backup that aren't here already. Returns how many, or nil when the file isn't a backup.
    func restore(_ data: Data) async -> Int? {
        guard let backup = try? JSONDecoder().decode(Backup.self, from: data) else { return nil }
        var added = 0
        for var entry in backup.builds where !saved.contains(where: { $0.id == entry.id }) {
            // The engine repairs anything odd in the file.
            guard let checked = try? await lab.summary(entry.build) else { continue }
            entry.build = checked.build
            saved.append(entry)
            added += 1
        }
        write(saved, "saved")
        return added
    }
    func delete(_ ids: Set<SavedBuild.ID>) { saved.removeAll { ids.contains($0.id) }; write(saved, "saved") }
    func load(_ other: Build) { edit { $0 = other } }

    static let site = "https://riskofrain2calculator.netlify.app/"
    var shareURL: URL? { report.flatMap { URL(string: Self.site + "#" + $0.link) } }

    /// Opens a link copied from the website or another player. Returns false when it isn't one.
    func open(link: String) async -> Bool {
        guard let hash = link.firstIndex(of: "#"), let found = try? await live.decodeLink(String(link[hash...])) else { return false }
        load(found)
        return true
    }

    private static func read<T: Decodable>(_ type: T.Type, _ key: String, from defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
    private func write(_ value: some Encodable, _ key: String) { defaults.set(try? JSONEncoder().encode(value), forKey: key) }
}
