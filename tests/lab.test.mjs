import test from 'node:test';
import assert from 'node:assert/strict';
import { newBuild, simulate, itemById } from '../js/engine.js';
import { SURVIVORS } from '../js/data/catalog.js';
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
