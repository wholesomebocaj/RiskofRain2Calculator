// Hand-worked checks of the engine against formulas documented on riskofrain2.wiki.gg.
import test from 'node:test';
import assert from 'node:assert/strict';
import * as E from '../js/engine.js';
import { SURVIVORS, ITEMS, ENEMIES } from '../js/data/catalog.js';
import { EFFECTS, CONDITIONS } from '../js/data/effects.js';
import { EQUIPMENT_SKILLS } from '../js/data/skills.js';

const near = (a, b, tol = 1e-6, msg) => assert.ok(Math.abs(a - b) <= tol * Math.max(1, Math.abs(b)), `${msg || ''} got ${a}, want ${b}`);

/** Level 1 build against an armorless non-boss, health mode 'full', no crits unless asked. */
function build(survivor, skill, items = {}, extra = {}) {
  const b = E.newBuild(survivor);
  return { ...b, level: 1, skill, items, ...extra, target: { enemy: 'stone-golem', level: 1, elite: 'none', count: 1, health: 'full', ...extra.target } };
}
const src = (r, id) => r.sources.find(s => s.id === id) || { dps: 0, others: 0 };
const CRIT = 1.01; // 1% base crit chance x2 damage

test('armor formula', () => {
  near(E.armorMultiplier(0), 1);
  near(E.armorMultiplier(100), 0.5);
  near(E.armorMultiplier(20), 100 / 120);
  near(E.armorMultiplier(-60), 1.375);
  near(E.armorMultiplier(-20), 2 - 100 / 120);
});

test('luck: one clover turns 10% into 19%, one purity into 1%', () => {
  near(E.withLuck(0.1, 1), 0.19);
  near(E.withLuck(0.1, -1), 0.01);
  near(E.withLuck(0.1, 0), 0.1);
  near(E.withLuck(3, 0), 1);
});

test('Commando Double Tap: 12 damage, 6 shots per second', () => {
  const r = E.simulate(build('commando', 'double-tap'));
  near(r.dps, 72 * CRIT);
  near(r.hits[0].normal, 12);
  near(r.hits[0].critical, 24);
});

test('level scaling', () => {
  near(E.computeStats({ ...build('commando', 'double-tap'), level: 21 }).damage, 12 + 2.4 * 20);
  near(E.enemyHealth({ enemy: 'stone-titan', level: 11, elite: 'tier1' }), (2100 + 630 * 10) * 4);
});

test('wiki example: Phase Round 36 -> AtG 108 -> Sticky Bomb 194.4', () => {
  const items = { 'atg-missile-mk-1': 1, 'sticky-bomb': 1 };
  const r = E.simulate(build('commando', 'phase-round', items));
  near(src(r, 'atg-missile-mk-1').dps, (0.1 * 108 * CRIT) / 3);
  near(src(r, 'sticky-bomb').dps, ((0.05 * 36 * 1.8 + 0.1 * 0.05 * 194.4) * CRIT) / 3);
});

test('proc coefficient scales chance, not TOTAL damage', () => {
  // Phase Blast: 8 hits of 200% at proc coefficient 0.5
  const r = E.simulate(build('commando', 'phase-blast', { 'atg-missile-mk-1': 2 }));
  near(src(r, 'atg-missile-mk-1').dps, (8 * 0.05 * 6 * 24 * CRIT) / 3);
});

test('an item cannot appear twice in one proc chain', () => {
  const r = E.simulate(build('commando', 'phase-round', { 'charged-perforator': 1, 'atg-missile-mk-1': 1 }));
  // atg: direct 10% of 108, plus 10% of 10% of (180 x 3) from the perforator strike
  near(src(r, 'atg-missile-mk-1').dps, ((0.1 * 108 + 0.01 * 540) * CRIT) / 3);
  near(src(r, 'charged-perforator').dps, ((0.1 * 180 + 0.01 * 540) * CRIT) / 3);
});

test('crit chance, Laser Scope and Railgunner conversion', () => {
  const s = E.computeStats(build('commando', 'double-tap', { 'lens-makers-glasses': 9, 'laser-scope': 1 }));
  near(s.critChance, 0.91); near(s.critMult, 3);
  const rg = E.computeStats(build('railgunner', 'm99', { 'lens-makers-glasses': 5 }));
  near(rg.crit, 0); near(rg.critMult, 2.51);
});

test('attack speed is additive', () => {
  const s = E.computeStats(build('commando', 'double-tap', { 'soldiers-syringe': 4, mocha: 2, 'war-horn': 1 }));
  near(s.attackSpeed, 1 + 0.6 + 0.15 + 0.7);
});

