// Runs the heavier comparisons off the main thread so typing and clicking stay smooth.
import { simulate, skillsFor, rankItems, stackCurve } from './engine.js';

self.onmessage = ({ data: { id, build, item } }) => {
  const skills = Object.fromEntries(skillsFor(build).map(s => {
    const r = simulate(build, s.id);
    return [s.id, build.target.count > 1 ? r.groupDps : r.dps];
  }));
  const max = item ? Math.max(20, (build.items[item] || 0) + 5) : 0;
  const curve = item && max <= 60 ? stackCurve(build, item, max) : null;
  self.postMessage({ id, skills, item, curve, rank: rankItems(build) });
};
