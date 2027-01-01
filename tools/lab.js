// The sums behind the iOS app's Tools tab. Like bridge.js: JSON strings in, JSON strings out.
import { SURVIVORS, ITEMS, ENEMIES } from '../js/data/catalog.js';
import { skillsFor, simulate, rankItems, changeItem, isModelled } from '../js/engine.js';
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