test('cooldowns: Alien Head, Purity and the half second floor', () => {
  const s = E.computeStats(build('loader', 'thunderslam', { 'alien-head': 2, purity: 1 }));
  near(s.cooldown(8, 'special'), 8 * 0.5625 - 2);
  near(s.cooldown(3, 'secondary'), 0.5);
  near(E.computeStats(build('loader', 'thunderslam', { 'fuel-cell': 1, 'gesture-of-the-drowned': 2 })).cooldown(100, 'equipment'), 100 * 0.85 * 0.5 * 0.85);
});

test('Crowbar at full health, and averaged over a fight', () => {
  const items = { crowbar: 2 };
  near(E.simulate(build('commando', 'double-tap', items)).dps, 72 * CRIT * 2.5);
  // Fight: first 10% of the bar goes 2.5x as fast. Time = 0.1/2.5 + 0.9
  near(E.simulate(build('commando', 'double-tap', items, { target: { health: 'fight' } })).dps, (72 * CRIT) / 0.94);
  near(E.simulate(build('commando', 'double-tap', items, { target: { health: 'low' } })).dps, 72 * CRIT);
});

test('conditional multipliers do not feed into TOTAL damage twice', () => {
  const plain = E.simulate(build('commando', 'phase-round', { 'atg-missile-mk-1': 1 }));
  const fc = E.simulate(build('commando', 'phase-round', { 'atg-missile-mk-1': 1, 'focus-crystal': 3 }));
  near(fc.dps / plain.dps, 1.6);
});

test('Shaped Glass doubles, Armor-Piercing only hits bosses', () => {
  near(E.computeStats(build('commando', 'double-tap', { 'shaped-glass': 3 })).damage, 96);
  const items = { 'armor-piercing-rounds': 5 };
  near(E.simulate(build('commando', 'double-tap', items)).dps, 72 * CRIT);
  near(E.simulate(build('commando', 'double-tap', items, { target: { enemy: 'stone-titan' } })).dps, (72 * CRIT * 2) / 1.2);
});

test('bleed and collapse use base damage', () => {
  const r = E.simulate(build('commando', 'phase-round', { 'tri-tip-dagger': 10, needletick: 10 }));
  near(src(r, 'bleed').dps, (2.4 * 12) / 3);
  near(src(r, 'needletick').dps, (4 * 12) / 3);
});

test('bands need a 400% hit and wait for their cooldown', () => {
  assert.equal(src(E.simulate(build('commando', 'phase-round', { 'kjaros-band': 1 })), 'kjaros-band').dps, 0);
  // Thunderslam: 2000% every 8 s, so the 10 s band goes off every second slam
  const r = E.simulate(build('loader', 'thunderslam', { 'kjaros-band': 2, 'runalds-band': 1 }));
  near(src(r, 'kjaros-band').dps, (240 * CRIT * 6) / 16);
  near(src(r, 'runalds-band').dps, (240 * CRIT * 2.5) / 16);
});

test('Ukulele only hurts other enemies', () => {
  const alone = E.simulate(build('commando', 'phase-round', { ukulele: 1 }));
  near(alone.dps, 12 * CRIT);
  const pack = E.simulate(build('commando', 'double-tap', { ukulele: 1 }, { target: { count: 10 } }));
  near(src(pack, 'ukulele').others, 6 * 0.25 * 3 * 0.8 * 12 * CRIT);
});

test('Behemoth hits everyone near the target', () => {
  const r = E.simulate(build('commando', 'double-tap', { 'brilliant-behemoth': 1 }, { target: { count: 3 } }));
  near(src(r, 'brilliant-behemoth').dps, 72 * 0.6 * CRIT);
  near(src(r, 'brilliant-behemoth').others, 2 * 72 * 0.6 * CRIT);
});

test('Polylute: 25% chance for 3 x 60%', () => {
  const r = E.simulate(build('commando', 'phase-round', { polylute: 1 }));
  near(src(r, 'polylute').dps, (0.25 * 3 * 0.6 * 36 * CRIT) / 3);
});

test('Plasma Shrimp needs a shield; ICBM triples missiles', () => {
  const on = E.simulate(build('commando', 'phase-round', { 'plasma-shrimp': 1, 'pocket-i-c-b-m': 2 }));
  near(src(on, 'plasma-shrimp').dps, (3 * 0.4 * 1.5 * 36 * CRIT) / 3);
  const off = E.simulate(build('commando', 'phase-round', { 'plasma-shrimp': 1 }, { conditions: { shield: false } }));
  assert.equal(src(off, 'plasma-shrimp').dps, 0);
});

