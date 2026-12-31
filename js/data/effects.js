// What each item does to damage, in plain words, at the current stack count.
// An item listed here is modelled by engine.js; anything else is tracked but has no effect on the maths.

const pct = x => `${+(x * 100).toFixed(1)}%`;

export const EFFECTS = {
  // Damage multipliers
  'crowbar': n => `+${pct(0.75 * n)} damage to targets above 90% health`,
  'focus-crystal': n => `+${pct(0.2 * n)} damage within 13 m`,
  'delicate-watch': n => `+${pct(0.2 * n)} damage until it breaks`,
  'armor-piercing-rounds': n => `+${pct(0.2 * n)} damage to bosses`,
  'shaped-glass': n => `x${2 ** n} base damage, max health / ${2 ** n}`,
  'irradiant-pearl': n => `+${pct(0.1 * n)} damage, attack speed and crit chance`,
  'chronic-expansion': n => `+${pct(0.035 + 0.01 * (n - 1))} damage per recent kill, up to ${10 + 5 * (n - 1)}`,
  'growth-nectar': n => `+4% to all stats per active buff, up to ${4 * n}`,
  'collectors-compulsion': n => `+3% to all stats per recent pickup, up to ${3 + 2 * (n - 1)}`,
  'mercurial-rachis': () => '+50% damage inside the ward',
  'hearty-stew': () => 'Adds your health regen to base damage at full health',
  'death-mark': () => '+50% damage to targets with 4 or more debuffs',
  'breaching-fin': n => `Launched targets take +10% damage per launch, up to ${n + 1}`,
  'networked-suffering': n => `45% of all damage is pooled and dealt to up to ${4 + 2 * (n - 1)} infected enemies`,
  // Armor
  'shattering-justice': () => '-60 target armor after 5 hits',
  'symbiotic-scorpion': n => `-${2 * n} target armor per hit, permanent`,
  // Crit
  'lens-makers-glasses': n => `+${10 * n}% crit chance`,
  'harvesters-scythe': () => '+5% crit chance (does not stack)',
  'predatory-instincts': n => `+5% crit chance; crits grant up to +${12 * (3 + 2 * (n - 1))}% attack speed`,
  'hikers-boots': n => `+${10 * n}% crit chance and crit damage when fully stacked`,
  'laser-scope': n => `+${100 * n}% crit damage`,
  // Attack speed
  'soldiers-syringe': n => `+${15 * n}% attack speed`,
  'mocha': n => `+${7.5 * n}% attack speed`,
  'warbanner': () => '+30% attack speed near a banner',
  'war-horn': () => '+70% attack speed after using equipment',
  'berzerkers-pauldron': () => '+100% attack speed after 4 quick kills',
  'bolstering-lantern': n => `+${+(10 + 3.5 * (n - 1)).toFixed(1)}% attack speed per nearby character, up to ${n + 2}`,
  'faulty-conductor': () => '+30% attack speed while energized; electric damage always crits',
  'light-flux-pauldron': n => `Attack speed / ${n + 1}, cooldowns / ${2 ** n}`,
  // Cooldowns and luck
  'alien-head': n => `Cooldowns x${+(0.75 ** n).toFixed(2)}`,
  'purity': n => `Cooldowns -${n + 1} s, luck -${n}`,
  'hardlight-afterburner': n => `Utility cooldown -33%, +${2 * n} charges`,
  'lysate-cell': n => `Special cooldown -33%, +${n} charges`,
  'fuel-cell': n => `Equipment cooldown x${+(0.85 ** n).toFixed(2)}`,
  'gesture-of-the-drowned': n => `Equipment cooldown x${+(0.5 * 0.85 ** (n - 1)).toFixed(2)}`,
  '57-leaf-clover': n => `Failed rolls get ${n} more ${n > 1 ? 'tries' : 'try'}`,
  'ultimate-meal': n => `Failed rolls get ${2 * n} more tries at full health`,
  // On hit
  'atg-missile-mk-1': n => `10% chance: missile for ${300 * n}% TOTAL damage`,
  'plasma-shrimp': n => `With a shield, every hit fires a missile for ${40 * n}% TOTAL damage`,
  'pocket-i-c-b-m': n => `Missiles fire three at a time${n > 1 ? `, +${50 * (n - 1)}% damage` : ''}`,
  'ukulele': n => `25% chance: 80% TOTAL damage to ${3 + 2 * (n - 1)} other enemies`,
  'polylute': n => `25% chance: ${3 * n} hits of 60% TOTAL damage`,
  'sentient-meat-hook': n => `${pct(1 - 1 / (1 + 0.2 * n))} chance: hooks ${10 + 5 * (n - 1)} other enemies for 100% TOTAL`,
  'sticky-bomb': n => `${5 * n}% chance: bomb for 180% TOTAL damage`,
  'brilliant-behemoth': n => `Hits explode for 60% TOTAL damage in ${4 + 2.5 * (n - 1)} m`,
  'molten-perforator': n => `10% chance: 3 magma balls of ${300 * n}% TOTAL damage`,
  'charged-perforator': n => `10% chance: lightning for ${500 * n}% TOTAL damage`,
  'runic-lens': n => `Meteor for 2000%+ base damage; big hits raise the chance by ${3 * n}% per 100% dealt`,
  'electric-boomerang': n => `15% chance: boomerang hitting twice for ${120 * n}% base damage`,
  'sauteed-worms': n => `10% chance: wyrm dealing ${500 * n}% TOTAL damage per second for 10 s`,
  'luminous-shot': n => `Secondary uses charge the primary with ${175 + 50 * (n - 1)}% TOTAL lightning; secondary cooldown -20%`,
  'kjaros-band': n => `Hits of 400%+ add ${300 * n}% TOTAL damage every 10 s`,
  'runalds-band': n => `Hits of 400%+ add ${250 * n}% TOTAL damage every 10 s`,
  'singularity-band': n => `Hits of 400%+ add ${100 * n}% TOTAL damage every 20 s`,
  'tri-tip-dagger': n => `${Math.min(100, 10 * n)}% chance to bleed for 240% base damage`,
  'noxious-thorn': () => '10% chance to bleed for 240% base damage',
  'sanguine-chalice': () => '10% chance to bleed for 240% base damage',
  'shatterspleen': () => '+5% crit chance; crits bleed for 240% base damage',
  'needletick': n => `${Math.min(100, 10 * n)}% chance to collapse for 400% base damage`,
  'ignition-tank': n => `Burns deal +${300 * n}% damage`,
  'lost-seers-lenses': n => `${0.5 * n}% chance to instantly kill non-bosses`,
  'nightmare-demon': n => `Haunts a target; every 1600% dealt sets off a ${600 * n}% explosion`,
  'vile-censer': n => `Skill hits on stunned targets release ${200 + 100 * (n - 1)}% base damage`,
  // Constant damage
  'shuriken': n => `Primary skill throws ${400 + 100 * (n - 1)}% base damage shurikens, ${n + 2} every 10 s`,
  'unstable-tesla-coil': n => `200% base damage every 0.5 s to ${3 + 2 * (n - 1)} enemies, on half the time`,
  'mired-urn': n => `100% base damage per second to ${n} nearby ${n > 1 ? 'enemies' : 'enemy'}`,
  'egocentrism': n => `A 360% base damage bomb every ${+(3 / n).toFixed(2)} s`,
  'little-disciple': n => `Wisps for ${300 * n}% base damage while sprinting`,
  'frost-relic': () => '1200% base damage per second around you after kills',
  'voidsent-flame': n => `First hit bursts for ${260 + 156 * (n - 1)}% base damage`,
  'old-guillotine': n => `Executes elites below ${pct(1 - 1 / (1 + 0.13 * n))} health`,
  // On kill (shown in the on-kill panel)
  'gasoline': n => `Kills deal 150% and burn for ${150 + 75 * (n - 1)}% base damage`,
  'will-o-the-wisp': n => `Kills explode for ${350 + 280 * (n - 1)}% base damage`,
  'ceremonial-dagger': n => `Kills launch 3 daggers for ${150 * n}% base damage each`,
  'resonance-disc': n => `Every 4 kills: ${4000 * n}% base damage explosion`,
  // Heresy
  'visions-of-heresy': () => 'Replaces your primary with Hungering Gaze',
  'hooks-of-heresy': () => 'Replaces your secondary with Slicing Maelstrom',
  'essence-of-heresy': () => 'Replaces your special with Ruin',
};

