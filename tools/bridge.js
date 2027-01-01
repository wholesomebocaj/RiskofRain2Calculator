// The iOS app talks to the engine through these functions. JSON strings in, JSON strings out.
import { SURVIVORS, ITEMS, ENEMIES } from '../js/data/catalog.js';
import { EQUIPMENT_SKILLS, SURVIVOR_OPTIONS } from '../js/data/skills.js';
import { EFFECTS, ELITES } from '../js/data/effects.js';
import { skillsFor, simulate, computeStats, onKill, rankItems, stackCurve, isModelled, visibleConditions, conditionValue, optionValue } from '../js/engine.js';
import { normalise, encodeBuild, decodeBuild } from '../js/state.js';

const SOURCE_NAMES = { bleed: 'Bleed', burn: 'Burn', poison: 'Poison', blight: 'Blight', hemorrhage: 'Hemorrhage' };
const itemNames = Object.fromEntries(ITEMS.map(i => [i.id, i.name]));
export const metric = r => (r.enemies > 1 ? r.groupDps : r.dps);
const finite = v => (Number.isFinite(v) ? v : null);

const describe = (def, value) => {
  if (def.options) return { id: def.id, label: def.label, kind: 'choice', choices: def.options.map(([id, name]) => ({ id, name })), text: value };
  if (def.toggle || def.max === undefined) return { id: def.id, label: def.label, kind: 'toggle', on: !!value };
  return { id: def.id, label: def.label, kind: 'slider', min: def.min ?? 0, max: def.max, step: def.step || 1, number: value };
};

export function catalog() {
  return JSON.stringify({
    survivors: SURVIVORS.map(s => ({ id: s.id, name: s.name })),
    items: ITEMS.map(i => ({ id: i.id, name: i.name, rarity: i.rarity, modelled: isModelled(i.id), text: isModelled(i.id) ? EFFECTS[i.id](1) : i.facts || '' })),
    enemies: ENEMIES.map(e => ({ id: e.id, name: e.name, boss: !!e.boss })),
    elites: ELITES.map(e => ({ id: e.id, name: e.name })),
    equipment: EQUIPMENT_SKILLS.map(e => ({ id: e.id, name: e.name, text: e.about || 'Adds this equipment to your skill list.' })),
  });
}

export const skillIcon = x => `${x.slot === 'equipment' ? 'equipment' : 'skills'}/${x.icon || x.id}`;
const conditionIcon = (c, build) => {
  const item = Object.keys(build.items).find(id => c.held({ [id]: 1 }, null));
  return item ? `items/${item}` : `equipment/${build.equipment}`;
};

/** Everything the screens show for a build, apart from the slower comparisons in advise(). */
export function evaluate(json) {
  const build = normalise(JSON.parse(json));
  const r = simulate(build), s = r.stats, total = metric(r);
  const skill = skillsFor(build).find(x => x.id === build.skill);
  return JSON.stringify({
    build, link: encodeBuild(build),
    skillName: r.skill.name, notes: [skill.note, skill.approx && `Estimated: ${skill.approx}`].filter(Boolean),
    dps: r.dps, groupDps: r.groupDps, enemies: r.enemies, perUse: r.perUse, cycle: r.cycle, ttk: finite(r.ttk), targetHealth: r.hp,
    damage: s.damage, crit: Math.min(1, s.crit), critMult: s.critMult, attackSpeed: s.attackSpeed,
    sources: r.sources.map(x => ({ id: x.id, name: x.id === 'skill' ? r.skill.name : itemNames[x.id] || SOURCE_NAMES[x.id], icon: x.id === 'skill' ? skillIcon(skill) : itemNames[x.id] ? `items/${x.id}` : null, value: x.dps + (r.enemies > 1 ? x.others : 0) })).filter(x => x.value > total * 5e-4),
    hits: r.hits.map((h, id) => ({ id, label: h.label, count: h.n || h.others, percent: h.mult + h.add, proc: h.proc, normal: h.normal, critical: h.critical })),
    multipliers: r.multipliers,
    onKill: onKill(build, s).map(x => ({ id: x.id, name: itemNames[x.id], damage: x.damage, note: x.note })),
    skills: skillsFor(build).map(x => ({ id: x.id, name: x.name, slot: x.slot, icon: skillIcon(x) })),
    survivorOptions: (SURVIVOR_OPTIONS[build.survivor] || []).map(o => describe(o, optionValue(build, o))),
    skillOptions: (skill.params || []).map(o => describe(o, optionValue(build, o))),
    conditions: visibleConditions(build).map(c => ({ ...describe({ ...c, max: c.max?.(build.items) }, conditionValue(build, c.id)), icon: conditionIcon(c, build) })),
    effects: Object.fromEntries(Object.entries(build.items).filter(([id]) => isModelled(id)).map(([id, n]) => [id, EFFECTS[id](n)])),
  });
}

export const skillDps = (json, id) => { const b = JSON.parse(json); return metric(simulate(b, id)); };
/** One tier at a time, so the app can stop early when the build changes. */
export const rank = (json, rarity) => JSON.stringify(rankItems(JSON.parse(json), i => i.rarity === rarity).filter(x => x.gain > 5e-4).map(x => ({ id: x.id, gain: x.gain, converts: x.converts })));
export const curve = (json, id) => { const b = JSON.parse(json); return JSON.stringify(stackCurve(b, id, Math.max(20, Math.min(60, (b.items[id] || 0) + 5)))); };
export const decode = link => { const b = decodeBuild(link); return b && JSON.stringify(b); };