test('Lights Out deals up to 3x to dying targets', () => {
  const low = E.simulate(build('bandit', 'lights-out', {}, { target: { health: 'low' } }));
  near(low.dps, (6 * 12 * CRIT * 2.5) / 4);
});

test('Runic Lens alone, one meteor at a time', () => {
  // Thunderslam 2000%: chance 3% + 3% x 20 = 63%, damage 2000% + 150% x 20 = 5000%
  const r = E.simulate(build('loader', 'thunderslam', { 'runic-lens': 1 }));
  const rate = 0.63 / 8;
  near(src(r, 'runic-lens').dps, (rate / (1 + rate)) * 50 * 12 * CRIT, 2e-3);
});

test('void items convert their counterparts both ways', () => {
  assert.deepEqual(E.changeItem({ ukulele: 3 }, 'polylute', 1), { polylute: 4 });
  assert.deepEqual(E.changeItem({ polylute: 1 }, 'ukulele', 1), { polylute: 2 });
  assert.deepEqual(E.changeItem({ ukulele: 1 }, 'ukulele', -1), {});
});

test('heresy items replace their slot; Heretic has all of them', () => {
  const ids = E.skillsFor(build('commando', 'x', { 'visions-of-heresy': 1 })).map(s => s.id);
  assert.ok(ids.includes('hungering-gaze') && !ids.includes('double-tap'));
  assert.equal(E.skillsFor(build('heretic', 'x')).length, 3);
});

test('Lost Seer never triggers on bosses and speeds up other kills', () => {
  const items = { 'lost-seers-lenses': 10 };
  const boss = E.simulate(build('commando', 'double-tap', items, { target: { enemy: 'stone-titan' } }));
  near(boss.dps, (72 * CRIT) / 1.2);
  const mob = E.simulate(build('commando', 'double-tap', items));
  assert.ok(mob.ttk < 480 / (72 * CRIT));
});

test('a vanishing Lost Seer chance stays finite', () => {
  const r = E.simulate(build('chef', 'dice', { 'lost-seers-lenses': 4, purity: 9 }));
  const without = E.simulate(build('chef', 'dice', { purity: 9 }));
  near(r.dps, without.dps, 1e-6);
});

test('data is consistent', () => {
  const ids = new Set(ITEMS.map(i => i.id));
  assert.equal(ids.size, ITEMS.length);
  for (const id of Object.keys(EFFECTS)) assert.ok(ids.has(id), `effect for unknown item ${id}`);
  for (const i of ITEMS) if (i.voidId) assert.ok(ids.has(i.voidId), i.voidId);
  for (const list of [SURVIVORS, ENEMIES, CONDITIONS, EQUIPMENT_SKILLS]) assert.equal(new Set(list.map(x => x.id)).size, list.length);
});

test('every survivor, skill and equipment gives finite results with every item', () => {
  const all = Object.fromEntries(Object.keys(EFFECTS).filter(id => !id.includes('heresy')).map(id => [id, 1]));
  for (const s of SURVIVORS) {
    for (const items of [{}, E.corrupt(all)]) {
      const b = { ...build(s.id, 'x', items), equipment: 'sawmerang' };
      for (const k of E.skillsFor(b)) {
        const r = E.simulate(b, k.id);
        assert.ok(Number.isFinite(r.dps) && r.dps > 0 && r.cycle > 0, `${s.id} ${k.id} ${r.dps}`);
        near(r.sources.reduce((t, x) => t + x.dps, 0), r.dps, 1e-6, `${s.id} ${k.id} breakdown`);
        for (const h of r.hits) assert.ok(!(h.normal === null && h.critical === null), `${k.id} shows nothing`);
      }
    }
  }
});

test('no modelled item lowers DPS except the ones that should', () => {
  const lowers = new Set(['light-flux-pauldron']);
  for (const [sv, sk] of [['commando', 'double-tap'], ['loader', 'thunderslam'], ['railgunner', 'm99']]) {
    const b = build(sv, sk, { 'atg-missile-mk-1': 1 }, { target: { count: 2, health: 'fight' } });
    for (const { id, gain } of E.rankItems(b)) if (!lowers.has(id) && id !== 'purity') assert.ok(gain > -1e-6, `${sv}: ${id} ${gain}`);
  }
});
