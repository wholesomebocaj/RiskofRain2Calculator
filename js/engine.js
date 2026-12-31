// Damage engine. Pure functions, no DOM.
//
// The model follows the hit pipeline documented at https://riskofrain2.wiki.gg/wiki/Damage :
//   1. A hit has a damage value D (damage stat x skill multiplier) and a proc coefficient.
//   2. Every on-hit item rolls with chance x proc coefficient (then luck).
//      TOTAL-damage items scale from D *before* crits and conditional bonuses, inherit the crit
//      flag, and cannot appear twice in one chain (the "proc mask").
//   3. The target multiplies whatever arrives by crowbar, crystal, crit, armor and so on.
// All results are expected values: chances are averaged, not simulated with random numbers.

import { SURVIVORS, ITEMS, ENEMIES } from './data/catalog.js';
import { SKILLS, HERESY_SKILLS, EQUIPMENT_SKILLS, SURVIVOR_OPTIONS } from './data/skills.js';
import { CONDITIONS, ELITES, ELECTRIC, EFFECTS } from './data/effects.js';

const byId = list => Object.fromEntries(list.map(x => [x.id, x]));
export const survivorById = byId(SURVIVORS);
export const itemById = byId(ITEMS);
export const enemyById = byId(ENEMIES);
export const eliteById = byId(ELITES);
export const equipmentById = byId(EQUIPMENT_SKILLS);
const HERETIC_SET = ['visions-of-heresy', 'hooks-of-heresy', 'strides-of-heresy', 'essence-of-heresy'];

export const DEFAULT_TARGET = { enemy: 'stone-titan', level: 10, elite: 'none', count: 1, health: 'fight' };
export const MAX_LEVEL = 99;

export function newBuild(survivor = 'commando') {
  return { survivor, level: 10, items: {}, equipment: null, skill: skillsFor({ survivor, items: {} })[0].id, options: {}, conditions: {}, target: { ...DEFAULT_TARGET } };
}

// ---------------------------------------------------------------- small formulas

/** Chance after luck: extra tries on failure (positive) or re-rolls of successes (negative). */
export function withLuck(chance, luck) {
  const p = Math.min(1, Math.max(0, chance));
  return luck >= 0 ? 1 - (1 - p) ** (luck + 1) : p ** (1 - luck);
}

export const armorMultiplier = armor => (armor >= 0 ? 100 / (100 + armor) : 2 - 100 / (100 - armor));

export const enemyHealth = t => {
  const e = enemyById[t.enemy];
  return (e.hp + e.hpLvl * (t.level - 1)) * eliteById[t.elite].hp;
};

// ---------------------------------------------------------------- build helpers

/** Skills available to a build, with heresy items replacing slots. */
export function skillsFor(build) {
  const heretic = build.survivor === 'heretic';
  const heresy = HERESY_SKILLS.filter(s => heretic || build.items[s.item] > 0);
  const replaced = new Set(heresy.map(s => s.slot));
  const own = (SKILLS[build.survivor] || []).filter(s => !replaced.has(s.slot));
  const eq = equipmentById[build.equipment];
  const list = [...heresy, ...own];
  if (eq && !eq.buff) list.push({ ...eq, slot: 'equipment' });
  return list;
}

export function visibleConditions(build) {
  return CONDITIONS.filter(c => c.held(build.items, build.equipment));
}

export function conditionValue(build, id) {
  const c = CONDITIONS.find(x => x.id === id);
  if (!c.held(build.items, build.equipment)) return c.max ? 0 : false;
  const v = build.conditions[id] ?? c.def;
  if (!c.max) return !!v;
  const max = c.max(build.items);
  return v === 'max' ? max : Math.min(max, Math.max(0, v));
}

export function optionValue(build, def) {
  const v = build.options[def.id];
  if (def.toggle) return v === undefined ? def.def : !!v;
  if (def.options) return def.options.some(o => o[0] === v) ? v : def.def;
  return Number.isFinite(v) ? Math.min(def.max, Math.max(def.min, v)) : def.def;
}

/** Add (or remove) stacks, applying void corruption the way the game does. */
export function changeItem(items, id, delta) {
  const out = { ...items };
  const item = itemById[id];
  if (!item) return out;
  const target = delta > 0 && item.voidId && out[item.voidId] > 0 ? item.voidId : id;
  out[target] = Math.max(0, Math.min(999, (out[target] || 0) + delta));
  if (!out[target]) delete out[target];
  return corrupt(out);
}

