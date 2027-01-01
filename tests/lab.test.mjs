import test from 'node:test';
import assert from 'node:assert/strict';
import { newBuild, simulate, itemById, skillsFor } from '../js/engine.js';
import { SURVIVORS, ITEMS, ENEMIES } from '../js/data/catalog.js';
import * as lab from '../tools/lab.js';

const build = (extra = {}) => ({ ...newBuild('commando'), ...extra });
const call = (name, ...args) => JSON.parse(lab[name](JSON.stringify(args[0]), ...args.slice(1)));

test('auto-build only takes allowed tiers, always improves, and matches the engine', () => {
  let b = build(), last = simulate(b).dps;
  for (let i = 0; i < 12; i++) {
    const p = call('pick', b, 'common,uncommon');
    assert.ok(['common', 'uncommon'].includes(itemById[p.id].rarity));
    assert.ok(p.dps > last);
    assert.ok(Math.abs(simulate(p.build).dps / p.dps - 1) < 1e-9);
    ({ build: b, dps: last } = p);
  }
  assert.equal(Object.values(b.items).reduce((x, y) => x + y), 12);
  assert.equal(call('pick', b, 'nothing'), null);
});

test('auto-build copes with a skill that came from an item it no longer holds', () => {
  assert.ok(call('pick', build({ skill: 'hungering-gaze' }), 'common').dps > 0);
});

test('every survivor gets a best skill', () => {
  const b = build({ items: { crowbar: 3, ukulele: 2 }, options: { junk: 4 } });
  for (const s of SURVIVORS) {
    const r = call('survivorBest', b, s.id);
    assert.ok(r.dps > 0 && r.skillName && r.icon.startsWith('skills/'), s.id);
  }
});

test('item worth is what removing it costs', () => {
  const b = build({ items: { crowbar: 2, 'soldiers-syringe': 5, medkit: 3, purity: 1, 'atg-missile-mk-1': 1 } });
  const list = Object.fromEntries(call('worth', b).map(x => [x.id, x])), now = simulate(b).dps;
  assert.equal(list.medkit.one, 0);
  const less = simulate({ ...b, items: { ...b.items, 'soldiers-syringe': 4 } }).dps;
  assert.ok(Math.abs(list['soldiers-syringe'].one - (1 - less / now)) < 1e-9);
  assert.ok(list['soldiers-syringe'].all > list['soldiers-syringe'].one);
  assert.ok(list.purity.one < 0, 'bad luck costs an ATG build damage');
});

test('bosses and levels give sensible kill times', () => {
  const b = build({ items: { crowbar: 2 } });
  const bosses = call('bossTimes', b);
  assert.ok(bosses.length > 20 && bosses.every(x => x.ttk > 0));
  assert.ok(Math.abs(bosses.find(x => x.id === 'stone-titan').ttk - simulate(b).ttk) < 1e-9);
  const times = call('killTimes', b, JSON.stringify([1, 10, 50, 99]));
  assert.ok(times.every((t, i) => !i || t > times[i - 1]));
});

test('made-up runs follow the chest odds', () => {
  const count = { common: 0, uncommon: 0, legendary: 0, boss: 0 };
  const run = JSON.parse(lab.loot(7, 4000, 10));
  assert.equal(run.found.length, 44000);
  for (const id of run.found) count[itemById[id].rarity]++;
  const chests = 40000;
  const n = r => Object.values(itemById).filter(i => i.rarity === r).length;
  const total = n('common') * 0.792 + n('uncommon') * 0.198 + n('legendary') * 0.0099;
  assert.ok(Math.abs(count.common / chests - (n('common') * 0.792) / total) < 0.01);
  assert.ok(Math.abs(count.legendary / chests - (n('legendary') * 0.0099) / total) < 0.003);
  assert.ok(Math.abs(count.boss / 4000 - 0.15) < 0.02);

  assert.deepEqual(JSON.parse(lab.loot(7, 3, 5)), JSON.parse(lab.loot(7, 3, 5)));
});

test('elites and what-if charts agree with the engine', () => {
  const b = build({ items: { ukulele: 2, 'brilliant-behemoth': 1 } });
  const elites = call('eliteTimes', b);
  assert.ok(Math.abs(elites.find(x => x.id === 'none').ttk - simulate(b).ttk) < 1e-9);
  assert.ok(elites.find(x => x.id === 'tier2').ttk > 10 * elites.find(x => x.id === 'none').ttk);
  for (const [axis, size] of [['level', 99], ['count', 30]]) {
    const points = call('whatIf', b, axis);
    assert.equal(points.length, size);
    assert.ok(points.every((p, i) => !i || p.dps >= points[i - 1].dps * 0.999999), axis);
  }
});

test('the printer swaps a whole tier and keeps everything else', () => {
  const b = build({ items: { crowbar: 2, medkit: 3, ukulele: 1 } });
  const r = call('printer', b, 'common');
  assert.equal(r.count, 5);
  for (const o of r.options) assert.deepEqual(o.build.items, { ukulele: 1, [o.id]: 5 });
  assert.ok(r.options[0].dps > r.now);
  assert.deepEqual(call('printer', b, 'legendary').options, []);
});

