import { SURVIVORS, ITEMS, ENEMIES } from './data/catalog.js';
import { EQUIPMENT_SKILLS, SURVIVOR_OPTIONS } from './data/skills.js';
import { EFFECTS, ELITES } from './data/effects.js';
import * as E from './engine.js';
import * as S from './state.js';

const $ = id => document.getElementById(id);
const TIERS = [['common', 'Common'], ['uncommon', 'Uncommon'], ['legendary', 'Legendary'], ['boss', 'Boss'], ['lunar', 'Lunar'], ['void', 'Void'], ['meal', 'Meal'], ['hallowed', 'Hallowed']];
const SLOT_NAMES = { primary: 'Primary', secondary: 'Secondary', utility: 'Utility', special: 'Special', boosted: 'Boosted', equipment: 'Equipment' };
const SOURCE_NAMES = { bleed: 'Bleed', burn: 'Burn', poison: 'Poison', blight: 'Blight', hemorrhage: 'Hemorrhage' };

/** Create an element. Text is always set as text, never parsed as HTML. */
function h(tag, props = {}, ...children) {
  const svg = ['svg', 'path', 'line', 'circle', 'text', 'rect', 'g'].includes(tag);
  const el = svg ? document.createElementNS('http://www.w3.org/2000/svg', tag) : document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v === undefined || v === null || (v === false && !k.startsWith('aria-') && k !== 'checked')) continue;
    if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'key') el.dataset.key = v;
    else if (k === 'value' || k === 'checked') el[k] = v;
    else el.setAttribute(k, v === true && !k.startsWith('aria-') ? '' : v);
  }
  el.append(...children.flat().filter(c => c !== null && c !== undefined && c !== false));
  return el;
}
const icon = (kind, id, alt = '') => h('img', { src: `icons/${kind}/${id}.webp`, alt, width: 56, height: 56, loading: 'lazy', draggable: 'false', onerror: e => e.target.classList.add('missing') });

const fmt = v => {
  if (!Number.isFinite(v)) return '-';
  if (v >= 1e18) return v.toExponential(2).replace('e+', 'e');
  for (const [size, unit] of [[1e15, 'Q'], [1e12, 'T'], [1e9, 'B'], [1e6, 'M']]) if (v >= size) return `${(v / size).toFixed(v >= size * 100 ? 1 : 2)}${unit}`;
  return v.toLocaleString('en-US', { maximumFractionDigits: v < 100 ? 1 : 0 });
};
const pct = (v, d = 1) => `${(v * 100).toLocaleString('en-US', { maximumFractionDigits: Math.abs(v) >= 1 ? 0 : d })}%`;
const signed = v => (Math.abs(v) < 0.0005 ? '0%' : `${v > 0 ? '+' : '-'}${pct(Math.abs(v))}`);
const time = s => (s === Infinity ? 'never' : s < 0.05 ? 'instant' : s < 60 ? `${s.toFixed(1)} s` : s < 3600 ? `${Math.floor(s / 60)} min ${Math.round(s % 60)} s` : 'over an hour');

const store = (() => { try { localStorage.getItem('x'); return localStorage; } catch { const m = {}; return { getItem: k => m[k] ?? null, setItem: (k, v) => { m[k] = v; } }; } })();

// ---------------------------------------------------------------- state

let build = S.decodeBuild(location.hash) || restore() || S.normalise({});
const undoStack = [];
let selectedItem = null, baseline = null, advice = null, tier = null;
let rankTiers = new Set(['common', 'uncommon', 'legendary', 'boss', 'lunar', 'void']);
let controlsSignature = '';

function restore() { const last = store.getItem('ror2calc-last'); return last && S.decodeBuild(last); }