/** Turn every stack that a held void item corrupts into that void item. */
export function corrupt(items) {
  const out = { ...items };
  for (const id of Object.keys(out)) {
    const v = itemById[id]?.voidId;
    if (v && out[v] > 0) { out[v] += out[id]; delete out[id]; }
  }
  return out;
}

export const isModelled = id => id in EFFECTS;

// ---------------------------------------------------------------- stats

export function computeStats(build) {
  const s = survivorById[build.survivor];
  const n = id => build.items[id] || 0;
  const cond = id => conditionValue(build, id);
  const opt = {};
  for (const o of SURVIVOR_OPTIONS[build.survivor] || []) opt[o.id] = optionValue(build, o);
  const up = build.level - 1;

  const levelDamage = s.dmg + s.dmgLvl * up;
  let regenBonus = 0;
  if (n('hearty-stew') && cond('fullHealth')) {
    const regen = (s.regen + s.regenLvl * up) + (2.5 * n('hearty-stew') + 1.6 * n('titanic-knurl') + 0.1 * n('irradiant-pearl')) * (1 + 0.2 * up);
    regenBonus = Math.max(0, regen);
  }
  const allStats = (1 + 0.04 * cond('nectar')) * (1 + 0.03 * cond('collector'));

  let damageMult = 1 + (cond('ward') ? 0.5 : 0) + 0.1 * n('irradiant-pearl') + (2 ** n('shaped-glass') - 1);
  if (cond('tonic')) damageMult *= 2;
  damageMult *= allStats;
  // Chronic Expansion is added to the final stat and ignores every other modifier.
  const expansion = n('chronic-expansion') ? cond('expansion') * (0.035 + 0.01 * (n('chronic-expansion') - 1)) : 0;
  const damageFor = level => (level + regenBonus) * damageMult + level * expansion;
  const damage = damageFor(levelDamage);

  const once = id => (n(id) ? 0.05 : 0);
  const bootStacks = cond('boots') ? 10 * n('hikers-boots') : 0;
  const critChance = (0.01 + 0.1 * n('lens-makers-glasses') + once('harvesters-scythe') + once('predatory-instincts') + once('shatterspleen')
    + 0.1 * n('irradiant-pearl') + 0.01 * bootStacks + (cond('hud') ? 1 : 0)) * allStats;
  let critMult = 2 + n('laser-scope') + 0.01 * bootStacks;
  const luck = n('57-leaf-clover') + (cond('fullHealth') ? 2 * n('ultimate-meal') : 0) - n('purity');

  let crit = withLuck(critChance, luck);
  if (build.survivor === 'railgunner') { critMult += critChance; crit = 0; }
  if (opt.backstab) crit = 1;

  let attackSpeed = 1 + 0.15 * n('soldiers-syringe') + 0.075 * n('mocha') + 0.1 * n('irradiant-pearl')
    + (cond('warbanner') ? 0.3 : 0) + (cond('warhorn') ? 0.7 : 0) + (cond('pauldron') || cond('opus') ? 1 : 0) + (cond('energized') ? 0.3 : 0)
    + (n('bolstering-lantern') ? cond('lantern') * (0.1 + 0.035 * (n('bolstering-lantern') - 1)) : 0)
    + 0.05 * (opt.spikesHeld || 0) + 0.3 * (opt.redScrap || 0) + (opt.recoverable || 0) / 100;
  if (n('predatory-instincts') && (crit > 0 || build.survivor === 'railgunner')) attackSpeed += 0.12 * (3 + 2 * (n('predatory-instincts') - 1));
  attackSpeed *= allStats;
  if (cond('tonic')) attackSpeed *= 1.7;
  attackSpeed = Math.max(0.1, attackSpeed / (1 + n('light-flux-pauldron')));

  const cdScale = 0.75 ** n('alien-head') * 0.5 ** n('light-flux-pauldron');
  const flat = n('purity') ? 1 + n('purity') : 0;
  const slotScale = {
    secondary: n('luminous-shot') ? 0.8 : 1,
    utility: n('hardlight-afterburner') ? 0.67 : 1,
    special: n('lysate-cell') ? 0.67 : 1,
  };
  const equipScale = 0.85 ** n('fuel-cell') * (n('gesture-of-the-drowned') ? 0.5 * 0.85 ** (n('gesture-of-the-drowned') - 1) : 1);
  const cooldown = (base, slot) => (slot === 'equipment' ? base * equipScale : Math.max(Math.min(base, 0.5), base * cdScale * (slotScale[slot] || 1) - flat));

  const moveSpeed = s.speed * (1 + 0.14 * n('pauls-goat-hoof') + 0.07 * n('mocha') + 0.1 * n('irradiant-pearl') + (cond('warbanner') ? 0.3 : 0)) * allStats * (1.45 + 0.25 * n('energy-drink'));

  return { levelDamage, damage, damageFor, critChance, crit, critMult, luck, attackSpeed, cooldown, cooldownScale: cdScale, sprintSpeed: moveSpeed, opt };
}

