// Turning builds into links and back, saving them, and reading links and saves from the old site.

import { newBuild, skillsFor, corrupt, survivorById, itemById, enemyById, eliteById, equipmentById, MAX_LEVEL, DEFAULT_TARGET } from './engine.js';

const clampInt = (v, lo, hi, fallback) => {
  const x = Math.round(Number(v));
  return Number.isFinite(x) ? Math.min(hi, Math.max(lo, x)) : fallback;
};
const HEALTH = ['fight', 'full', 'low'];

/** Make any object safe to calculate with. Links and saves can contain anything. */
export function normalise(raw = {}) {
  const survivor = Object.hasOwn(survivorById, raw.survivor) ? raw.survivor : 'commando';
  const b = newBuild(survivor);
  b.level = clampInt(raw.level, 1, MAX_LEVEL, b.level);
  for (const [id, n] of Object.entries(raw.items || {})) {
    const count = clampInt(n, 0, 999, 0);
    if (Object.hasOwn(itemById, id) && count) b.items[id] = count;
  }
  b.items = corrupt(b.items);
  if (Object.hasOwn(equipmentById, raw.equipment)) b.equipment = raw.equipment;
  const skills = skillsFor(b);
  b.skill = (skills.find(s => s.id === raw.skill) || skills[0]).id;
  const plain = o => Object.fromEntries(Object.entries(o || {}).filter(([k, v]) => /^[\w-]+$/.test(k) && ['string', 'number', 'boolean'].includes(typeof v)));
  b.options = plain(raw.options);
  b.conditions = plain(raw.conditions);
  const t = raw.target || {};
  b.target = {
    enemy: Object.hasOwn(enemyById, t.enemy) ? t.enemy : DEFAULT_TARGET.enemy,
    level: clampInt(t.level, 1, MAX_LEVEL, DEFAULT_TARGET.level),
    elite: Object.hasOwn(eliteById, t.elite) ? t.elite : DEFAULT_TARGET.elite,
    count: clampInt(t.count, 1, 30, DEFAULT_TARGET.count),
    health: HEALTH.includes(t.health) ? t.health : DEFAULT_TARGET.health,
  };
  return b;
}

// ---------------------------------------------------------------- links

const packValue = v => (v === true ? 'y' : v === false ? 'n' : String(v));
const unpackValue = v => (v === 'y' ? true : v === 'n' ? false : v !== '' && Number.isFinite(Number(v)) ? Number(v) : v);
const pack = o => Object.entries(o).map(([k, v]) => `${k}.${packValue(v)}`).join('_');
const unpack = s => Object.fromEntries((s || '').split('_').filter(Boolean).map(x => { const i = x.indexOf('.'); return [x.slice(0, i), unpackValue(x.slice(i + 1))]; }));

export function encodeBuild(b) {
  const q = new URLSearchParams({ s: b.survivor, l: b.level, k: b.skill });
  if (Object.keys(b.items).length) q.set('i', pack(b.items));
  if (b.equipment) q.set('e', b.equipment);
  q.set('t', [b.target.enemy, b.target.level, b.target.elite, b.target.count, b.target.health].join('.'));
  if (Object.keys(b.options).length) q.set('o', pack(b.options));
  if (Object.keys(b.conditions).length) q.set('c', pack(b.conditions));
  return q.toString();
}

export function decodeBuild(hash) {
  const q = new URLSearchParams(hash.replace(/^#/, ''));
  if (!q.has('s')) return null;
  const [enemy, level, elite, count, health] = (q.get('t') || '').split('.');
  return normalise({
    survivor: q.get('s'), level: q.get('l'), skill: q.get('k'), items: unpack(q.get('i')), equipment: q.get('e'),
    target: { enemy, level, elite, count, health }, options: unpack(q.get('o')), conditions: unpack(q.get('c')),
  });
}

// ---------------------------------------------------------------- the old site

const squash = s => String(s).toLowerCase().replace(/[^a-z0-9]/g, '');
const OLD_NAMES = {
  armorpiercing: 'armor-piercing-rounds', glasses: 'lens-makers-glasses', willowisp: 'will-o-the-wisp', atgmissile: 'atg-missile-mk-1',
  leafclover: '57-leaf-clover', runaldsband: 'runalds-band', kjarosband: 'kjaros-band',
  m99: 'm99', xqr: 'xqr-smart-round-system', tr12gaussturret: 'tr12-gauss-auto-turret', orbitalprobe: 'orbital-probe', mult: 'mul-t',
};
const matchOld = (old, ids) => ids.find(id => id === OLD_NAMES[squash(old)]) || ids.find(id => squash(id) === squash(old));

/** Build from the old site's {level, skill, items} data. */
export function fromLegacy(survivorId, { level, skill, items = {} }) {
  const survivor = matchOld(survivorId, Object.keys(survivorById));
  if (!survivor) return null;
  const out = {}; let equipment = null;
  for (const [old, count] of Object.entries(items)) {
    const id = matchOld(old, Object.keys(itemById));
    if (id) out[id] = count;
    else equipment = matchOld(old, Object.keys(equipmentById)) || equipment;
  }
  return normalise({ survivor, level: level || 20, items: out, equipment, skill: skill && matchOld(skill, skillsFor({ survivor, items: out }).map(s => s.id)) });
}

/** Old links looked like /survivors/loader.html?level=20&skill=thunderslam&items=crowbar:2,ukulele:1 */
export function fromLegacyLink(path, search, storage) {
  const page = /survivors\/([\w-]+?)(?:\.html)?\/?$/.exec(path)?.[1];
  if (!page) return null;
  const q = new URLSearchParams(search);
  const key = q.get('load');
  if (key && storage) {
    const saved = readLegacySave(key, storage);
    if (saved) return saved.build;
  }
  const items = Object.fromEntries((q.get('items') || '').split(',').filter(Boolean).map(p => p.split(':')));
  return fromLegacy(page, { level: q.get('level'), skill: q.get('skill'), items });
}

function readLegacySave(key, storage) {
  const m = /^ror2-([a-zA-Z]+)-([^-]*)-(.*)$/.exec(key);
  if (!m) return null;
  try {
    const d = JSON.parse(storage.getItem(key));
    const items = Object.fromEntries(Object.entries(d.items || {}).map(([id, v]) => [id, v?.count]));
    const build = fromLegacy(m[1], { ...d, items });
    return build && { name: m[3] || 'Old build', build };
  } catch { return null; }
}

// ---------------------------------------------------------------- saved builds

const SAVES = 'ror2calc-builds';

export function loadSaves(storage) {
  try {
    const list = JSON.parse(storage.getItem(SAVES)) || [];
    return Array.isArray(list) ? list.filter(x => x && typeof x.name === 'string').map(x => ({ name: x.name, build: normalise(x.build) })) : [];
  } catch { return []; }
}

export const storeSaves = (storage, list) => storage.setItem(SAVES, JSON.stringify(list));

/** Copy builds saved on the old site into the new list, once. The old entries are left alone. */
export function importLegacySaves(storage) {
  if (storage.getItem(SAVES)) return;
  const found = Object.keys(storage).map(k => readLegacySave(k, storage)).filter(Boolean);
  storeSaves(storage, found);
}
