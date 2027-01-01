// The sums behind the iOS app's Tools tab. Like bridge.js: JSON strings in, JSON strings out.
import { SURVIVORS, ITEMS, ENEMIES } from '../js/data/catalog.js';
import { ELITES } from '../js/data/effects.js';
import { skillsFor, simulate, rankItems, changeItem, isModelled, computeStats, itemById, enemyById } from '../js/engine.js';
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