// ---------------------------------------------------------------- damage the target receives

function receivedMultipliers(build, stats) {
  const n = id => build.items[id] || 0;
  const cond = id => conditionValue(build, id);
  const enemy = enemyById[build.target.enemy];
  const list = [];
  const push = (label, value) => { if (Math.abs(value - 1) > 1e-9) list.push({ label, value }); };
  if (cond('near')) push('Focus Crystal', 1 + 0.2 * n('focus-crystal'));
  if (cond('watch')) push('Delicate Watch', 1 + 0.2 * n('delicate-watch'));
  if (enemy.boss) push('Armor-Piercing Rounds', 1 + 0.2 * n('armor-piercing-rounds'));
  if (cond('mark')) push('Death Mark', 1.5);
  push('Breaching Fin', 1 + 0.1 * cond('fin'));
  push('Lunar Ruin', 1 + 0.1 * (stats.opt.lunarRuin || 0));
  if (n('networked-suffering')) push('Networked Suffering', 1 + 0.45 * Math.min(build.target.count, 4 + 2 * (n('networked-suffering') - 1)));
  let armor = enemy.armor;
  if (cond('justice')) armor -= 60;
  if (stats.opt.weakened) armor -= 30;
  return { list, armor };
}

// ---------------------------------------------------------------- proc chains

// Items that can appear once per chain, in mask-bit order.
const CHAIN = ['atg-missile-mk-1', 'plasma-shrimp', 'ukulele', 'polylute', 'sentient-meat-hook', 'molten-perforator', 'charged-perforator', 'runic-lens', 'electric-boomerang', 'sauteed-worms', 'luminous-shot', 'singularity-band'];
const BIT = Object.fromEntries(CHAIN.map((id, i) => [id, 1 << i]));
const popcount = m => { let c = 0; while (m) { m &= m - 1; c++; } return c; };

/**
 * Push every seed hit through the on-hit pipeline.
 * seeds: {src, rate (hits per second), dmg (absolute D), proc, pc (crit chance), target: 0 main | 1 other}
 * limits: {lens, worms} scale factors for items that are capped in how often they can be active.
 */