/** Every change goes through here. `quiet` changes (dragging a slider) share one undo step. */
let lastQuiet = null;
function update(change, quiet = null) {
  const before = JSON.stringify(build);
  const next = S.normalise({ ...build, ...change });
  if (JSON.stringify(next) === before) return render();
  if (!quiet || quiet !== lastQuiet) { undoStack.push(before); if (undoStack.length > 100) undoStack.shift(); }
  lastQuiet = quiet;
  build = next;
  render();
}
function undo() {
  if (!undoStack.length) return;
  build = JSON.parse(undoStack.pop()); lastQuiet = null; controlsSignature = '';
  render();
}
function addItem(id, delta) {
  selectedItem = delta > 0 && build.items[E.itemById[id].voidId] ? E.itemById[id].voidId : id;
  update({ items: E.changeItem(build.items, id, delta) });
}
const setTarget = (k, v) => update({ target: { ...build.target, [k]: v } }, k);

// ---------------------------------------------------------------- background work

const worker = new Worker(new URL('./worker.js', import.meta.url), { type: 'module' });
let job = 0, busy = false, queued = false, timer;
function askWorker() {
  clearTimeout(timer);
  timer = setTimeout(() => {
    if (busy) { queued = true; return; }
    busy = true;
    worker.postMessage({ id: ++job, build, item: selectedItem && E.isModelled(selectedItem) ? selectedItem : null });
  }, 30);
}
worker.onmessage = ({ data }) => {
  busy = false;
  if (queued) { queued = false; askWorker(); return; }
  advice = data;
  keepFocus(() => { renderSkills(); renderRank(); renderInspector(); });
};

// ---------------------------------------------------------------- rendering

/** Rebuilding a list drops keyboard focus; put it back on the same control. */
function keepFocus(fn) {
  const key = document.activeElement?.dataset?.key;
  fn();
  if (key && document.activeElement === document.body) document.querySelector(`[data-key="${CSS.escape(key)}"]`)?.focus({ preventScroll: true });
}

function render() {
  const link = S.encodeBuild(build);
  history.replaceState(null, '', `#${link}`);
  store.setItem('ror2calc-last', link);
  hideTip();
  const result = E.simulate(build);
  keepFocus(() => {
    renderLoadout(); renderSkills(); renderControls(); renderTarget();
    renderInventory(); renderInspector(); renderCounts();
    renderSummary(result); renderBreakdown(result); renderHits(result); renderOnKill(result.stats);
  });
  $('undo').disabled = !undoStack.length;
  $('reset').disabled = !Object.keys(build.items).length && !build.equipment;
  $('rank').classList.add('stale');
  askWorker();
}

function renderLoadout() {
  for (const b of $('survivors').children) b.setAttribute('aria-pressed', b.dataset.id === build.survivor);
  for (const id of ['level', 'level-number']) if (document.activeElement !== $(id) || $(id).type === 'range') $(id).value = build.level;
}

function renderSkills() {
  const current = advice?.skills || {};
  const list = E.skillsFor(build);
  const best = Math.max(...list.map(s => current[s.id] || 0));
  $('skill-caption').textContent = build.target.count > 1 ? 'damage per second, all enemies' : 'damage per second';
  $('skills').replaceChildren(...list.map(s => h('button', { type: 'button', class: 'skill', key: `skill-${s.id}`, 'aria-pressed': s.id === build.skill, onclick: () => update({ skill: s.id }) },
    icon(s.slot === 'equipment' ? 'equipment' : 'skills', s.icon || s.id),
    h('span', { class: 'skill-name' }, s.name, h('small', {}, SLOT_NAMES[s.slot])),
    h('span', { class: `skill-dps${current[s.id] === best && list.length > 1 ? ' best' : ''}` }, current[s.id] === undefined ? '' : fmt(current[s.id])))));
  const s = list.find(x => x.id === build.skill);
  $('skill-note').replaceChildren(...[s.note, s.approx && `Estimated: ${s.approx}`].filter(Boolean).map(t => h('span', {}, t)));
}

/** One option, slider or toggle. `set(value)` stores it. */
function control(def, value, set, key) {
  if (def.options) return h('label', {}, def.label, h('select', { key, onchange: e => set(e.target.value) }, def.options.map(([v, name]) => h('option', { value: v, selected: v === value }, name))));
  if (def.toggle || def.max === undefined) return h('label', { class: 'check' }, h('input', { type: 'checkbox', key, checked: value, onchange: e => set(e.target.checked) }), def.label);
  const out = h('output', {}, String(value));
  return h('label', { class: 'slider' }, h('span', {}, def.label, out),
    h('input', { type: 'range', key, min: def.min ?? 0, max: def.max, step: def.step || 1, value, oninput: e => { out.textContent = e.target.value; set(Number(e.target.value), key); } }));
}

