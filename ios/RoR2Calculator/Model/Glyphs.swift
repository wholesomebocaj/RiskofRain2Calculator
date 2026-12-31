/// The symbol drawn for each item. Original artwork: nothing here comes from the game.
/// To use other art, change `ItemArt`, which is the only view that reads this.
nonisolated enum Glyphs {
    static let items: [String: String] = [
        "crowbar": "wrench.adjustable.fill", "focus-crystal": "diamond.fill", "delicate-watch": "applewatch", "armor-piercing-rounds": "shield.slash.fill",
        "shaped-glass": "triangle.fill", "irradiant-pearl": "circle.hexagongrid.fill", "chronic-expansion": "arrow.up.left.and.arrow.down.right",
        "growth-nectar": "leaf.fill", "collectors-compulsion": "bag.fill", "mercurial-rachis": "circle.dashed", "hearty-stew": "fork.knife",
        "death-mark": "xmark.seal.fill", "breaching-fin": "arrow.up.forward", "networked-suffering": "point.3.connected.trianglepath.dotted",
        "shattering-justice": "hammer.fill", "symbiotic-scorpion": "ant.fill", "lens-makers-glasses": "eyeglasses", "harvesters-scythe": "moon.fill",
        "predatory-instincts": "pawprint.fill", "hikers-boots": "shoe.fill", "laser-scope": "scope", "soldiers-syringe": "syringe.fill",
        "mocha": "cup.and.saucer.fill", "warbanner": "flag.fill", "war-horn": "megaphone.fill", "berzerkers-pauldron": "figure.strengthtraining.traditional",
        "bolstering-lantern": "lightbulb.fill", "faulty-conductor": "bolt.trianglebadge.exclamationmark.fill", "light-flux-pauldron": "sun.max.fill",
        "alien-head": "brain.head.profile", "purity": "drop.fill", "hardlight-afterburner": "forward.fill", "lysate-cell": "testtube.2",
        "fuel-cell": "battery.100percent", "gesture-of-the-drowned": "hand.raised.fill", "57-leaf-clover": "camera.macro", "ultimate-meal": "takeoutbag.and.cup.and.straw.fill",
        "atg-missile-mk-1": "location.north.fill", "plasma-shrimp": "fish.fill", "pocket-i-c-b-m": "airplane", "ukulele": "guitars.fill", "polylute": "music.note",
        "sentient-meat-hook": "link", "sticky-bomb": "timer", "brilliant-behemoth": "burst.fill", "molten-perforator": "flame.circle.fill",
        "charged-perforator": "bolt.circle.fill", "runic-lens": "sparkles", "electric-boomerang": "arrow.triangle.2.circlepath", "sauteed-worms": "tornado",
        "luminous-shot": "sun.and.horizon.fill", "kjaros-band": "flame.fill", "runalds-band": "snowflake", "singularity-band": "circle.circle.fill",
        "tri-tip-dagger": "drop.triangle.fill", "noxious-thorn": "allergens.fill", "sanguine-chalice": "wineglass.fill", "shatterspleen": "heart.slash.fill",
        "needletick": "pin.fill", "ignition-tank": "fuelpump.fill", "lost-seers-lenses": "eye.fill", "nightmare-demon": "eye.trianglebadge.exclamationmark.fill",
        "vile-censer": "smoke.fill", "shuriken": "staroflife.fill", "unstable-tesla-coil": "bolt.fill", "mired-urn": "cylinder.fill",
        "egocentrism": "person.crop.circle.fill", "little-disciple": "wind", "frost-relic": "wind.snow", "voidsent-flame": "flame", "old-guillotine": "scissors",
        "gasoline": "drop.halffull", "will-o-the-wisp": "lamp.table.fill", "ceremonial-dagger": "asterisk", "resonance-disc": "opticaldisc.fill",
        "visions-of-heresy": "eyes.inverse", "hooks-of-heresy": "hurricane", "essence-of-heresy": "heart.fill",
    ]
}