function propagate(seeds, env, limits) {
  const { n, stats, enemies } = env;
  const E = enemies, others = E - 1;
  const base = stats.damage, luck = stats.luck, cm = stats.critMult;
  const avgCrit = pc => 1 + pc * (cm - 1);
  const out = { sources: new Map(), bandRate: 0, bandDamage: 0, seer: 0, shred: 0, lensRate: 0, wormRate: 0, skillHits: 0, skillPercent: 0 };
  const add = (src, target, amount) => {
    let s = out.sources.get(src);
    if (!s) out.sources.set(src, (s = [0, 0, 0]));
    s[target] += amount;
  };
  const energized = env.cond('energized');
  const critFor = (src, pc) => (energized && ELECTRIC.has(src) ? 1 : pc);
  const missiles = n('pocket-i-c-b-m') ? 3 : 1;
  const missileMult = n('pocket-i-c-b-m') ? 1 + 0.5 * (n('pocket-i-c-b-m') - 1) : 1;
  const burn = 0.5 * (1 + 3 * n('ignition-tank'));
  const bleedChance = 0.1 * n('tri-tip-dagger') + (n('noxious-thorn') ? 0.1 : 0) + (n('sanguine-chalice') ? 0.1 : 0);
  const hook = n('sentient-meat-hook') ? 1 - 1 / (1 + 0.2 * n('sentient-meat-hook')) : 0;

  const levels = Array.from({ length: CHAIN.length + 1 }, () => new Map());
  const hit = (src, mask, rate, dmg, proc, pc, target) => {
    if (rate <= 1e-9 || dmg <= 0) return;
    add(src, target, rate * dmg * avgCrit(pc));
    if (proc <= 0) return;
    // Merge hits of nearly equal size (7% buckets). Averaging keeps everything that is linear in
    // damage exact; only Runic Lens sees the rounding. A bucket edge sits on the bands' 400% line.
    const bucket = Math.floor(Math.log(dmg / (4 * base)) / 0.07 + 1e-6);
    const key = (((bucket + 512) * 4096 + mask) * 128 + Math.round(proc * 40)) * 4096 + Math.round(pc * 2000) * 2 + target;
    const level = levels[popcount(mask)];
    const state = level.get(key);
    if (state) { state.dmg = (state.dmg * state.rate + dmg * rate) / (state.rate + rate); state.rate += rate; }
    else level.set(key, { mask, rate, dmg, proc, pc, target });
  };
  /** Hits that leave the struck enemy and land on `count` different ones. */
  const spread = (src, mask, rate, dmg, proc, pc, from, count) => {
    if (!others || count <= 0) return;
    const c = Math.min(count, others);
    if (from === 0) hit(src, mask, rate * c, dmg, proc, pc, 1);
    else {
      hit(src, mask, (rate * c) / others, dmg, proc, pc, 0);
      hit(src, mask, rate * c * ((others - 1) / others), dmg, proc, pc, 1);
    }
  };

  for (const s of seeds) hit(s.src, s.mask || 0, s.rate, s.dmg, s.proc, s.pc, s.target);

  for (const level of levels) {
    for (const { mask, rate, dmg, proc, pc, target } of level.values()) {
      const roll = chance => withLuck(chance * proc, luck);
      const free = id => n(id) && !(mask & BIT[id]);
      const next = id => mask | BIT[id];

      // Effects that end the chain (proc coefficient 0)
      if (n('sticky-bomb')) add('sticky-bomb', target, rate * roll(0.05 * n('sticky-bomb')) * 1.8 * dmg * avgCrit(pc));
      if (n('brilliant-behemoth')) {
        const boom = rate * 0.6 * dmg * avgCrit(pc);
        add('brilliant-behemoth', 0, boom);
        if (others) add('brilliant-behemoth', 1, boom * others);
      }
      if (bleedChance) add('bleed', target, rate * roll(bleedChance) * 2.4 * proc * base);
      if (n('shatterspleen')) add('bleed', target, rate * pc * 2.4 * proc * base);
      if (n('needletick')) add('needletick', target, rate * roll(0.1 * n('needletick')) * 4 * base);
      if (target === 0) {
        if (dmg >= 4 * base - 1e-6) { out.bandRate += rate; out.bandDamage += rate * dmg * avgCrit(pc); }
        if (n('lost-seers-lenses')) out.seer += rate * roll(0.005 * n('lost-seers-lenses'));
        if (n('symbiotic-scorpion')) out.shred += rate * roll(1) * 2 * n('symbiotic-scorpion');
      }

      // Effects that hit again and can proc more items
      if (free('atg-missile-mk-1')) hit('atg-missile-mk-1', next('atg-missile-mk-1'), rate * roll(0.1) * missiles, 3 * n('atg-missile-mk-1') * missileMult * dmg, 1, pc, target);
      if (free('plasma-shrimp') && env.cond('shield')) hit('plasma-shrimp', next('plasma-shrimp'), rate * missiles, 0.4 * n('plasma-shrimp') * missileMult * dmg, 0.2, pc, target);
      if (free('ukulele')) spread('ukulele', next('ukulele'), rate * roll(0.25), 0.8 * dmg, 0.2, critFor('ukulele', pc), target, 3 + 2 * (n('ukulele') - 1));
      if (free('polylute')) hit('polylute', next('polylute'), rate * roll(0.25) * 3 * n('polylute'), 0.6 * dmg, 0.2, critFor('polylute', pc), target);
      if (free('sentient-meat-hook')) spread('sentient-meat-hook', next('sentient-meat-hook'), rate * roll(hook), dmg, 0.33, pc, target, 10 + 5 * (n('sentient-meat-hook') - 1));
      if (free('molten-perforator')) {
        const r = rate * roll(0.1) * 3, d = 3 * n('molten-perforator') * dmg;
        hit('molten-perforator', next('molten-perforator'), r, d, 0.7, pc, target);
        add('burn', target, r * d * burn);
      }
      if (free('charged-perforator')) hit('charged-perforator', next('charged-perforator'), rate * roll(0.1), 5 * n('charged-perforator') * dmg, 1, critFor('charged-perforator', stats.crit), target);
      if (free('runic-lens')) {
        const x = dmg / base;
        const r = rate * roll(Math.min(0.75, 0.03 + 0.03 * n('runic-lens') * x));
        out.lensRate += r;
        hit('runic-lens', next('runic-lens'), r * limits.lens, Math.min(75, 20 + (1 + 0.5 * n('runic-lens')) * x) * base, 0.5, pc, target);
      }
      if (free('electric-boomerang')) hit('electric-boomerang', next('electric-boomerang'), rate * roll(0.15) * 2, 1.2 * n('electric-boomerang') * base, 1, critFor('electric-boomerang', pc), target);
      if (free('sauteed-worms')) {
        const r = rate * roll(0.1);
        out.wormRate += r;
        const ticks = r * limits.worms * 50, d = n('sauteed-worms') * dmg;
        hit('sauteed-worms', next('sauteed-worms'), ticks, d, 0.5, critFor('sauteed-worms', pc), target);
        add('burn', target, ticks * d * burn);
      }
    }
  }
  return out;
}