/** Sliders must survive while being dragged, so these are only rebuilt when the set of controls changes. */
function renderControls() {
  const skill = E.skillsFor(build).find(s => s.id === build.skill);
  const conds = E.visibleConditions(build).map(c => ({ ...c, max: c.max?.(build.items) }));
  const signature = JSON.stringify([build.survivor, build.skill, conds.map(c => [c.id, c.max])]);
  if (signature === controlsSignature) return;
  controlsSignature = signature;
  const option = o => control(o, E.optionValue(build, o), (v, q) => update({ options: { ...build.options, [o.id]: v } }, q), `opt-${o.id}`);
  $('survivor-options').replaceChildren(...(SURVIVOR_OPTIONS[build.survivor] || []).map(option));
  $('skill-options').replaceChildren(...(skill.params || []).map(option));
  $('conditions-wrap').hidden = !conds.length;
  $('conditions').replaceChildren(...conds.map(c => control(c, E.conditionValue(build, c.id), (v, q) => update({ conditions: { ...build.conditions, [c.id]: c.max && v === c.max ? 'max' : v } }, q), `cond-${c.id}`)));
}

function renderTarget() {
  const t = build.target;
  for (const [id, v] of [['t-enemy', t.enemy], ['t-level', t.level], ['t-elite', t.elite], ['t-count', t.count], ['t-health', t.health]]) {
    if (document.activeElement !== $(id) || $(id).tagName === 'SELECT') $(id).value = v;
  }
}

const tierRank = id => TIERS.findIndex(t => t[0] === E.itemById[id].rarity);
const itemIcon = id => icon('items', id);

function renderInventory() {
  const held = Object.entries(build.items).sort((a, b) => tierRank(a[0]) - tierRank(b[0]));
  const total = held.reduce((s, x) => s + x[1], 0);
  $('item-total').textContent = total ? `${total} held` : '';
  const tiles = held.map(([id, n]) => tile(id, n, () => { selectedItem = id; keepFocus(() => { renderInventory(); renderInspector(); }); askWorker(); }, 'inv'));
  if (build.equipment) tiles.push(h('button', { type: 'button', class: 'tile r-equipment', key: 'inv-equipment', 'aria-label': `Remove ${E.equipmentById[build.equipment].name}`, 'data-tip': `equipment:${build.equipment}`, onclick: () => update({ equipment: null }) }, icon('equipment', build.equipment)));
  $('inventory').replaceChildren(...(tiles.length ? tiles : [h('p', { class: 'empty' }, 'No items yet. Add some below, or start from Best next item.')]));
}

function tile(id, n, onclick, prefix) {
  const item = E.itemById[id];
  return h('button', {
    type: 'button', class: `tile r-${item.rarity}${E.isModelled(id) ? '' : ' unmodelled'}`, key: `${prefix}-${id}`, 'data-id': id, 'data-tip': `item:${id}`,
    'aria-label': `${item.name}${n ? `, ${n} held` : ''}`, 'aria-pressed': prefix === 'inv' ? id === selectedItem : undefined,
    onclick, oncontextmenu: e => { e.preventDefault(); if (build.items[id]) addItem(id, -1); },
  }, icon('items', id), h('b', { class: 'count' }, n ? String(n) : ''));
}

const effectText = (id, n) => (E.isModelled(id) ? EFFECTS[id](Math.max(1, n)) : `Not part of the damage maths. ${E.itemById[id].facts || ''}`);
const wikiLink = name => `https://riskofrain2.wiki.gg/wiki/${encodeURIComponent(name.replaceAll(' ', '_'))}`;

