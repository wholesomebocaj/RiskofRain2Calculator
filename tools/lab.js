// The sums behind the iOS app's Tools tab. Like bridge.js: JSON strings in, JSON strings out.
import { SURVIVORS, ITEMS, ENEMIES } from '../js/data/catalog.js';
import { ELITES } from '../js/data/effects.js';
import { skillsFor, simulate, rankItems, changeItem, isModelled, computeStats, itemById, enemyById, eliteById, survivorById, armorMultiplier, conditionValue, enemyHealth } from '../js/engine.js';
import { normalise } from '../js/state.js';
import { metric, skillIcon } from './bridge.js';

const time = r => (Number.isFinite(r.ttk) ? r.ttk : null);
const summarise = b => { const r = simulate(b); return { build: b, dps: metric(r), ttk: time(r), skillName: r.skill.name }; };

export const summary = json => JSON.stringify(summarise(normalise(JSON.parse(json))));

/** The single best pickup from some tiers, or null when nothing helps. Repeating it grows a build greedily. */
export function pick(json, tiers) {
  const b = normalise(JSON.parse(json)), allowed = new Set(tiers.split(','));
  const best = rankItems(b, i => allowed.has(i.rarity))[0];
  if (!best || best.gain < 5e-4) return 'null';
  return JSON.stringify({ id: best.id, ...summarise(normalise({ ...b, items: changeItem(b.items, best.id, 1) })) });
}

/** One survivor carrying this build's items, with whichever of their skills does the most. */
export function survivorBest(json, survivor) {
  const raw = JSON.parse(json);
  const b = normalise({ ...raw, survivor, options: raw.survivor === survivor ? raw.options : {} });
  const ranked = skillsFor(b).filter(s => s.slot !== 'equipment').map(s => ({ skill: s, dps: metric(simulate(b, s.id)) })).sort((x, y) => y.dps - x.dps);
  const { skill, dps } = ranked[0];
  return JSON.stringify({ id: survivor, skill: skill.id, skillName: skill.name, icon: skillIcon(skill), dps });
}

/** How long this build takes to kill every boss, one at a time, at the current target's level and elite type. */
export function bossTimes(json) {
  const b = normalise(JSON.parse(json));
  return JSON.stringify(ENEMIES.filter(e => e.boss).map(e => ({ id: e.id, name: e.name, ttk: time(simulate({ ...b, target: { ...b.target, enemy: e.id, count: 1, health: 'fight' } })) })));
}

/** The share of DPS lost by giving up one of each item held, or all of them. Below zero means the item is holding you back. */
export function worth(json) {
  const b = normalise(JSON.parse(json)), now = metric(simulate(b));
  const lost = (id, n) => {
    const items = { ...b.items };
    if (n) items[id] = n; else delete items[id];
    const r = simulate({ ...b, items });
    return r && 1 - metric(r) / now;   // null when the skill itself comes from the item
  };
  return JSON.stringify(Object.entries(b.items).map(([id, count]) => (isModelled(id) ? { id, count, one: lost(id, count - 1), all: lost(id, 0) } : { id, count, one: 0, all: 0 })).filter(x => x.one !== null && x.all !== null));
}

/** Seconds to kill the target at each of these enemy levels. */
export function killTimes(json, levels) {
  const b = normalise(JSON.parse(json));
  return JSON.stringify(JSON.parse(levels).map(level => time(simulate({ ...b, target: { ...b.target, level } }))));
}