/** Fraction of worm rolls that become worms: chance / (active + 1), 10 s life, 1 s cooldown, 8 at most. */
function wormLimit(rate) {
  if (rate <= 0) return 1;
  let active = (-1 + Math.sqrt(1 + 40 * rate)) / 2;
  const spawn = active / 10;
  active = Math.min(8, 10 * (spawn / (1 + spawn)));
  return active / 10 / rate;
}

// ---------------------------------------------------------------- simulate one skill

const HEALTH_STEPS = 100;

/** `warm` can pass the limits of a similar earlier run so the capped items settle faster. */
export function simulate(build, skillId = build.skill, warm = null) {
  const stats = computeStats(build);
  const skill = skillsFor(build).find(s => s.id === skillId);
  if (!skill) return null;
  const n = id => build.items[id] || 0;
  const cond = id => conditionValue(build, id);
  const { target } = build;
  const enemy = enemyById[target.enemy];
  const enemies = Math.max(1, target.count);
  // Turrets have their own body, so base-damage items scale from the turret's stat.
  const damage = skill.body ? stats.damageFor(skill.body.dmg + skill.body.dmgLvl * (build.level - 1)) : stats.damage;
  const env = { n, cond, enemies, stats: { ...stats, damage } };

  const p = { ...stats.opt };
  for (const o of skill.params || []) p[o.id] = optionValue(build, o);
  const heresy = {};
  for (const id of HERETIC_SET) heresy[id] = Math.max(n(id), build.survivor === 'heretic' ? 1 : 0);
  const { cycle, hits } = skill.calc({
    as: stats.attackSpeed, pc: stats.crit, cd: s => stats.cooldown(s, skill.slot), luck: ch => withLuck(ch, stats.luck),
    p, enemies, boss: !!enemy.boss, heresy,
  });

  const received = receivedMultipliers(build, stats);
  const avgCrit = pc => 1 + pc * (stats.critMult - 1);
  const icbm = n('pocket-i-c-b-m');
  const burn = 0.5 * (1 + 3 * n('ignition-tank'));

  const seeds = [], extra = new Map(), hitInfo = [];
  const extraAdd = (src, t, v) => { if (!extra.has(src)) extra.set(src, [0, 0, 0]); extra.get(src)[t] += v; };
  let slayer = 0, directBand = 0, directBandDamage = 0, primaryHit = 0, skillPercent = 0, skillHits = 0, skillProcHits = 0;

  for (const h of hits) {
    const pc = h.dot || h.crit === 'never' ? 0 : h.crit === 'always' || (h.electric && cond('energized')) ? 1 : stats.crit;
    const mult = h.mult * (h.missile && icbm ? 1 + 0.5 * (icbm - 1) : 1);
    const count = h.n * (h.missile && icbm ? 3 : 1);
    const dmg = mult * damage;
    const rate = count / cycle;
    const otherRate = (h.others ?? (h.aoe ? count * (enemies - 1) : 0)) / cycle;
    for (const [t, r] of [[0, rate], [1, otherRate]]) {
      if (r > 0) seeds.push({ src: 'skill', rate: r, dmg, proc: h.proc, pc, target: t });
      if (h.add) extraAdd('skill', t, r * h.add * damage * avgCrit(pc));
      if (h.ignite) extraAdd('burn', t, r * h.ignite * dmg * burn);
      if (h.hem) extraAdd('hemorrhage', t, r * pc * 20 * h.proc * damage);
      if (h.poison && stats.opt.toxin === 'blight') extraAdd('blight', t, r * 3.2 * h.proc * damage);
    }
    if (h.poison && stats.opt.toxin === 'poison') {
      const perSecond = Math.min(50 * damage, Math.max(damage, 0.01 * enemyHealth(target)));
      extra.set('poison', [perSecond * Math.min(1, (10 * h.proc + (count - 1) * 0.25) / cycle), 0, 0]);
    }
    if (h.slayer) slayer += rate * dmg * avgCrit(pc);
    if (h.proc > 0 && mult + (h.add || 0) >= 4 - 1e-9 && count > 0) { directBand += rate; directBandDamage = Math.max(directBandDamage, dmg * avgCrit(pc)); }
    if (!primaryHit && h.proc > 0) primaryHit = dmg;
    skillPercent += rate * mult;
    skillHits += rate;
    skillProcHits += rate * Math.min(1, h.proc);
    if (count + otherRate > 0) hitInfo.push({ label: h.label || 'Hit', mult, add: h.add || 0, n: count, others: otherRate * cycle, proc: h.proc, crit: h.crit, slayer: h.slayer, dot: h.dot, dmg, pc });
  }

  // Things that deal damage on their own while you fight
  const own = stats.crit;
  const elec = src => (cond('energized') && ELECTRIC.has(src) ? 1 : own);
  const ambient = (src, rate, mult, proc, pc = own, otherRate = 0) => {
    seeds.push({ src, rate, dmg: mult * stats.damage, proc, pc, target: 0 });
    if (otherRate) seeds.push({ src, rate: otherRate, dmg: mult * stats.damage, proc, pc, target: 1 });
  };
  if (n('shuriken') && skill.slot === 'primary') ambient('shuriken', (2 + n('shuriken')) / 10, 3 + n('shuriken'), 1);
  if (n('unstable-tesla-coil')) ambient('unstable-tesla-coil', 1, 2, 0.3, elec('unstable-tesla-coil'), Math.min(enemies - 1, 2 + 2 * (n('unstable-tesla-coil') - 1)));
  if (n('mired-urn') && cond('near')) ambient('mired-urn', 4, 0.25, 0, own, 4 * Math.min(enemies - 1, n('mired-urn') - 1));
  if (n('egocentrism')) ambient('egocentrism', Math.min(60, n('egocentrism')) / 3, 3.6, 1);
  if (n('little-disciple') && cond('sprinting')) ambient('little-disciple', (3 * stats.sprintSpeed) / 35, 3 * n('little-disciple'), 1, elec('little-disciple'));
  if (cond('storm')) ambient('frost-relic', 4, 3, 0.2, own, 4 * (enemies - 1));
  if (n('luminous-shot') && skill.slot === 'primary') {
    const secondary = skillsFor(build).find(s => s.slot === 'secondary');
    if (secondary) {
      const secCycle = secondary.calc({ as: stats.attackSpeed, pc: own, cd: s => stats.cooldown(s, 'secondary'), luck: ch => withLuck(ch, stats.luck), p: { ...stats.opt, ...Object.fromEntries((secondary.params || []).map(o => [o.id, optionValue(build, o)])) }, enemies, boss: !!enemy.boss, heresy }).cycle;
      seeds.push({ src: 'luminous-shot', mask: BIT['luminous-shot'], rate: 1 / secCycle, dmg: (1.75 + 0.5 * (n('luminous-shot') - 1)) * primaryHit, proc: 1, pc: elec('luminous-shot'), target: 0 });
    }
  }
  if (n('nightmare-demon') && skillProcHits > 0) {
    const haunt = 1 / (skillHits * withLuck(0.2 * (skillProcHits / skillHits), stats.luck));
    ambient('nightmare-demon', 1 / (haunt + 16 / skillPercent), 6 * n('nightmare-demon'), 1);
  }
  if (n('vile-censer') && skillProcHits > 0) {
    // Stun chance is 25% x missing health, hyperbolic; averaged over the fight it is about 10%.
    const missing = { full: 0, fight: 0.105, low: 0.158 }[target.health];
    const r = skillHits * withLuck(missing * (skillProcHits / skillHits), stats.luck);
    ambient('vile-censer', enemy.boss ? r : skillHits * (1 - Math.exp(-2 * r)), 1 + n('vile-censer'), 1);
  }

  // Lens and worms are capped by how many can exist at once, which feeds back into the chain.
  const limits = { lens: 1, worms: 1, ...warm };
  let run = propagate(seeds, env, limits);
  if (n('runic-lens') || n('sauteed-worms')) {
    for (let i = 0; i < 20; i++) {
      const lens = 1 / (1 + run.lensRate), worms = wormLimit(run.wormRate);
      const change = Math.abs(lens / limits.lens - 1) + Math.abs(worms / limits.worms - 1);
      if (change < 1e-3) break;
      limits.lens = lens; limits.worms = worms;
      run = propagate(seeds, env, limits);
    }
  }

  // Bands: triggered by a hit of 400%+ base damage, then on cooldown.
  const band = seconds => {
    const chain = run.bandRate > 0 ? 1 / (seconds + 1 / run.bandRate) : 0;
    const direct = directBand > 0 ? 1 / (Math.max(1, Math.ceil(seconds / cycle - 1e-9)) * cycle) : 0;
    return direct >= chain ? { rate: direct, dmg: directBandDamage } : { rate: chain, dmg: run.bandDamage / run.bandRate };
  };
  if (directBand > 0 || run.bandRate > 0) {
    const ten = n('kjaros-band') || n('runalds-band') ? band(10) : null;
    if (n('kjaros-band')) extraAdd('kjaros-band', 0, ten.rate * 3 * n('kjaros-band') * ten.dmg);
    if (n('runalds-band')) extraAdd('runalds-band', 0, ten.rate * 2.5 * n('runalds-band') * ten.dmg);
    if (n('singularity-band')) { const b = band(20); extraAdd('singularity-band', 0, b.rate * n('singularity-band') * b.dmg); }
  }

  const sources = new Map(run.sources);
  for (const [k, v] of extra) {
    const s = sources.get(k) || [0, 0, 0];
    sources.set(k, [s[0] + v[0], s[1] + v[1], 0]);
  }

  return { ...finish({ build, stats, skill, enemy, enemies, cycle, sources, slayer, received, run, hitInfo, damage, n }), stats, limits };
}

