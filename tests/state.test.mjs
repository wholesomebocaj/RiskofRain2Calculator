import test from 'node:test';
import assert from 'node:assert/strict';
import { encodeBuild, decodeBuild, normalise, fromLegacyLink, importLegacySaves, loadSaves } from '../js/state.js';

const storage = entries => {
  const s = { ...entries };
  Object.defineProperties(s, {
    getItem: { value: k => (Object.hasOwn(s, k) ? s[k] : null) },
    setItem: { value: (k, v) => { s[k] = String(v); } },
  });
  return s;
};

test('a build survives the trip through a link', () => {
  const b = normalise({
    survivor: 'loader', level: 14, skill: 'charged-gauntlet', items: { crowbar: 3, 'atg-missile-mk-1': 2 }, equipment: 'royal-capacitor',
    options: { velocity: 120 }, conditions: { near: false, fin: 1 }, target: { enemy: 'mithrix', level: 20, elite: 'none', count: 3, health: 'low' },
  });
  assert.deepEqual(decodeBuild('#' + encodeBuild(b)), b);
});

test('junk links fall back to something valid', () => {
  assert.equal(decodeBuild('#hello'), null);
  const b = decodeBuild('#s=nobody&l=-5&k=zzz&i=crowbar.NaN_fake.3_ukulele.99999_constructor.2&e=nope&t=x.y.z');
  assert.equal(b.survivor, 'commando'); assert.equal(b.level, 1); assert.equal(b.skill, 'double-tap');
  assert.deepEqual(b.items, { ukulele: 999 }); assert.equal(b.equipment, null); assert.equal(b.target.enemy, 'stone-titan');
});

test('old share links still open', () => {
  const b = fromLegacyLink('/survivors/mult.html', '?level=20&skill=autoNailgun&items=leafClover:2,atgMissile:3,willOWisp:1,royalCapacitor:1,unknown:4');
  assert.equal(b.survivor, 'mul-t'); assert.equal(b.level, 20); assert.equal(b.skill, 'auto-nailgun'); assert.equal(b.equipment, 'royal-capacitor');
  assert.deepEqual(b.items, { '57-leaf-clover': 2, 'atg-missile-mk-1': 3, 'will-o-the-wisp': 1 });
  assert.equal(fromLegacyLink('/survivors/voidFiend', '').survivor, 'void-fiend');
  assert.equal(fromLegacyLink('/other', ''), null);
});

test('every old item id maps to something', () => {
  const old = 'crowbar armorPiercing focusCrystal delicateWatch shapedGlass lensMakersGlasses harvestersScythe laserScope triTipDagger shatteringJustice chargedPerforator gasoline ukulele willOWisp stickyBomb soldiersSyringe predatoryInstincts atgMissile berzerkersPauldron brilliantBehemoth electricBoomerang frostRelic h3ad5tV2 happiestMask littleDisciple nkuhanasOpinion resonanceDisc runicLens sentientMeatHook unstableTeslaCoil wakeOfVultures warHorn warbanner brainstalks ceremonialDagger halcyonSeed miredUrn moltenPerforator networkedSuffering orphanedCore oldGuillotine shatterspleen singularityBand needletick lostSeersLenses plasmaShrimp polylute voidsentFlame essenceOfHeresy visionsOfHeresy leafClover deathMark glasses runaldsBand kjarosBand'.split(' ');
  for (const id of old) {
    const b = fromLegacyLink('/survivors/commando.html', `?items=${id}:1`);
    assert.equal(Object.keys(b.items).length, 1, id);
  }
});

test('builds saved on the old site are imported once', () => {
  const s = storage({ 'ror2-theme': 'void', 'ror2-loader-thunderslam-big slam': JSON.stringify({ level: '30', skill: 'thunderslam', items: { crowbar: { count: 4 } } }) });
  importLegacySaves(s);
  const [x, ...rest] = loadSaves(s);
  assert.equal(rest.length, 0); assert.equal(x.name, 'big slam'); assert.equal(x.build.level, 30); assert.deepEqual(x.build.items, { crowbar: 4 });
});