// Situational effects the player can switch on and off. `max` makes it a stack slider.
// `held(items, equipment)` decides whether it is shown.
const has = (...ids) => items => ids.some(id => items[id] > 0);
export const CONDITIONS = [
  { id: 'near', label: 'Within 13 m of the target', def: true, held: has('focus-crystal', 'mired-urn') },
  { id: 'fullHealth', label: 'You are at full health', def: true, held: has('hearty-stew', 'ultimate-meal') },
  { id: 'watch', label: 'Delicate Watch intact', def: true, held: has('delicate-watch') },
  { id: 'shield', label: 'You have a shield up', def: true, held: has('plasma-shrimp') },
  { id: 'ward', label: 'Inside the Rachis ward', def: true, held: has('mercurial-rachis') },
  { id: 'warbanner', label: 'Near a Warbanner', def: true, held: has('warbanner') },
  { id: 'warhorn', label: 'War Horn active', def: true, held: has('war-horn') },
  { id: 'pauldron', label: "Berzerker's frenzy active", def: false, held: has('berzerkers-pauldron') },
  { id: 'energized', label: 'Energized by Faulty Conductor (7 s at a time)', def: true, held: has('faulty-conductor') },
  { id: 'boots', label: "Hiker's Boots fully stacked", def: true, held: has('hikers-boots') },
  { id: 'mark', label: 'Target has 4+ debuffs (Death Mark)', def: true, held: has('death-mark') },
  { id: 'justice', label: 'Shattering Justice applied', def: true, held: has('shattering-justice') },
  { id: 'sprinting', label: 'Sprinting while attacking', def: false, held: has('little-disciple') },
  { id: 'storm', label: 'Ice storm active (recent kills)', def: false, held: has('frost-relic') },
  { id: 'expansion', label: 'Chronic Expansion stacks', def: 'max', max: i => 10 + 5 * (i['chronic-expansion'] - 1), held: has('chronic-expansion') },
  { id: 'nectar', label: 'Growth Nectar buffs', def: 'max', max: i => 4 * i['growth-nectar'], held: has('growth-nectar') },
  { id: 'collector', label: "Collector's Compulsion stacks", def: 'max', max: i => 3 + 2 * (i['collectors-compulsion'] - 1), held: has('collectors-compulsion') },
  { id: 'lantern', label: 'Characters near the lantern', def: 'max', max: i => 2 + i['bolstering-lantern'], held: has('bolstering-lantern') },
  { id: 'fin', label: 'Breaching Fin stacks on target', def: 0, max: i => 1 + i['breaching-fin'], held: has('breaching-fin') },
  { id: 'hud', label: 'Ocular HUD active', def: true, held: (_, eq) => eq === 'ocular-hud' },
  { id: 'tonic', label: 'Spinel Tonic active', def: true, held: (_, eq) => eq === 'spinel-tonic' },
  { id: 'opus', label: "Gorag's Opus active", def: true, held: (_, eq) => eq === 'gorags-opus' },
];

export const ELITES = [
  { id: 'none', name: 'Not elite', hp: 1 },
  { id: 'tier1', name: 'Tier 1 elite (Blazing, Glacial, Overloading)', hp: 4 },
  { id: 'mending', name: 'Mending elite', hp: 3 },
  { id: 'gilded', name: 'Gilded elite', hp: 5 },
  { id: 'tier2', name: 'Tier 2 elite (Malachite, Celestine, Twisted)', hp: 18 },
  { id: 'collective', name: 'Collective elite', hp: 16 },
  { id: 'perfected', name: 'Perfected elite', hp: 2 },
];

// Damage these sources deal counts as electric (Faulty Conductor makes it crit).
export const ELECTRIC = new Set(['ukulele', 'luminous-shot', 'unstable-tesla-coil', 'electric-boomerang', 'little-disciple', 'charged-perforator', 'polylute', 'sauteed-worms']);