/** Apply what the target does to incoming damage, integrated over its health bar. */
function finish(r) {
  const { build, skill, enemy, enemies, cycle, sources, slayer, received, run, hitInfo, stats, damage, n } = r;
  const { target } = build;
  const hp = enemyHealth(target);
  const flatMult = received.list.reduce((m, x) => m * x.value, 1);
  const crowbar = 1 + 0.75 * n('crowbar');
  const guillotine = target.elite !== 'none' && n('old-guillotine') ? 1 - 1 / (1 + 0.13 * n('old-guillotine')) : 0;
  let raw = 0, rawOthers = 0;
  for (const [m, o] of sources.values()) { raw += m; rawOthers += o; }

  // Health fractions to average over, and the crowbar / slayer factor at each.
  const steps = target.health === 'full' ? [1] : target.health === 'low' ? [0.25]
    : Array.from({ length: HEALTH_STEPS }, (_, i) => 1 - (i + 0.5) / HEALTH_STEPS).filter(h => h > guillotine);
  const bar = h => (h > 0.9 ? crowbar : 1);
  let time = 0, barTime = 0, slayTime = 0;
  for (const h of steps) {
    const slay = slayer * (2 - 2 * h);           // extra damage on top of the normal hit
    const dt = raw > 0 ? 1 / (bar(h) * (raw + slay)) : 0;
    time += dt; barTime += dt * bar(h); slayTime += dt * bar(h) * (2 - 2 * h);
  }
  const barAvg = time ? barTime / time : 1;
  const slayAvg = time ? slayTime / time : 0;
  const base = raw * barAvg + slayer * slayAvg;

  // Armor, with Symbiotic Scorpion shredding it as the fight goes on.
  let armor = received.armor;
  const healthShare = target.health === 'fight' ? steps.length / HEALTH_STEPS : 1;
  if (run.shred && target.health !== 'full') {
    for (let i = 0; i < 12; i++) {
      const ttk = (hp * healthShare) / Math.max(1e-9, base * flatMult * armorMultiplier(armor));
      const shredded = received.armor - (run.shred * ttk) / 2;
      armor = (armor + shredded) / 2;
    }
  }
  const mult = flatMult * armorMultiplier(armor);
  let dps = base * mult;

  const list = [...sources].map(([id, [m, o]]) => ({ id, dps: (m * barAvg + (id === 'skill' ? slayer * slayAvg : 0)) * mult, others: o * barAvg * mult }));

  // One burst on the first hit
  const pool = hp * healthShare;
  let ttk = dps > 0 ? pool / dps : Infinity;
  if (n('voidsent-flame') && target.health !== 'low' && dps > 0) {
    const burst = (2.6 + 1.56 * (n('voidsent-flame') - 1)) * stats.damage * (1 + stats.crit * (stats.critMult - 1)) * crowbar * mult;
    ttk = Math.max(0, pool - burst) / dps;
    const share = Math.min(burst, pool) / Math.max(ttk, cycle);
    list.push({ id: 'voidsent-flame', dps: share, others: 0 });
    dps += share;
  }
  if (run.seer > 0 && !enemy.boss && Number.isFinite(ttk) && ttk > 0) {
    const t = -Math.expm1(-run.seer * ttk) / run.seer;
    const gained = Math.max(0, pool / t - pool / ttk);
    list.push({ id: 'lost-seers-lenses', dps: gained, others: 0 });
    dps += gained; ttk = t;
  }
  list.sort((a, b) => b.dps + b.others - (a.dps + a.others));

  // What the damage numbers on screen would read
  const h0 = target.health === 'low' ? 0.25 : 1;
  const shown = flatMult * armorMultiplier(received.armor) * bar(h0);
  const hitsOut = hitInfo.map(h => {
    const slay = h.slayer ? 3 - 2 * h0 : 1;
    const normal = (h.dmg + h.add * damage) * shown * slay;
    return { ...h, normal: h.crit === 'always' ? null : normal, critical: h.crit === 'never' || h.dot ? null : normal * stats.critMult };
  });

  const others = list.reduce((s, x) => s + x.others, 0);
  return {
    skill, cycle, dps, groupDps: dps + others, enemies, perUse: dps * cycle, ttk, hp, sources: list, hits: hitsOut,
    multipliers: [...received.list, ...(crowbar > 1 && barAvg > 1.0001 ? [{ label: target.health === 'fight' ? 'Crowbar (averaged)' : 'Crowbar', value: barAvg }] : []), ...(Math.abs(armor) > 0.05 ? [{ label: `Target armor ${Math.round(armor)}`, value: armorMultiplier(armor) }] : [])],
    armor, skillShare: raw ? sources.get('skill')?.[0] / raw : 0,
  };
}