test('tips are true', () => {
  const text = extra => call('tips', build(extra)).map(x => x.text).join(' ');
  assert.match(text({ items: { 'lens-makers-glasses': 12 } }), /lose 2 pairs/);
  assert.match(text({ items: { 'kjaros-band': 1 } }), /Kjaro's Band never goes off/);
  assert.match(text({ items: { 'old-guillotine': 1 } }), /only helps against elites/);
  assert.doesNotMatch(text({ items: { 'armor-piercing-rounds': 1 } }), /only helps against bosses/);
  assert.match(text({ skill: 'phase-round' }), /Double Tap would do/);
  assert.match(text({ items: { ukulele: 1 } }), /second enemy/);
});

test('drafts are fair, repeatable and beatable only by good picks', () => {
  for (let seed = 1; seed < 40; seed++) {
    const d = JSON.parse(lab.draft(seed, 10));
    assert.deepEqual(d, JSON.parse(lab.draft(seed, 10)));
    assert.ok(d.offers.every(o => new Set(o).size === 3));
    assert.ok(d.offers[4].every(id => itemById[id].rarity === 'legendary'));
    const rival = JSON.parse(lab.draftRival(JSON.stringify(d.build), JSON.stringify(d.offers)));
    assert.equal(rival.picks.length, 10);
    assert.ok(rival.dps > simulate(d.build).dps);
  }
});

test('starter builds use real items and skills', () => {
  for (const s of lab.STARTERS) {
    assert.ok(skillsFor({ survivor: s.survivor, items: {} }).some(x => x.id === s.skill), s.name);
    for (const id of Object.keys(s.items)) assert.ok(itemById[id], `${s.name}: ${id}`);
  }
  assert.ok(JSON.parse(lab.starters()).every(s => s.dps > 1000));
});

test('toughness follows the wiki formulas', () => {
  const tough = (extra, o = {}) => call('toughness', build({ level: 1, target: { enemy: 'beetle', level: 1 }, ...extra }), JSON.stringify({ rested: false, sprinting: false, strength: 1, ...o }));
  const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-6, `${a} is not ${b}`);
  const bare = tough({});
  near(bare.health, 110); near(bare.hit, 12); near(bare.hits, 10); near(bare.regen, 1);
  near(tough({ level: 11 }).health, 110 + 330);
  near(tough({ items: { 'bison-steak': 2, pearl: 1 } }).health, 160 * 1.1);
  near(tough({ items: { 'shaped-glass': 2 } }).health, 27.5);
  const t = tough({ items: { transcendence: 1, 'personal-shield-generator': 1 } });
  near(t.health, 1); near(t.shield, 110 * 1.58);
  near(tough({ items: { 'tougher-times': 2 } }).block, 0.3 / 1.3);
  near(tough({ items: { 'repulsion-armor-plate': 9 } }).taken, 1);
  near(tough({ items: { 'oddly-shaped-opal': 1 } }, { rested: true }).taken, 6);
  near(tough({ items: { 'oddly-shaped-opal': 1 } }).taken, 12);
  near(tough({ items: { 'rose-buckler': 1 } }, { sprinting: true }).armor, 30);
  near(tough({ items: { 'quick-fix': 1, 'bison-steak': 2 } }).health, 110 + 75);
  near(tough({ items: { 'titanic-knurl': 1 } }).regen, 2.6);
  for (const s of SURVIVORS) { const x = tough({ survivor: s.id, level: 20, items: { transcendence: 2, 'shaped-glass': 1 } }); assert.ok(x.hits >= 1 && Number.isFinite(x.hits), s.id); }
  assert.ok(bare.better.length > 5 && bare.better.every((x, i, all) => itemById[x.id] && (!i || all[i - 1].gain >= x.gain)));
});

test('the books cover everyone', () => {
  const enemies = JSON.parse(lab.enemyBook(11, 'tier1'));
  assert.equal(enemies.length, ENEMIES.length);
  assert.ok(enemies.every(e => e.health > 0 && e.damage > 0));
  const beetle = enemies.find(e => e.id === 'beetle'), raw = ENEMIES.find(e => e.id === 'beetle');
  assert.equal(beetle.health, (raw.hp + raw.hpLvl * 10) * 4);
  assert.ok(Math.abs(beetle.damage - 36) < 1e-9);
  assert.equal(JSON.parse(lab.survivorBook(1)).find(s => s.id === 'commando').health, 110);
});

test('chests match their odds', () => {
  const odds = (counts, item = '') => JSON.parse(lab.chestOdds(JSON.stringify(counts), item));
  assert.equal(odds({ legendary: 2 }).legendary, 2);
  assert.equal(odds({ legendary: 1 }).anyLegendary, 1);
  assert.equal(odds({ small: 0, large: 0 }).anyLegendary, 0);
  const one = odds({ small: 1 }, 'crowbar');
  assert.ok(Math.abs(one.common + one.uncommon + one.legendary - 1) < 1e-9);
  const runs = 30000;
  for (const kind of ['small', 'large', 'legendary']) {
    const seen = { common: 0, uncommon: 0, legendary: 0 };
    for (let i = 0; i < runs; i++) seen[itemById[lab.openChest(Math.imul(i, 7919), kind)].rarity]++;
    for (const r of Object.keys(seen)) assert.ok(Math.abs(seen[r] / runs - odds({ [kind]: 1 })[r]) < 0.012, `${kind} ${r}`);
  }
});

test('item lists can be read back', () => {
  const read = text => JSON.parse(lab.readList(text, JSON.stringify(build({ items: { medkit: 9 } }))));
  assert.deepEqual(read('3x Crowbar, 57 Leaf Clover\n2 ukulele; Sticky Bomb x4, Gasoline (2)').build.items, { crowbar: 3, '57-leaf-clover': 1, ukulele: 2, 'sticky-bomb': 4, gasoline: 2 });
  assert.equal(read('2x 57 Leaf Clover').build.items['57-leaf-clover'], 2);
  assert.equal(read('Loader, Crowbar, nonsense').build.survivor, 'loader');
  assert.equal(read('Loader, Crowbar, nonsense').unknown, 1);
  assert.equal(read('hello there'), null);
  for (const i of ITEMS) assert.deepEqual(read(`5x ${i.name}`).build.items, { [i.id]: 5 }, i.name);
});