function renderInspector() {
  const box = $('inspector');
  box.hidden = !selectedItem;
  if (!selectedItem) return;
  const id = selectedItem, item = E.itemById[id], n = build.items[id] || 0;
  const set = v => { const items = { ...build.items }; if (v > 0) items[id] = v; else delete items[id]; update({ items }); };
  if (box.contains(document.activeElement) && document.activeElement.type === 'number' && document.activeElement.value === '') return;
  box.replaceChildren(
    h('div', { class: 'inspector-head' },
      h('div', {}, h('h3', { class: `name r-${item.rarity}` }, item.name), h('p', {}, effectText(id, n))),
      h('div', { class: 'stepper' },
        h('button', { type: 'button', key: 'step-down', 'aria-label': `Remove one ${item.name}`, disabled: !n, onclick: () => addItem(id, -1) }, '−'),
        h('input', { type: 'number', key: 'step-count', min: 0, max: 999, value: n, 'aria-label': `${item.name} held`, onchange: e => set(Math.min(999, Math.max(0, Math.round(Number(e.target.value)) || 0))) }),
        h('button', { type: 'button', key: 'step-up', 'aria-label': `Add one ${item.name}`, onclick: () => addItem(id, 1) }, '+'))),
    advice?.curve && advice.item === id ? curveChart(advice.curve, n) : '',
    h('p', { class: 'inspector-foot' }, h('a', { href: wikiLink(item.name), target: '_blank', rel: 'noopener' }, 'Wiki page'), h('button', { type: 'button', class: 'link', onclick: () => { selectedItem = null; renderInspector(); renderInventory(); } }, 'Close')));
}