// ---------------------------------------------------------------- on-kill damage

export function onKill(build, stats = computeStats(build)) {
  const n = id => build.items[id] || 0, d = stats.damage, out = [];
  const crit = 1 + stats.crit * (stats.critMult - 1);
  if (n('gasoline')) out.push({ id: 'gasoline', damage: d * (1.5 * crit + (1.5 + 0.75 * (n('gasoline') - 1)) * (1 + 3 * n('ignition-tank'))), note: `within ${12 + 4 * (n('gasoline') - 1)} m` });
  if (n('will-o-the-wisp')) out.push({ id: 'will-o-the-wisp', damage: d * (3.5 + 2.8 * (n('will-o-the-wisp') - 1)) * crit, note: `within ${+(12 + 2.4 * (n('will-o-the-wisp') - 1)).toFixed(1)} m` });
  if (n('ceremonial-dagger')) out.push({ id: 'ceremonial-dagger', damage: d * 4.5 * n('ceremonial-dagger') * crit, note: 'across 3 daggers' });
  if (n('resonance-disc')) out.push({ id: 'resonance-disc', damage: d * 40 * n('resonance-disc') * crit, note: 'every 4 kills' });
  if (n('shatterspleen')) out.push({ id: 'shatterspleen', damage: d * 4 * n('shatterspleen') * crit + 0.15 * n('shatterspleen') * enemyHealth(build.target), note: 'if the target was bleeding' });
  return out;
}