const random = seed => () => { seed = (seed + 0x6D2B79F5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
// A small chest holds one weighted list: every item carries its rarity's weight. https://riskofrain2.wiki.gg/wiki/Chests
const CHEST = { common: 0.792, uncommon: 0.198, legendary: 0.0099 };
const CHEST_POOL = ITEMS.filter(i => CHEST[i.rarity]);
const CHEST_TOTAL = CHEST_POOL.reduce((sum, i) => sum + CHEST[i.rarity], 0);
const UNCOMMON = ITEMS.filter(i => i.rarity === 'uncommon');
const BOSS = ITEMS.filter(i => i.rarity === 'boss' && !i.id.endsWith('pearl'));   // pearls come from Cleansing Pools

/** Items from a made-up run: small chests, then a teleporter reward (uncommon, 15% boss) on each stage. */
export function loot(seed, stages, chests) {
  const next = random(seed), any = list => list[Math.floor(next() * list.length)];
  const found = [];
  for (let s = 0; s < stages; s++) {
    for (let c = 0; c < chests; c++) {
      let roll = next() * CHEST_TOTAL;
      found.push((CHEST_POOL.find(i => (roll -= CHEST[i.rarity]) < 0) || CHEST_POOL.at(-1)).id);
    }
    found.push(any(next() < 0.15 ? BOSS : UNCOMMON).id);
  }
  return JSON.stringify({ survivor: any(SURVIVORS.filter(s => s.id !== 'heretic')).id, found });
}

/** This build against its target as every kind of elite. */
export function eliteTimes(json) {
  const b = normalise(JSON.parse(json));
  return JSON.stringify(ELITES.map(e => ({ id: e.id, name: e.name, ttk: time(simulate({ ...b, target: { ...b.target, elite: e.id, health: 'fight' } })) })));
}

/** DPS as one thing changes: `level` from 1 to 99, or `count` (enemies nearby) from 1 to 30. */
export function whatIf(json, axis) {
  const b = normalise(JSON.parse(json));
  const values = Array.from({ length: axis === 'level' ? 99 : 30 }, (_, i) => i + 1);
  return JSON.stringify(values.map(value => ({ value, dps: metric(simulate(axis === 'level' ? { ...b, level: value } : { ...b, target: { ...b.target, count: value } })) })));
}

const HERESY = /-of-heresy$/;
/** What a 3D printer would do: every item held from one tier turned into the same item. */
export function printer(json, tier) {
  const b = normalise(JSON.parse(json));
  const rest = Object.fromEntries(Object.entries(b.items).filter(([id]) => itemById[id].rarity !== tier));
  const count = Object.entries(b.items).reduce((sum, [id, n]) => sum + (itemById[id].rarity === tier ? n : 0), 0);
  const now = metric(simulate(b));
  const options = !count ? [] : ITEMS.filter(i => i.rarity === tier && isModelled(i.id) && !HERESY.test(i.id)).map(i => {
    const build = normalise({ ...b, items: { ...rest, [i.id]: count } });
    return { id: i.id, build, dps: metric(simulate(build)) };
  }).sort((x, y) => y.dps - x.dps);
  return JSON.stringify({ count, now, options });
}

/** Things worth knowing about a build, most useful first. */
export function tips(json) {
  const b = normalise(JSON.parse(json)), r = simulate(b), now = metric(r), stats = computeStats(b), out = [];
  const held = id => b.items[id] || 0, skill = r.skill, name = id => itemById[id].name;
  const add = (icon, text) => out.push({ id: out.length, icon, text });
  const same = items => { const x = simulate({ ...b, items }); return x && Math.abs(metric(x) / now - 1) < 1e-9; };

  const others = skillsFor(b).map(s => ({ s, dps: metric(simulate(b, s.id)) })).sort((x, y) => y.dps - x.dps);
  if (others[0].s.id !== skill.id && others[0].dps > now * 1.2) add(skillIcon(others[0].s), `${others[0].s.name} would do ${others[0].dps > now * 2 ? `${(others[0].dps / now).toFixed(1)} times the damage` : `${Math.round((others[0].dps / now - 1) * 100)}% more damage`} with these items.`);

  const glasses = held('lens-makers-glasses');
  let spare = 0;
  while (spare < glasses && stats.critChance > 1 && same({ ...b.items, 'lens-makers-glasses': glasses - spare - 1 })) spare++;
  if (spare) add("items/lens-makers-glasses", `Your crit chance is past 100%. You could lose ${spare} ${spare === 1 ? 'pair' : 'pairs'} of Lens-Maker's Glasses and deal the same damage.`);

  const idle = id => held(id) && same(Object.fromEntries(Object.entries(b.items).filter(([x]) => x !== id)));
  const because = (ids, text) => { for (const id of ids) if (idle(id)) add(`items/${id}`, `${name(id)} ${text}`); };
  because(['kjaros-band', 'runalds-band', 'singularity-band'], 'never goes off here. It needs a single hit of at least 400% damage.');
  if (!enemyById[b.target.enemy].boss) because(['armor-piercing-rounds'], 'only helps against bosses.');
  if (b.target.elite === 'none') because(['old-guillotine'], 'only helps against elites.');
  if (skill.slot !== 'primary') because(['shuriken', 'luminous-shot'], 'only counts while you use your primary skill.');
  if (b.target.health === 'low') because(['crowbar'], 'only helps against enemies above 90% health.');
  if (enemyById[b.target.enemy].boss) because(['lost-seers-lenses'], "can't destroy bosses.");
  if (b.target.count === 1) because(['ukulele', 'sentient-meat-hook'], 'needs a second enemy nearby to hit.');
  because(['laser-scope'], 'needs a skill that can crit.');
  if (r.ttk !== null && r.ttk <= r.cycle && Number.isFinite(r.ttk)) add(`enemies/${b.target.enemy}`, `One use of ${skill.name} is enough to kill this target. Try a tougher one.`);
  return JSON.stringify(out.slice(0, 5));
}

const DRAFT_POOL = ITEMS.filter(i => isModelled(i.id) && CHEST[i.rarity]);
/** A survivor and a choice of three items each round. Every fifth round is all legendary. */
export function draft(seed, rounds) {
  const next = random(seed), any = list => list[Math.floor(next() * list.length)];
  const draw = pool => {
    const total = pool.reduce((sum, i) => sum + CHEST[i.rarity], 0);
    let roll = next() * total;
    return pool.find(i => (roll -= CHEST[i.rarity]) < 0) || pool.at(-1);
  };
  const survivor = any(SURVIVORS.filter(s => s.id !== 'heretic')).id;
  const offers = Array.from({ length: rounds }, (_, round) => {
    let pool = DRAFT_POOL.filter(i => ((round + 1) % 5 ? i.rarity !== 'legendary' : i.rarity === 'legendary'));
    return Array.from({ length: 3 }, () => { const item = draw(pool); pool = pool.filter(i => i !== item); return item.id; });
  });
  const build = normalise({ survivor, level: 15, target: { enemy: 'stone-titan', level: 15 } });
  build.skill = JSON.parse(survivorBest(JSON.stringify(build), survivor)).skill;
  return JSON.stringify({ build, offers });
}

/** Plays a draft by always taking whatever helps most right now. */
export function draftRival(json, offers) {
  let b = normalise(JSON.parse(json));
  const picks = [];
  for (const offer of JSON.parse(offers)) {
    const [best] = offer.map(id => { const build = normalise({ ...b, items: changeItem(b.items, id, 1) }); return { id, build, dps: metric(simulate(build)) }; }).sort((x, y) => y.dps - x.dps);
    b = best.build;
    picks.push(best.id);
  }
  return JSON.stringify({ picks, dps: metric(simulate(b)) });
}

/** Builds to start from, one idea each. */
export const STARTERS = [
  { name: 'On-hit machine gun', about: 'Double Tap fires so fast that every chance item keeps going off.', survivor: 'commando', skill: 'double-tap', items: { 'soldiers-syringe': 5, 'sticky-bomb': 3, 'tri-tip-dagger': 3, 'atg-missile-mk-1': 3, 'molten-perforator': 1, '57-leaf-clover': 1 } },
  { name: 'Band slam', about: "Thunderslam's huge hit sets off both elemental bands every time they're ready.", survivor: 'loader', skill: 'thunderslam', items: { crowbar: 5, 'kjaros-band': 3, 'runalds-band': 3, 'armor-piercing-rounds': 4, 'alien-head': 1 } },
  { name: 'Weak point sniper', about: 'Railgunner turns crit chance into crit damage, so glasses never go to waste.', survivor: 'railgunner', skill: 'm99', items: { 'lens-makers-glasses': 10, 'laser-scope': 2, crowbar: 4, 'armor-piercing-rounds': 3 } },
  { name: 'Crit archer', about: 'Ten glasses make every arrow crit, and Predatory Instincts speeds them up.', survivor: 'huntress', skill: 'flurry', items: { 'lens-makers-glasses': 10, 'predatory-instincts': 3, 'soldiers-syringe': 4, 'laser-scope': 1, 'atg-missile-mk-1': 2 } },
  { name: 'Nail storm', about: 'More nails, more rolls. Built around the Auto-Nailgun and on-hit damage.', survivor: 'mul-t', skill: 'auto-nailgun', items: { 'sticky-bomb': 5, 'soldiers-syringe': 3, 'atg-missile-mk-1': 3, 'brilliant-behemoth': 1, 'molten-perforator': 1 } },
  { name: 'Missile swarm', about: 'Pocket I.C.B.M. triples every missile the ATGs fire.', survivor: 'mercenary', skill: 'laser-sword', items: { 'atg-missile-mk-1': 6, 'pocket-i-c-b-m': 1, 'soldiers-syringe': 4, 'lens-makers-glasses': 5 } },
  { name: 'Glass cannon', about: 'Each Shaped Glass doubles your damage and halves your health. Good luck.', survivor: 'bandit', skill: 'lights-out', items: { 'shaped-glass': 2, crowbar: 5, 'laser-scope': 1, 'alien-head': 2, 'lens-makers-glasses': 4 } },
  { name: 'Burn it all', about: 'Ignition Tanks make every burn hit four times as hard or more.', survivor: 'artificer', skill: 'flamethrower', items: { 'ignition-tank': 3, 'molten-perforator': 1, 'lysate-cell': 1, gasoline: 4, 'focus-crystal': 4 } },
];
export const starters = () => JSON.stringify(STARTERS.map(({ name, about, ...raw }) => ({ name, about, ...summarise(normalise({ ...raw, level: 15, target: { enemy: 'stone-titan', level: 15 } })) })));

// Damage stat at level 1. All of them gain a fifth of it per level. https://riskofrain2.wiki.gg/wiki/Monsters
const ENEMY_DAMAGE = { 'alloy-hunter': 15, 'alloy-worship-unit': 15, 'anima-harvester': 13.5, aurelionite: 40, 'beetle-queen': 25, 'clay-dunestrider': 20, 'corroded-wurm': 12, 'echo-of-providence': 15, 'false-son-boss': 18, grandparent: 26, grovetender: 23, 'imp-overlord': 16, 'lynx-totem': 20, 'magma-worm': 10, mithrix: 16, 'overloading-worm': 50, scavenger: 4, shruum: 7, 'solus-amalgamator': 15, 'solus-control-unit': 15, 'solus-heart': 11, 'solus-wing': 15, 'stone-titan': 40, 'twisted-scavenger': 4, 'void-devastator': 12, voidling: 15, 'wandering-vagrant': 6.5, 'xi-construct': 13, 'alloy-vulture': 15, 'alpha-construct': 12, beetle: 12, 'beetle-guard': 12, 'bighorn-bison': 12, 'blind-pest': 15, 'blind-vermin': 15, 'brass-contraption': 10, child: 14, 'clay-apothecary': 20, 'clay-templar': 16, 'elder-lemurian': 16, geep: 6, gip: 3, 'greater-wisp': 15, gup: 12, halcyonite: 20, 'hermit-crab': 12, imp: 10, jellyfish: 5, larva: 11, lemurian: 12, 'lesser-wisp': 3.5, 'lunar-chimera-exploder': 11, 'lunar-chimera-golem': 35, 'lunar-chimera-wisp': 15, 'lynx-assassin': 14, 'lynx-berserker': 15, 'lynx-deadeye': 12, 'mini-mushrum': 16, parent: 16, 'scorch-worm': 20, 'solus-distributor': 12, 'solus-extractor': 15, 'solus-invalidator': 10, 'solus-probe': 15, 'solus-prospector': 10, 'solus-scorcher': 12, 'solus-transporter': 15, 'stone-golem': 20, 'void-barnacle': 6, 'void-jailer': 14, 'void-reaver': 12 };
const enemyDamage = (id, level) => ENEMY_DAMAGE[id] * (1 + 0.2 * (level - 1));

/** Health, shield, armor and so on. Formulas: https://riskofrain2.wiki.gg/wiki/Health and /wiki/Armor */
function defences(b, { rested, sprinting, strength }) {
  const s = survivorById[b.survivor], n = id => b.items[id] || 0, up = b.level - 1, factor = 1 + 0.2 * up;
  const fix = n('quick-fix') ? 1.5 + 0.15 * (n('quick-fix') - 1) : 1, curse = 2 ** n('shaped-glass'), tonic = conditionValue(b, 'tonic');
  const own = s.hp + s.hpLvl * up;
  const flat = own + 100 * n('infusion') + 25 * n('bison-steak') + 40 * n('titanic-knurl') + 50 * n('seared-steak');
  const scale = 1 + 0.1 * (n('pearl') + n('irradiant-pearl')) + n('stone-flux-pauldron') + 0.05 * n('seared-steak') + 0.04 * conditionValue(b, 'nectar') + 0.03 * conditionValue(b, 'collector');
  let health = (own + (flat * scale - own) * fix) * (tonic ? 1.5 : 1) / curse;
  let shield = health * (0.08 * n('personal-shield-generator') + (n('plasma-shrimp') ? 0.1 : 0) + (n('kinetic-dampener') ? 0.04 : 0));
  if (n('transcendence')) { shield += health * (1.25 + 0.25 * n('transcendence')); health = 1; }
  const armor = s.armor * (1 + 0.1 * n('irradiant-pearl')) + (sprinting ? 30 * n('rose-buckler') : 0) + (rested ? 100 * n('oddly-shaped-opal') : 0) + (shield > 0 ? 30 * n('kinetic-dampener') : 0);
  const regen = ((s.regen + s.regenLvl * up) + (1.6 * n('titanic-knurl') + 0.1 * n('irradiant-pearl') + (rested ? 3 * n('cautious-slug') : 0)) * factor * fix) * (tonic ? 4 : 1);
  const block = 1 - 1 / (1 + 0.15 * n('tougher-times')), plates = 5 * n('repulsion-armor-plate');
  const hit = enemyDamage(b.target.enemy, b.target.level) * strength, taken = Math.max(1, hit * armorMultiplier(armor) - plates);
  return { health, shield, armor, regen, block, plates, hit, taken, exact: (health + shield) / taken / (1 - block) };
}
const DEFENSIVE = ['bison-steak', 'personal-shield-generator', 'repulsion-armor-plate', 'tougher-times', 'oddly-shaped-opal', 'infusion', 'kinetic-dampener', 'rose-buckler', 'titanic-knurl', 'pearl', 'irradiant-pearl', 'stone-flux-pauldron', 'transcendence', 'seared-steak'];

/** How much this build can take. `options`: rested (not hit for 7 s), sprinting, strength (1 is a 100% damage attack). */
export function toughness(json, options) {
  const b = normalise(JSON.parse(json)), o = JSON.parse(options), now = defences(b, o);
  const better = DEFENSIVE.map(id => ({ id, gain: defences({ ...b, items: changeItem(b.items, id, 1) }, o).exact / now.exact - 1 })).filter(x => x.gain > 5e-4).sort((x, y) => y.gain - x.gain);
  // Blocked hits cost nothing, so on average they stretch out the ones that land.
  return JSON.stringify({ ...now, hits: Math.ceil((now.health + now.shield) / now.taken - 1e-9) / (1 - now.block), better });
}

/** Every enemy's numbers at one level, as one kind of elite. Damage leaves out elite bonuses. */
export function enemyBook(level, elite) {
  return JSON.stringify(ENEMIES.map(e => ({ id: e.id, name: e.name, boss: !!e.boss, health: enemyHealth({ enemy: e.id, level, elite: eliteById[elite] ? elite : 'none' }), armor: e.armor, damage: enemyDamage(e.id, level) })));
}

/** Every survivor's numbers at one level, with no items. */
export function survivorBook(level) {
  const up = level - 1;
  return JSON.stringify(SURVIVORS.map(s => ({ id: s.id, name: s.name, health: s.hp + s.hpLvl * up, regen: s.regen + s.regenLvl * up, damage: s.dmg + s.dmgLvl * up, armor: s.armor, speed: s.speed })));
}

const CHESTS = { small: CHEST, large: { uncommon: 0.8, legendary: 0.2 }, legendary: { legendary: 1 } };
const chestPool = kind => { const pool = ITEMS.filter(i => CHESTS[kind][i.rarity]); return { pool, weight: i => CHESTS[kind][i.rarity] || 0, total: pool.reduce((sum, i) => sum + CHESTS[kind][i.rarity], 0) }; };

/** What comes out of one chest. */
export function openChest(seed, kind) {
  const { pool, weight, total } = chestPool(kind);
  let roll = random(seed)() * total;
  return (pool.find(i => (roll -= weight(i)) < 0) || pool.at(-1)).id;
}

/** What to expect from a number of each chest, e.g. {"small":10,"large":2}. `item` can be an item's id or ''. */
export function chestOdds(counts, item) {
  const expected = { common: 0, uncommon: 0, legendary: 0 };
  let noLegendary = 1, noItem = 1;
  for (const [kind, n] of Object.entries(JSON.parse(counts))) {
    const { pool, weight, total } = chestPool(kind);
    const share = rarity => pool.reduce((sum, i) => sum + (i.rarity === rarity ? weight(i) : 0), 0) / total;
    for (const rarity of Object.keys(expected)) expected[rarity] += n * share(rarity);
    noLegendary *= (1 - share('legendary')) ** n;
    if (itemById[item]) noItem *= (1 - weight(itemById[item]) / total) ** n;
  }
  return JSON.stringify({ ...expected, anyLegendary: 1 - noLegendary, item: 1 - noItem });
}

const plain = text => text.toLowerCase().normalize('NFKD').replace(/[^a-z0-9]/g, '');
const ITEM_NAMES = new Map(ITEMS.map(i => [plain(i.name), i.id])), SURVIVOR_NAMES = new Map(SURVIVORS.map(s => [plain(s.name), s.id]));
/** Reads a list like "3x Crowbar, Ukulele" into a build. Null when no item is recognised. */
export function readList(text, json) {
  const b = JSON.parse(json), items = {}, unknown = [];
  let survivor = null;
  for (const line of text.slice(0, 20000).split(/[\n,;]+/).map(x => x.trim()).filter(x => plain(x))) {
    const counted = line.match(/^(\d{1,3})\s*[x×*]?\s+(.+)$/i) || line.match(/^(\d{1,3})[x×*](.+)$/i), after = line.match(/^(.+?)\s*(?:[x×*]\s*(\d{1,3})|\((\d{1,3})\))$/i);
    const tries = [[line, 1], counted && [counted[2], +counted[1]], after && [after[1], +(after[2] || after[3])]].filter(Boolean);
    const match = tries.find(([name]) => ITEM_NAMES.has(plain(name)));
    if (match) { const id = ITEM_NAMES.get(plain(match[0])); items[id] = (items[id] || 0) + match[1]; }
    else if (SURVIVOR_NAMES.has(plain(line))) survivor = SURVIVOR_NAMES.get(plain(line));
    else unknown.push(line);
  }
  if (!Object.keys(items).length) return 'null';
  const same = !survivor || survivor === b.survivor;
  return JSON.stringify({ build: normalise({ ...b, items, equipment: null, ...(same ? {} : { survivor, skill: null, options: {} }) }), unknown: unknown.length });
}