function curveChart(values, held) {
  const W = 560, H = 150, L = 8, R = 8, T = 22, B = 22, n = values.length - 1;
  const top = Math.max(...values), low = Math.min(...values);
  if (top - low < 1e-6 * top) return h('p', { class: 'note' }, 'Stacking this changes nothing for the selected skill.');
  const x = i => L + (i / n) * (W - L - R), y = v => T + (1 - (v - low) / (top - low)) * (H - T - B);
  const cross = h('line', { class: 'cross', y1: T, y2: H - B, visibility: 'hidden' }), dot = h('circle', { class: 'dot', r: 5, visibility: 'hidden' });
  const mark = Math.min(held, n);
  const svg = h('svg', { viewBox: `0 0 ${W} ${H}`, class: 'curve', role: 'img', 'aria-label': `DPS from 0 to ${n} stacks: ${fmt(values[0])} to ${fmt(values[n])}. You hold ${held}.` },
    h('line', { class: 'axis', x1: L, x2: W - R, y1: H - B, y2: H - B }),
    h('path', { class: 'line', d: values.map((v, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)},${y(v).toFixed(1)}`).join('') }),
    [0, 5, 10, 15, 20].filter(i => i <= n).map(i => h('text', { x: x(i), y: H - 6, 'text-anchor': i === 0 ? 'start' : i === n ? 'end' : 'middle' }, i === 0 ? '0 stacks' : String(i))),
    cross, h('circle', { class: 'held', r: 5, cx: x(mark), cy: y(values[mark]) }), dot);
  const show = e => {
    const r = svg.getBoundingClientRect();
    const i = Math.max(0, Math.min(n, Math.round((((e.clientX - r.left) / r.width) * W - L) / (W - L - R) * n)));
    for (const [k, v] of [['x1', x(i)], ['x2', x(i)]]) cross.setAttribute(k, v);
    dot.setAttribute('cx', x(i)); dot.setAttribute('cy', y(values[i]));
    cross.setAttribute('visibility', 'visible'); dot.setAttribute('visibility', 'visible');
    const gain = i ? values[i] / values[i - 1] - 1 : 0;
    showTip([h('strong', {}, `${i} ${i === 1 ? 'stack' : 'stacks'}`), h('span', {}, `${fmt(values[i])} DPS`), i ? h('span', {}, `${signed(gain)} over ${i - 1}`) : ''], e.clientX, r.top);
  };
  svg.addEventListener('pointermove', show); svg.addEventListener('pointerdown', show);
  svg.addEventListener('pointerleave', () => { hideTip(); cross.setAttribute('visibility', 'hidden'); dot.setAttribute('visibility', 'hidden'); });
  return h('figure', {}, h('figcaption', {}, 'DPS by number of stacks'), svg);
}

/** The catalogue is only rebuilt when the filter changes. */
function renderItems() {
  const words = $('search').value.toLowerCase().trim().split(/\s+/).filter(Boolean);
  const all = $('show-all').checked;
  const match = (name, text) => words.every(w => `${name} ${text}`.toLowerCase().includes(w));
  const sections = [];
  for (const [id, label] of TIERS) {
    if (tier && tier !== id) continue;
    const list = ITEMS.filter(i => i.rarity === id && (all || E.isModelled(i.id)) && match(i.name, E.isModelled(i.id) ? EFFECTS[i.id](1) : ''));
    if (list.length) sections.push(h('section', {}, h('h3', { class: `name r-${id}` }, label), h('div', { class: 'grid' }, list.map(i => tile(i.id, 0, e => addItem(i.id, e.shiftKey ? 5 : 1), 'add')))));
  }
  const eq = !tier || tier === 'equipment' ? EQUIPMENT_SKILLS.filter(x => match(x.name, 'equipment')) : [];
  if (eq.length) {
    sections.push(h('section', {}, h('h3', { class: 'name r-equipment' }, 'Equipment'), h('div', { class: 'grid' }, eq.map(x => h('button', {
      type: 'button', class: 'tile r-equipment', key: `eq-${x.id}`, 'data-eq': x.id, 'data-tip': `equipment:${x.id}`, 'aria-label': x.name,
      onclick: () => update({ equipment: build.equipment === x.id ? null : x.id }),
    }, icon('equipment', x.id))))));
  }
  $('items').replaceChildren(...(sections.length ? sections : [h('p', { class: 'empty' }, all ? 'Nothing matches that search.' : 'Nothing that affects damage matches. Try showing every item.')]));
  renderCounts();
}

function renderCounts() {
  for (const el of $('items').querySelectorAll('.tile')) {
    const n = build.items[el.dataset.id] || 0;
    if (el.dataset.eq) { el.setAttribute('aria-pressed', el.dataset.eq === build.equipment); continue; }
    const c = el.querySelector('.count');
    if (c.textContent !== (n ? String(n) : '')) {
      c.textContent = n ? String(n) : '';
      el.setAttribute('aria-label', `${E.itemById[el.dataset.id].name}${n ? `, ${n} held` : ''}`);
    }
    el.classList.toggle('held', n > 0);
  }
}

const metric = r => (r.enemies > 1 ? r.groupDps : r.dps);

function renderSummary(r) {
  const s = r.stats;
  const stat = (label, value, tip) => h('div', { title: tip }, h('dt', {}, label), h('dd', {}, value));
  const delta = baseline ? metric(r) / baseline.value - 1 : 0;
  $('summary').replaceChildren(
    h('p', { class: 'summary-skill' }, `${E.survivorById[build.survivor].name}, ${r.skill.name}`),
    h('p', { class: 'big' }, h('strong', {}, fmt(r.dps)), ' DPS', r.enemies > 1 ? h('small', {}, `${fmt(r.groupDps)} across ${r.enemies} enemies`) : ''),
    h('dl', { class: 'stats' },
      stat('Kills in', time(r.ttk), `${fmt(r.hp)} health`),
      stat(r.cycle < 1 ? 'Uses per second' : 'One use every', r.cycle < 1 ? (1 / r.cycle).toFixed(1) : `${r.cycle.toFixed(1)} s`),
      stat('Damage per use', fmt(r.perUse), 'Includes everything the hit sets off'),
      stat('Damage stat', fmt(s.damage)),
      build.survivor === 'railgunner' ? stat('Weak point crit', `x${s.critMult.toFixed(2)}`, 'Railgunner turns crit chance into crit damage') : stat('Crit chance', pct(Math.min(1, s.crit)), `x${s.critMult.toFixed(2)} damage`),
      stat('Attack speed', `x${s.attackSpeed.toFixed(2)}`)),
    r.multipliers.length ? h('p', { class: 'mults' }, 'On the target: ', r.multipliers.map((m, i) => [i ? ', ' : '', `${m.label} x${m.value.toFixed(2)}`]).flat()) : '',
    h('div', { class: 'compare' }, baseline
      ? [h('span', { class: delta >= 0 ? 'up' : 'down' }, `${signed(delta)} vs ${baseline.name}`), h('button', { type: 'button', key: 'swap', onclick: () => { const b = baseline.build; pin(r); update(b); } }, 'Swap'), h('button', { type: 'button', key: 'unpin', onclick: () => { baseline = null; render(); } }, 'Stop comparing')]
      : h('button', { type: 'button', key: 'pin', onclick: () => { pin(r); render(); } }, 'Compare changes to this build')));
  $('mobile-bar').replaceChildren(h('span', {}, h('strong', {}, fmt(metric(r))), r.enemies > 1 ? ' DPS, all enemies' : ' DPS'), h('span', {}, 'See results'));
}
function pin(r) { baseline = { value: metric(r), name: `${E.survivorById[build.survivor].name}, ${r.skill.name}`, build: structuredClone(build) }; }

function renderBreakdown(r) {
  const total = metric(r), rows = r.sources.map(s => ({ id: s.id, v: s.dps + (r.enemies > 1 ? s.others : 0) })).filter(x => x.v > total * 5e-4);
  const top = rows[0]?.v || 1;
  $('breakdown').replaceChildren(h('ul', { class: 'bars' }, rows.map(({ id, v }) => {
    const item = E.itemById[id], name = id === 'skill' ? r.skill.name : item ? item.name : SOURCE_NAMES[id];
    return h('li', { 'data-tip': `text:${name}|${fmt(v)} DPS|${pct(v / total)} of the total` },
      h('span', { class: 'bar-label' }, name), h('span', { class: 'bar-value' }, fmt(v), h('small', {}, pct(v / total, 0))),
      h('span', { class: 'bar' }, h('i', { style: `width:${Math.max(0.5, (v / top) * 100)}%` })));
  })));
}

function renderHits(r) {
  const many = n => (Math.abs(n - 1) < 0.01 ? '' : ` x${+n.toFixed(1)}`);
  $('hits').replaceChildren(h('table', {},
    h('thead', {}, h('tr', {}, ['Hit', 'Damage', 'Normal', 'Crit', 'Proc'].map((t, i) => h('th', { scope: 'col', class: i ? 'num' : '' }, t)))),
    h('tbody', {}, r.hits.map(x => h('tr', {},
      h('th', { scope: 'row' }, x.label, h('small', {}, many(x.n || x.others))),
      h('td', { class: 'num' }, pct(x.mult + x.add, 0)), h('td', { class: 'num' }, x.normal === null ? '-' : fmt(x.normal)),
      h('td', { class: 'num' }, x.critical === null ? '-' : fmt(x.critical)), h('td', { class: 'num' }, String(x.proc)))))),
  h('p', { class: 'note' }, build.target.health === 'low' ? 'Per hit, against the target at 25% health.' : 'Per hit, against the target at full health.'));
}

function renderOnKill(stats) {
  const list = E.onKill(build, stats);
  $('onkill-panel').hidden = !list.length;
  $('onkill').replaceChildren(h('table', {}, h('tbody', {}, list.map(x => h('tr', {}, h('th', { scope: 'row' }, E.itemById[x.id].name, h('small', {}, ` ${x.note}`)), h('td', { class: 'num' }, fmt(x.damage)))))),
    h('p', { class: 'note' }, 'Before armor. Not included in DPS.'));
}

function renderRank() {
  const box = $('rank');
  box.classList.remove('stale');
  if (!advice) return;
  const list = advice.rank.filter(x => rankTiers.has(E.itemById[x.id].rarity) && x.gain > 5e-4).slice(0, 10);
  if (!list.length) { box.replaceChildren(h('p', { class: 'empty' }, 'No single item in these tiers raises this skill\'s damage.')); return; }
  const top = list[0].gain;
  box.replaceChildren(h('ol', { class: 'rank' }, list.map(x => h('li', {}, h('button', { type: 'button', key: `rank-${x.id}`, 'data-tip': `item:${x.id}`, 'aria-label': `Add ${E.itemById[x.id].name}, ${signed(x.gain)} damage`, onclick: () => addItem(x.id, 1) },
    itemIcon(x.id), h('span', { class: 'rank-name' }, E.itemById[x.id].name, x.converts ? h('small', {}, 'corrupts items you hold') : ''),
    h('span', { class: 'rank-gain' }, signed(x.gain)), h('span', { class: 'bar' }, h('i', { style: `width:${Math.max(1, (x.gain / top) * 100)}%` })))))),
    h('p', { class: 'note' }, `Gain from one more of each${build.target.count > 1 ? ', counting all enemies' : ''}. Click to add.`));
}

function renderBuilds() {
  const list = S.loadSaves(store);
  $('build-list').replaceChildren(...(list.length ? list.map((x, i) => h('div', { class: 'saved' },
    icon('survivors', x.build.survivor),
    h('button', { type: 'button', class: 'saved-name', onclick: () => { controlsSignature = ''; update(x.build); $('builds').close(); } }, x.name, h('small', {}, `${E.survivorById[x.build.survivor].name}, level ${x.build.level}, ${Object.values(x.build.items).reduce((a, b) => a + b, 0)} items`)),
    h('button', { type: 'button', 'aria-label': `Delete ${x.name}`, onclick: e => {
      if (e.target.dataset.sure) { list.splice(i, 1); S.storeSaves(store, list); renderBuilds(); } else { e.target.dataset.sure = 1; e.target.textContent = 'Delete for good?'; }
    } }, 'Delete'))) : [h('p', { class: 'empty' }, 'Nothing saved yet.')]));
}

// ---------------------------------------------------------------- tooltip

function showTip(content, x, y) {
  const tip = $('tip');
  tip.replaceChildren(...content.filter(Boolean));
  tip.hidden = false;
  const r = tip.getBoundingClientRect();
  tip.style.left = `${Math.max(8, Math.min(innerWidth - r.width - 8, x - r.width / 2))}px`;
  tip.style.top = `${y - r.height - 10 > 8 ? y - r.height - 10 : y + 64}px`;
}
function hideTip() { $('tip').hidden = true; }

function tipFor(el) {
  const [kind, rest] = [el.dataset.tip.slice(0, el.dataset.tip.indexOf(':')), el.dataset.tip.slice(el.dataset.tip.indexOf(':') + 1)];
  let content;
  if (kind === 'text') { const [a, ...b] = rest.split('|'); content = [h('strong', {}, a), ...b.map(t => h('span', {}, t))]; }
  else if (kind === 'equipment') { const x = E.equipmentById[rest]; content = [h('strong', {}, x.name), h('span', {}, x.about || 'Adds this equipment to your skill list.'), x.note ? h('span', { class: 'dim' }, x.note) : '']; }
  else {
    const n = build.items[rest] || 0, gain = advice?.rank.find(x => x.id === rest)?.gain;
    content = [h('strong', { class: `name r-${E.itemById[rest].rarity}` }, E.itemById[rest].name, n ? ` x${n}` : ''), h('span', {}, effectText(rest, n)), gain !== undefined ? h('span', { class: 'dim' }, `One more: ${signed(gain)} damage`) : ''];
  }
  const r = el.getBoundingClientRect();
  showTip(content, r.left + r.width / 2, r.top);
}
document.addEventListener('pointerover', e => {
  if (e.pointerType === 'touch') return;
  const el = e.target.closest?.('[data-tip]');
  if (el) tipFor(el); else if (!e.target.closest?.('.curve')) hideTip();
});
document.addEventListener('focusin', e => { if (e.target.dataset?.tip && e.target.matches(':focus-visible')) tipFor(e.target); });
document.addEventListener('focusout', hideTip);
addEventListener('scroll', hideTip, { passive: true });

// ---------------------------------------------------------------- set up

function chips(box, entries, isOn, toggle) {
  const draw = () => keepFocus(() => box.replaceChildren(...entries.map(([id, label]) => h('button', { type: 'button', class: `chip r-${id}`, key: `${box.id}-${id}`, 'aria-pressed': isOn(id), onclick: () => { toggle(id); draw(); } }, label))));
  draw();
}

$('survivors').append(...SURVIVORS.map(s => h('button', { type: 'button', 'data-id': s.id, 'aria-label': s.name, 'data-tip': `text:${s.name}|${s.dmg} damage, +${s.dmgLvl} per level`, onclick: () => update({ survivor: s.id, skill: null }) }, icon('survivors', s.id))));
const enemyOptions = boss => ENEMIES.filter(e => !!e.boss === boss).map(e => h('option', { value: e.id }, e.name));
$('t-enemy').append(h('optgroup', { label: 'Bosses' }, enemyOptions(true)), h('optgroup', { label: 'Everything else' }, enemyOptions(false)));
$('t-elite').append(...ELITES.map(e => h('option', { value: e.id }, e.name)));
chips($('tiers'), [...TIERS, ['equipment', 'Equipment']], id => tier === id, id => { tier = tier === id ? null : id; renderItems(); });
chips($('rank-tiers'), TIERS, id => rankTiers.has(id), id => { rankTiers.has(id) ? rankTiers.delete(id) : rankTiers.add(id); renderRank(); });

const number = (id, fn) => $(id).addEventListener('input', e => { if (e.target.value !== '') fn(Number(e.target.value)); });
number('level', v => update({ level: v }, 'level'));
number('level-number', v => update({ level: v }, 'level'));
number('t-level', v => setTarget('level', v));
number('t-count', v => setTarget('count', v));
for (const id of ['level-number', 't-level', 't-count']) $(id).addEventListener('blur', () => setTimeout(() => { renderLoadout(); renderTarget(); }));
for (const k of ['enemy', 'elite', 'health']) $(`t-${k}`).addEventListener('change', e => setTarget(k, e.target.value));
$('search').addEventListener('input', renderItems);
$('show-all').addEventListener('change', renderItems);
$('undo').addEventListener('click', undo);
$('reset').addEventListener('click', () => { selectedItem = null; update({ items: {}, equipment: null }); });
$('open-builds').addEventListener('click', () => { renderBuilds(); $('builds').showModal(); });
$('builds').addEventListener('click', e => { if (e.target === $('builds')) $('builds').close(); });
$('save-form').addEventListener('submit', e => {
  e.preventDefault();
  const name = $('save-name').value.trim();
  if (!name) return;
  S.storeSaves(store, [{ name, build }, ...S.loadSaves(store).filter(x => x.name !== name)]);
  $('save-name').value = '';
  renderBuilds();
});
let shareTimer;
$('share').addEventListener('click', async () => {
  let text = 'Link copied';
  try { await navigator.clipboard.writeText(location.href); } catch { text = 'Copy it from the address bar'; }
  $('share').textContent = text; $('live').textContent = text;
  clearTimeout(shareTimer); shareTimer = setTimeout(() => { $('share').textContent = 'Copy link'; }, 2000);
});
$('theme').value = document.documentElement.dataset.theme;
if (!$('theme').value) $('theme').value = document.documentElement.dataset.theme = 'petrichor';
$('theme').addEventListener('change', e => { document.documentElement.dataset.theme = e.target.value; store.setItem('ror2-theme', e.target.value); });
$('mobile-bar').addEventListener('click', () => $('results').scrollIntoView({ behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' }));
new IntersectionObserver(([e]) => $('mobile-bar').classList.toggle('away', e.isIntersecting), { rootMargin: '0px 0px -80px' }).observe($('summary'));
addEventListener('hashchange', () => { const b = S.decodeBuild(location.hash); if (b) { controlsSignature = ''; update(b); } });
document.addEventListener('keydown', e => {
  const typing = e.target.matches('input:not([type=range]):not([type=checkbox]), select, textarea');
  if (e.key === '/' && !typing) { e.preventDefault(); $('search').focus(); }
  if (e.key === 'z' && (e.metaKey || e.ctrlKey) && !e.shiftKey && !typing) { e.preventDefault(); undo(); }
  if (e.key === 'Escape') hideTip();
});

try { S.importLegacySaves(store); } catch { /* storage blocked: saves just start empty */ }
renderItems();
render();