// ---------------------------------------------------------------- advice

const metric = (build, r) => (build.target.count > 1 ? r.groupDps : r.dps);

/** DPS gained by picking up one more of each modelled item, best first. */
export function rankItems(build, filter = () => true) {
  const now = simulate(build);
  if (!now) return [];
  const before = metric(build, now);
  const out = [];
  for (const item of ITEMS) {
    if (!isModelled(item.id) || !filter(item)) continue;
    const items = changeItem(build.items, item.id, 1);
    // Heresy items swap the skill being measured, so there is nothing to compare.
    if (HERETIC_SET.includes(item.id)) continue;
    // Replacing something you hold is a trade, not a pickup.
    const converts = Object.keys(build.items).some(id => itemById[id]?.voidId === item.id);
    const after = simulate({ ...build, items }, build.skill, now.limits);
    if (!after) continue;
    const gain = metric(build, after) / before - 1;
    out.push({ id: item.id, gain, converts });
  }
  return out.sort((a, b) => b.gain - a.gain);
}

/** DPS at 0..max stacks of one item, everything else unchanged. */
export function stackCurve(build, id, max = 20) {
  const items = { ...build.items };
  const v = itemById[id]?.voidId;
  if (v) delete items[v];
  let warm = null;
  return Array.from({ length: max + 1 }, (_, k) => {
    const next = { ...items };
    if (k) next[id] = k; else delete next[id];
    const b = { ...build, items: next };
    const r = simulate(b, b.skill, warm);
    warm = r?.limits;
    return r ? metric(b, r) : 0;
  });
}
