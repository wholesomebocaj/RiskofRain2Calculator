// Every damaging skill, described as "what hits the target, and how often".
//
// calc(c) returns:
//   cycle  seconds between uses (already includes attack speed / cooldowns)
//   hits   list of hit groups for ONE use, against one target
//
// Hit fields:
//   mult    damage as a multiple of the survivor's damage stat (1.5 = 150%)
//   proc    proc coefficient
//   n       number of hits per use (may be fractional: it is an average)
//   aoe     true when the hit also lands on every other nearby enemy
//   others  hits landing on other enemies only
//   ignite  fraction of hits that burn for 50% extra damage
//   crit    'always' | 'never' (default: roll the crit chance)
//   slayer  up to 3x damage against low health targets
//   hem     crits cause hemorrhage
//   dot     flat damage over time: no crits, no procs
//   add     flat bonus damage (x base) that procs do not inherit (Expose)
//   missile affected by Pocket I.C.B.M.
//   electric affected by Faulty Conductor
//
// c (the context) provides:
//   as        attack speed multiplier        pc     crit chance 0..1
//   cd(s)     cooldown after reductions      p      skill/survivor options
//   enemies   enemies in range               boss   target is a boss
//   heresy    stack counts of heresy items
//
// Sources: survivor pages and the Proc Coefficient page on riskofrain2.wiki.gg.
// `approx` marks timings the wiki does not document.

const mag = (c, shots, fire, delay, reload) => ((shots - 1) * fire + delay + reload) / c.as;
const H = (mult, proc, extra) => ({ mult, proc, n: 1, ...extra });
const slider = (id, label, min, max, def, extra) => ({ id, label, min, max, def, step: 1, ...extra });
const toggle = (id, label, def) => ({ id, label, toggle: true, def });

const every = (sec, ...hits) => c => ({ cycle: sec / c.as, hits });
const onCd = (sec, ...hits) => c => ({ cycle: c.cd(sec), hits });

const TRANQ = 'tranquility';

export const SKILLS = {
  commando: [
    { id: 'double-tap', name: 'Double Tap', slot: 'primary', calc: every(1 / 6, H(1, 1)), note: 'Falls off to 50% past 25 m.' },
    { id: 'phase-round', name: 'Phase Round', slot: 'secondary', calc: onCd(3, H(3, 1, { aoe: true })), note: 'Gains 40% more damage per enemy pierced; not counted here.' },
    { id: 'phase-blast', name: 'Phase Blast', slot: 'secondary', calc: onCd(3, H(2, 0.5, { n: 8 })), note: 'Assumes every pellet of both blasts lands.' },
    { id: 'suppressive-fire', name: 'Suppressive Fire', slot: 'special', calc: c => ({ cycle: c.cd(9), hits: [H(1, 1, { n: 6 * c.as })] }), note: 'Shot count scales with attack speed.' },
    { id: 'frag-grenade', name: 'Frag Grenade', slot: 'special', calc: onCd(5, H(7, 1, { aoe: true })), note: 'Sweet spot falloff: outer half deals 25%.' },
    { id: 'sabotage', name: 'Sabotage', slot: 'special', calc: onCd(7, H(4, 1, { n: 3, aoe: true, electric: true })), note: 'Assumes all three charges reach the target.' },
  ],
  huntress: [
    { id: 'strafe', name: 'Strafe', slot: 'primary', calc: every(0.5, H(1.5, 1)) },
    { id: 'flurry', name: 'Flurry', slot: 'primary', note: 'A crit fires 6 arrows instead of 3, and all of them crit.',
      calc: c => ({ cycle: 1.3 / c.as, hits: [H(1, 0.7, { n: 3 * (1 - c.pc), crit: 'never', label: 'Volley' }), H(1, 0.7, { n: 6 * c.pc, crit: 'always', label: 'Crit volley' })] }) },
    { id: 'laser-glaive', name: 'Laser Glaive', slot: 'secondary', note: 'Needs a second enemy to bounce. Each bounce deals 10% more.',
      calc: c => {
        if (c.enemies < 2) return { cycle: c.cd(7), hits: [H(2.5, 0.8)] };
        const hits = [];
        for (let i = 0; i < 6; i++) hits.push(H(2.5 * 1.1 ** i, 0.8, { n: 1 / c.enemies, others: (c.enemies - 1) / c.enemies, label: `Bounce ${i + 1}` }));
        return { cycle: c.cd(7), hits };
      } },
    { id: 'laser-cyclone', name: 'Laser Cyclone', slot: 'secondary', params: [slider('juggles', 'Juggles', 0, 10, 0)], note: 'DPS while the cyclone stays on the target.',
      calc: c => ({ cycle: 0.2, hits: [H(1.2 * (1 + c.p.juggles), 1, { aoe: true })] }) },
    { id: 'arrow-rain', name: 'Arrow Rain', slot: 'special', calc: onCd(12, H(1.1, 0.7, { n: 19, aoe: true })), note: 'Assumes the target stays in the rain for all 19 ticks.' },
    { id: 'ballista', name: 'Ballista', slot: 'special', calc: onCd(12, H(9, 1, { n: 3 })) },
  ],
  bandit: [
    { id: 'burst', name: 'Burst', slot: 'primary', calc: c => ({ cycle: mag(c, 4, 0.3, 0.25, 1.2), hits: [H(1, 0.5, { n: 20 })] }), note: 'One use is a full 4 shell magazine.' },
    { id: 'blast', name: 'Blast', slot: 'primary', calc: c => ({ cycle: mag(c, 4, 0.3, 0.25, 1.2), hits: [H(3.3, 1, { n: 4 })] }), note: 'One use is a full 4 bullet magazine.' },
    { id: 'serrated-dagger', name: 'Serrated Dagger', slot: 'secondary', calc: onCd(4, H(3.6, 1, { hem: true })) },
    { id: 'serrated-shiv', name: 'Serrated Shiv', slot: 'secondary', calc: onCd(4, H(2.4, 1, { hem: true })) },
    { id: 'smoke-bomb', name: 'Smoke Bomb', slot: 'utility', calc: onCd(6, H(2, 1, { n: 2, aoe: true })) },
    { id: 'lights-out', name: 'Lights Out', slot: 'special', calc: onCd(4, H(6, 1, { slayer: true })), note: 'A kill resets every cooldown.' },
    { id: 'desperado', name: 'Desperado', slot: 'special', params: [slider('tokens', 'Desperado tokens', 0, 100, 10)],
      calc: c => ({ cycle: c.cd(4), hits: [H(6 * (1 + 0.1 * c.p.tokens), 1, { slayer: true })] }) },
  ],
  'mul-t': [
    { id: 'auto-nailgun', name: 'Auto-Nailgun', slot: 'primary', calc: every(1 / 12, H(0.7, 0.6)) },
    { id: 'rebar-puncher', name: 'Rebar Puncher', slot: 'primary', calc: every(1.8, H(6, 1)) },
    { id: 'scrap-launcher', name: 'Scrap Launcher', slot: 'primary', calc: c => ({ cycle: 0.9 / c.as + c.cd(1.5), hits: [H(3.6, 1, { n: 4, aoe: true })] }), note: 'One use is all 4 rockets.' },
    { id: 'power-saw', name: 'Power-Saw', slot: 'primary', calc: every(0.1, H(1, 1, { aoe: true })) },
    { id: 'blast-canister', name: 'Blast Canister', slot: 'secondary', calc: onCd(6, H(2.2, 1, { aoe: true, label: 'Canister' }), H(0.44, 0.3, { n: 5, aoe: true, label: 'Bomblets' })) },
    { id: 'transport-mode', name: 'Transport Mode', slot: 'utility', params: [toggle('heavyRam', 'Ramming a large enemy (4x)', false)],
      calc: c => ({ cycle: c.cd(6), hits: [H(c.p.heavyRam ? 10 : 2.5, 1)] }), note: 'Bonus damage from movement speed is not counted.' },
  ],
  engineer: [
    { id: 'bouncing-grenades', name: 'Bouncing Grenades', slot: 'primary', calc: every(2.7, H(1, 1, { n: 8 })), note: 'Fully charged volley of 8.' },
    { id: 'laser-cutter', name: 'Laser Cutter', slot: 'primary', params: [slider('cutterStage', 'Laser stage', 1, 3, 3)],
      calc: c => ({ cycle: 1 / 9 / c.as, hits: [H([0.3, 0.5, 0.7][c.p.cutterStage - 1], 0.7)] }) },
    { id: 'pressure-mines', name: 'Pressure Mines', slot: 'secondary', params: [toggle('minesArmed', 'Mines fully armed', true)],
      calc: c => ({ cycle: c.cd(8), hits: [H(c.p.minesArmed ? 9 : 3, 1, { aoe: true })] }) },
    { id: 'spider-mines', name: 'Spider Mines', slot: 'secondary', calc: onCd(8, H(6, 1, { aoe: true })) },
    { id: 'thermal-harpoons', name: 'Thermal Harpoons', slot: 'utility', calc: onCd(2.5, H(5, 1, { missile: true })) },
    { id: 'tr12-gauss-auto-turret', name: 'TR12 Gauss Auto-Turret', slot: 'special', params: [slider('turrets', 'Turrets placed', 1, 3, 2)], body: { dmg: 16, dmgLvl: 3.2 },
      calc: c => ({ cycle: 0.35 / c.as, hits: [H(0.7, 1, { n: c.p.turrets })] }), note: 'Turrets have their own damage stat (16 + 3.2 per level) and copy your items.' },
    { id: 'tr58-carbonizer-turret', name: 'TR58 Carbonizer Turret', slot: 'special', params: [slider('turrets', 'Turrets placed', 1, 3, 2)], body: { dmg: 16, dmgLvl: 3.2 },
      calc: c => ({ cycle: 0.2 / c.as, hits: [H(0.4, 0.6, { n: c.p.turrets })] }), note: 'Turrets have their own damage stat (16 + 3.2 per level) and copy your items.' },
  ],
  artificer: [
    { id: 'flame-bolt', name: 'Flame Bolt', slot: 'primary', calc: c => ({ cycle: c.cd(1.3 / c.as), hits: [H(2.8, 1, { ignite: 1 })] }), note: 'Sustained rate. Four stored charges allow a faster opening burst.' },
    { id: 'plasma-bolt', name: 'Plasma Bolt', slot: 'primary', calc: c => ({ cycle: c.cd(1.3 / c.as), hits: [H(2.8, 1, { aoe: true, electric: true })] }), note: 'Sustained rate. Four stored charges allow a faster opening burst.' },
    { id: 'charged-nano-bomb', name: 'Charged Nano-Bomb', slot: 'secondary', calc: c => ({ cycle: Math.max(c.cd(5), 2 / c.as), hits: [H(20, 1, { aoe: true, electric: true, label: 'Explosion' }), H(2, 0.3, { aoe: true, electric: true, label: 'Spark' })] }), note: 'Full charge, with one spark connecting on the way in.' },
    { id: 'cast-nano-spear', name: 'Cast Nano-Spear', slot: 'secondary', calc: c => ({ cycle: Math.max(c.cd(5), 2 / c.as), hits: [H(12, 1, { aoe: true })] }), note: 'Full charge.' },
    { id: 'snapfreeze', name: 'Snapfreeze', slot: 'utility', calc: onCd(12, H(1, 1, { aoe: true })), note: 'One pillar hitting the target.' },
    { id: 'tectonic-blast', name: 'Tectonic Blast', slot: 'utility', calc: onCd(7, H(1, 0.5, { n: 8 })), note: 'Assumes all 8 shards land.' },
    { id: 'flamethrower', name: 'Flamethrower', slot: 'special', calc: c => ({ cycle: c.cd(5) + 3 + 0.6 / c.as, hits: [H(0.95, 1, { n: 22 * c.as, ignite: c.luck(0.5), aoe: true })] }), note: 'Tick count scales with attack speed. The cooldown starts when it ends.' },
    { id: 'ion-surge', name: 'Ion Surge', slot: 'special', calc: onCd(8, H(8, 1, { aoe: true, electric: true })) },
  ],
  mercenary: [
    { id: 'laser-sword', name: 'Laser Sword', slot: 'primary', params: [toggle('expose', 'Hits consume Expose (+350%)', true)],
      calc: c => ({ cycle: 1.9 / c.as, hits: c.p.expose ? [H(1.3, 1, { add: 3.5, aoe: true, label: 'Exposed hit' }), H(1.3, 1, { n: 2, aoe: true, label: 'Slash' })] : [H(1.3, 1, { n: 3, aoe: true })] }), note: 'One use is the full 3 hit combo. The third hit exposes for the next combo.' },
    { id: 'whirlwind', name: 'Whirlwind', slot: 'secondary', calc: onCd(2.5, H(2, 1, { n: 2, aoe: true })) },
    { id: 'rising-thunder', name: 'Rising Thunder', slot: 'secondary', calc: onCd(2.5, H(5.5, 1, { aoe: true })) },
    { id: 'blinding-assault', name: 'Blinding Assault', slot: 'utility', calc: onCd(8, H(3, 1, { n: 3, aoe: true })), note: 'All three dashes connect.' },
    { id: 'focused-assault', name: 'Focused Assault', slot: 'utility', calc: onCd(8, H(7, 1, { aoe: true })) },
    { id: 'eviscerate', name: 'Eviscerate', slot: 'special', calc: c => ({ cycle: Math.max(c.cd(6), 1.3), hits: [H(1.1, 1, { n: 7 * c.as })] }), note: 'Hit count scales with attack speed.' },
    { id: 'slicing-winds', name: 'Slicing Winds', slot: 'special', calc: c => ({ cycle: c.cd(6), hits: [H(1, 1, { n: 8, others: 8 * Math.min(2, c.enemies - 1) })] }), note: 'Attacks up to 3 enemies.' },
  ],
  rex: [
    { id: 'directive-inject', name: 'DIRECTIVE: Inject', slot: 'primary', calc: every(0.6, H(0.8, 0.5, { n: 3 })) },
    { id: 'directive-drill', name: 'DIRECTIVE: Drill', slot: 'secondary', calc: onCd(6, H(0.9, 0.5, { n: 16, aoe: true })) },
    { id: 'seed-barrage', name: 'Seed Barrage', slot: 'secondary', calc: onCd(0.5, H(4.5, 1, { aoe: true })), note: 'Costs health per cast, so this rate cannot be held forever.' },
    { id: 'bramble-volley', name: 'Bramble Volley', slot: 'utility', calc: onCd(5.5, H(5.5, 0.5, { aoe: true })) },
    { id: 'directive-harvest', name: 'DIRECTIVE: Harvest', slot: 'special', calc: onCd(6, H(3.3, 1)) },
    { id: 'tangling-growth', name: 'Tangling Growth', slot: 'special', calc: onCd(12, H(2, 1, { label: 'Impact' }), H(2, 0, { aoe: true, label: 'Pull' })) },
  ],
  loader: [
    { id: 'knuckleboom', name: 'Knuckleboom', slot: 'primary', calc: every(0.6, H(3.2, 1, { aoe: true })) },
    { id: 'spiked-fist', name: 'Spiked Fist', slot: 'secondary', calc: onCd(5, H(3.2, 1)) },
    { id: 'charged-gauntlet', name: 'Charged Gauntlet', slot: 'utility', params: [slider('velocity', 'Impact speed (m/s)', 20, 400, 90, { step: 5 })],
      calc: c => ({ cycle: Math.max(c.cd(5), 2.5 / c.as), hits: [H(0.3 * c.p.velocity, 1, { aoe: true })] }), note: 'Deals 30% damage per m/s. A full charge from standing is 90 m/s (2700%).' },
    { id: 'thunder-gauntlet', name: 'Thunder Gauntlet', slot: 'utility', params: [slider('thunderVelocity', 'Impact speed (m/s)', 20, 400, 70, { step: 5 })],
      calc: c => ({ cycle: c.cd(5), hits: [H(0.3 * c.p.thunderVelocity, 1, { label: 'Punch' }), H(9, 0.5, { n: 0, others: c.enemies - 1, electric: true, label: 'Cone' })] }), note: 'Base punch is 70 m/s (2100%). The 900% cone hits the enemies behind.' },
    { id: 'm551-pylon', name: 'M551 Pylon', slot: 'special', calc: c => ({ cycle: c.cd(20), hits: [H(1, 0.5, { n: 14, others: 14 * Math.min(5, c.enemies - 1), electric: true })] }), note: 'Zaps 14 times, up to 6 enemies each time.' },
    { id: 'thunderslam', name: 'Thunderslam', slot: 'special', calc: onCd(8, H(20, 1, { aoe: true })) },
  ],
  acrid: [
    { id: 'vicious-wounds', name: 'Vicious Wounds', slot: 'primary', calc: every(1.5, H(2, 1, { n: 2, aoe: true, label: 'Slash' }), H(4, 1, { aoe: true, label: 'Third hit' })), approx: 'Swing speed is not documented; assumes 0.5 s per swing.', note: 'One use is the full 3 hit combo.' },
    { id: 'neurotoxin', name: 'Neurotoxin', slot: 'secondary', calc: onCd(2, H(2.4, 1, { poison: true, aoe: true })) },
    { id: 'ravenous-bite', name: 'Ravenous Bite', slot: 'secondary', calc: onCd(2, H(3.2, 1, { poison: true, slayer: true })) },
    { id: 'caustic-leap', name: 'Caustic Leap', slot: 'utility', calc: onCd(6, H(3.2, 1, { poison: true, aoe: true, label: 'Landing' }), H(0.25, 0.1, { n: 20, aoe: true, label: 'Acid pool' })), note: 'Assumes the target stays in the acid for 10 s.' },
    { id: 'frenzied-leap', name: 'Frenzied Leap', slot: 'utility', calc: c => ({ cycle: Math.max(0.5, c.cd(10) - 2 * c.enemies), hits: [H(5.5, 1, { aoe: true })] }), note: 'Cooldown drops 2 s per enemy hit.' },
    { id: 'epidemic', name: 'Epidemic', slot: 'special', calc: onCd(10, H(1, 1, { poison: true, aoe: true })) },
    { id: 'cloying-breath', name: 'Cloying Breath', slot: 'special', calc: onCd(12, H(0.6, 0.4, { n: 26, poison: true, aoe: true })), note: 'Assumes the target stays in the cloud for 6.5 s.' },
  ],
  captain: [
    { id: 'vulcan-shotgun', name: 'Vulcan Shotgun', slot: 'primary', params: [toggle('chargeShotgun', 'Charge every shot', false)],
      calc: c => ({ cycle: (c.p.chargeShotgun ? 1.2 : 1) / c.as, hits: [H(1.2, 0.75, { n: 8 })] }), note: 'Assumes all 8 pellets land.' },
    { id: 'power-tazer', name: 'Power Tazer', slot: 'secondary', calc: onCd(6, H(1, 1, { electric: true })) },
    { id: 'orbital-probe', name: 'Orbital Probe', slot: 'utility', calc: onCd(11, H(10, 1, { n: 3, aoe: true })) },
    { id: 'ogm-72-diablo-strike', name: "OGM-72 'DIABLO' Strike", slot: 'utility', calc: onCd(40, H(400, 1, { aoe: true })), note: 'Lands 20 s after the call. Sweet spot falloff.' },
  ],
  railgunner: [
    { id: 'xqr-smart-round-system', name: 'XQR Smart Round System', slot: 'primary', calc: every(0.25, H(1, 1, { crit: 'never' })) },
    { id: 'm99', icon: 'm99', name: 'M99 Sniper', slot: 'secondary', params: [toggle('weakPoint', 'Hitting weak points', true), toggle('reload', 'Perfect reloads', true)],
      calc: c => ({ cycle: 0.349 + (c.p.reload ? 0.5 : 2) / c.as, hits: [H(c.p.reload ? 15 : 10, 1, { crit: c.p.weakPoint ? 'always' : 'never', aoe: true })] }), note: 'A perfect reload adds 500% to the next shot.' },
    { id: 'hh44', icon: 'hh44', name: 'HH44 Marksman', slot: 'secondary', params: [toggle('weakPoint', 'Hitting weak points', true)],
      calc: c => ({ cycle: 0.5 / c.as, hits: [H(4, 1, { crit: c.p.weakPoint ? 'always' : 'never', aoe: true })] }) },
    { id: 'supercharge', name: 'Supercharge', slot: 'special', params: [toggle('weakPoint', 'Hitting weak points', true), toggle('reload', 'Perfect reloads', true)],
      calc: c => ({ cycle: c.cd(15) + 5 / c.as, hits: [H((c.p.reload ? 45 : 40) * (c.p.weakPoint ? 1.5 : 1), 3, { crit: c.p.weakPoint ? 'always' : 'never', aoe: true })] }), note: 'Weapons go offline for 5 s after the shot, then the cooldown runs.' },
    { id: 'cryocharge', name: 'Cryocharge', slot: 'special', params: [toggle('weakPoint', 'Hitting weak points', true), toggle('reload', 'Perfect reloads', true)],
      calc: c => ({ cycle: c.cd(15), hits: [H(c.p.reload ? 25 : 20, 1.5, { crit: c.p.weakPoint ? 'always' : 'never', aoe: true })] }) },
  ],
  'void-fiend': [
    { id: 'drown', name: 'Drown', slot: 'primary', calc: every(0.6, H(3, 1)) },
    { id: 'corrupted-drown', name: 'Corrupted Drown', slot: 'primary', calc: every(1 / 8, H(2.5, 0.625, { aoe: true })) },
    { id: 'flood', name: 'Flood', slot: 'secondary', calc: c => ({ cycle: c.cd(4) + 1 / c.as, hits: [H(11, 1, { aoe: true })] }), note: 'Fully charged. The cooldown starts once charged.' },
    { id: 'corrupted-flood', name: 'Corrupted Flood', slot: 'secondary', calc: onCd(4, H(11, 1, { aoe: true })) },
  ],
  seeker: [
    { id: 'spirit-punch', name: 'Spirit Punch', slot: 'primary', calc: c => ({ cycle: 2.06 / c.as, hits: [H(2.5, 1, { n: 2, aoe: true, label: 'Punch' }), H(3.5 + 0.5 * c.p[TRANQ], 1, { aoe: true, label: 'Third hit' })] }), note: 'One use is the full 3 hit combo.' },
    { id: 'unseen-hand', name: 'Unseen Hand', slot: 'secondary', calc: onCd(6, H(7.5, 1, { aoe: true })) },
    { id: 'soul-spiral', name: 'Soul Spiral', slot: 'secondary', calc: c => ({ cycle: c.cd(7), hits: [H(1.5, 1, { n: 10 + 2 * c.p[TRANQ], label: 'Orb hit' }), H(3, 1, { label: 'Last hit' })] }), approx: 'Orbs per cast are not documented; this counts one orb spending all of its hits.' },
    { id: 'sojourn', name: 'Sojourn', slot: 'utility', params: [slider('sojournTime', 'Seconds in flight', 0, 10, 3)],
      calc: c => ({ cycle: c.cd(8) + c.p.sojournTime, hits: [H(5 + 5 * c.p.sojournTime, 1, { aoe: true })] }) },
    { id: 'reprieve', name: 'Reprieve', slot: 'utility', params: [slider('reprieveTime', 'Seconds in flight', 0, 10, 2)],
      calc: c => ({ cycle: c.cd(9), hits: [H(1 + 0.5 * c.p.reprieveTime, 1, { n: 8 + c.p[TRANQ], aoe: true })] }), note: 'Assumes the target stays in the cyclone.' },
    { id: 'meditate', name: 'Meditate', slot: 'special', calc: c => ({ cycle: c.cd(14), hits: [H(3 + 2 * c.p[TRANQ], 0.8, { aoe: true })] }) },
    { id: 'palm-blast', name: 'Palm Blast', slot: 'special', calc: c => ({ cycle: Math.max(c.cd(12), 0.7 / c.as), hits: [H(7 + 2.5 * c.p[TRANQ], 1, { aoe: true })] }), note: 'Fully charged.' },
  ],
  'false-son': [
    { id: 'club-of-the-forsaken', name: 'Club of the Forsaken', slot: 'primary', calc: every(1, H(4.5, 1, { aoe: true })) },
    { id: 'club-slam', icon: 'club-of-the-forsaken', name: 'Club Slam', slot: 'primary', calc: every(1.3, H(10, 1, { aoe: true })), note: 'Fully charged slam, charge time only.' },
    { id: 'lunar-spikes', name: 'Lunar Spikes', slot: 'secondary', calc: onCd(4, H(2, 1)) },
    { id: 'lunar-stakes', name: 'Lunar Stakes', slot: 'secondary', calc: onCd(11, H(3, 1, { aoe: true, label: 'Stake' }), H(1.5, 1, { aoe: true, electric: true, label: 'Lightning' })) },
    { id: 'step-of-the-brothers', name: 'Step of the Brothers', slot: 'utility', calc: onCd(8, H(2, 1, { aoe: true })) },
    { id: 'meridians-will', name: "Meridian's Will", slot: 'utility', calc: onCd(10, H(1.5, 0, { aoe: true, electric: true })) },
    { id: 'laser-of-the-father', name: 'Laser of the Father', slot: 'special', calc: c => ({ cycle: Math.max(c.cd(15), 1.4 / c.as + 4), hits: [H(1.75, 0.45, { n: 40 * c.as })] }), note: 'Full charge, 4 s of firing at base Growth.' },
    { id: 'laser-burst', name: 'Laser Burst', slot: 'special', calc: onCd(8, H(12.5, 1, { aoe: true })) },
  ],
  chef: [
    { id: 'dice', name: 'Dice', slot: 'primary', params: [toggle('heldDice', 'Hold for charged recall', true)],
      calc: c => ({ cycle: 1 / c.as, hits: [H(2, 1, { aoe: true, label: 'Throw' }), c.p.heldDice ? H(4, 1.5, { aoe: true, label: 'Charged recall' }) : H(2, 1, { aoe: true, label: 'Recall' })] }), approx: 'Throw rate is not documented; assumes one cleaver per second.' },
    { id: 'sear', name: 'Sear', slot: 'secondary', calc: c => ({ cycle: c.cd(6), hits: [H(0.55, 1, { n: 10 * c.as, ignite: 1, aoe: true })] }), note: 'Hit count scales with attack speed.' },
    { id: 'ice-box', name: 'Ice Box', slot: 'secondary', calc: onCd(5, H(1.5, 1, { n: 3, aoe: true })) },
    { id: 'roll', name: 'Roll', slot: 'utility', params: [slider('rollCharge', 'Charge level', 0, 3, 3)],
      calc: c => ({ cycle: c.cd(8), hits: [H(3 + c.p.rollCharge, 1, { aoe: true })] }) },
    { id: 'oil-spill', name: 'Oil Spill', slot: 'utility', params: [slider('oilBounces', 'Slams', 1, 4, 4)], calc: c => ({ cycle: c.cd(10), hits: [H(2, 1, { n: c.p.oilBounces, aoe: true })] }) },
    { id: 'glaze', name: 'Glaze', slot: 'special', calc: onCd(12, H(2.5, 1, { n: 7 })) },
    { id: 'yes-chef', name: 'Yes, CHEF!', slot: 'special', calc: onCd(10, H(4, 1, { ignite: 1, aoe: true })), note: 'The blast only, with Sear equipped. Boosted skills are listed below.' },
    { id: 'boosted-dice', name: 'Boosted Dice', slot: 'boosted', calc: onCd(10, H(4, 2.25, { n: 2, aoe: true })), note: 'One of the 16 cleavers hitting on the way out and back. Limited by the Yes, CHEF! cooldown.' },
    { id: 'boosted-sear', name: 'Boosted Sear', slot: 'boosted', calc: c => ({ cycle: c.cd(10), hits: [H(7, 1, { n: 3, aoe: true, label: 'Fireballs' }), H(0.55, 1, { n: 10 * c.as, ignite: 1, aoe: true, label: 'Flames' })] }), note: 'Limited by the Yes, CHEF! cooldown.' },
    { id: 'boosted-ice-box', name: 'Boosted Ice Box', slot: 'boosted', calc: onCd(10, H(15, 1, { aoe: true })), note: 'Limited by the Yes, CHEF! cooldown.' },
  ],
  operator: [
    { id: 'h3-11-ocr-custom', name: 'H3-11 OCR Custom', slot: 'primary', params: [slider('pistolCharges', 'Charges per shot', 1, 4, 1)],
      calc: c => ({ cycle: c.p.pistolCharges === 1 ? 1 / 3 / c.as : c.cd(0.5 * c.p.pistolCharges / c.as), hits: [H(1.5 * c.p.pistolCharges, 1)] }), note: 'Rapid fire at 1 charge, 600% shots at 4.' },
    { id: 'cmd-swarm', name: 'CMD-SWARM', slot: 'secondary', params: [slider('drones', 'Drones commanded', 1, 12, 2)],
      calc: c => ({ cycle: c.cd(3), hits: [H(4.5, 1, { n: c.p.drones, ignite: c.pc })] }), note: 'Assumes every drone is sent at the target each time.' },
    { id: 'firewall', name: 'FIREWALL', slot: 'utility', calc: onCd(8, H(6, 1, { aoe: true })), note: 'Fully charged.' },
    { id: 'ejection-core', name: 'Ejection Core', slot: 'special', calc: onCd(8, H(3, 1, { aoe: true })), note: 'Nano Bug extra damage is not counted.' },
    { id: 'amp-core', name: 'Amp Core', slot: 'special', params: [slider('ampStored', 'Stored damage (%)', 300, 2000, 2000, { step: 100 })],
      calc: c => ({ cycle: c.cd(8), hits: [H(c.p.ampStored / 100, 1, { aoe: true })] }) },
  ],
  drifter: [
    { id: 'blunt-force', name: 'Blunt Force', slot: 'primary', calc: every(1.5, H(1.7, 1, { n: 2, aoe: true, label: 'Bash' }), H(3.5, 1, { aoe: true, label: 'Third hit' })), approx: 'Swing speed is not documented; assumes 0.5 s per swing.', note: 'One use is the full 3 hit combo.' },
    { id: 'cleanup', name: 'Cleanup', slot: 'secondary', calc: onCd(6, H(1, 1, { n: 4 })), note: 'Debris only; the random bag object is not counted.' },
    { id: 'junk-cube', name: 'Junk Cube', slot: 'secondary', calc: onCd(8, H(4, 1, { n: 2, aoe: true, label: 'Slam + launch' }), H(8, 1, { aoe: true, label: 'Explosion' })), note: 'Slam, one launch into the target, then the explosion.' },
    { id: 'bludgeon', name: 'Bludgeon', slot: 'utility', calc: every(0.5, H(2.8, 1, { aoe: true })), approx: 'Swing speed is not documented; assumes 0.5 s. Mass bonus is not counted.' },
    { id: 'tornado-slam', name: 'Tornado Slam', slot: 'utility', calc: onCd(8, H(2.2, 1, { n: 14, aoe: true, label: 'Spin' }), H(6, 1, { aoe: true, label: 'Slam' })), note: 'Assumes the target is hit by all 14 spins.' },
    { id: 'tinker', name: 'Tinker', slot: 'special', calc: onCd(30, H(1, 1, { aoe: true })) },
  ],
  enforcer: [
    { id: 'trenchbroom', name: 'Trenchbroom', slot: 'primary', calc: c => ({ cycle: mag(c, 6, 0.7, 0.3, 2.4), hits: [H(3.5, 1, { n: 5, label: 'Slug' }), H(3.5, 1, { crit: 'always', label: 'Tracer' })] }), note: 'One use is a full 6 shell magazine. The last shell always crits.' },
    { id: 'trenchbroom-defensive-stance', name: 'Trenchbroom (Stance)', icon: 'trenchbroom', slot: 'primary', calc: c => ({ cycle: mag(c, 9, 0.333, 0.69, 3.6), hits: [H(0.7, 0.7, { n: 48, aoe: true, label: 'Pellet' }), H(0.7, 0.7, { n: 6, crit: 'always', aoe: true, label: 'Tracer pellet' })] }), note: 'One use is a full 9 shell magazine in Defensive Stance.' },
    { id: 'shrapnel-grenade', name: 'Shrapnel Grenade', slot: 'primary', calc: c => ({ cycle: mag(c, 3, 0.8, 0.6, 2.4), hits: [H(5, 1, { n: 3, aoe: true })] }), note: 'One use is all 3 grenades.' },
    { id: 'shrapnel-grenade-defensive-stance', name: 'Shrapnel Grenade (Stance)', icon: 'shrapnel-grenade', slot: 'primary', calc: c => ({ cycle: mag(c, 5, 0.65, 0.8, 5), hits: [H(3, 0.7, { n: 15, aoe: true })] }), note: 'One use is all 5 cluster grenades.' },
    { id: 'steel-protection', name: 'Steel Protection', slot: 'secondary', calc: onCd(4, H(3, 1, { aoe: true })), note: 'Shield bash only; reflected damage is not counted.' },
    { id: 'surge-protection', name: 'Surge Protection', slot: 'secondary', calc: onCd(6, H(2.5, 1, { aoe: true })), note: 'Base explosion; consumed shield and barrier add flat damage.' },
    { id: 'shield-tackle', name: 'Shield Tackle', slot: 'utility', calc: onCd(6, H(1.5, 1, { aoe: true })) },
    { id: 'ripcord', name: 'Ripcord', slot: 'utility', calc: onCd(8, H(3, 1, { aoe: true })) },
    { id: 'rally-point', name: 'Rally Point', slot: 'special', calc: onCd(24, H(4, 1, { aoe: true })) },
    { id: 'crash-point', name: 'Crash Point', slot: 'special', calc: onCd(7, H(7, 1, { aoe: true })) },
  ],
  acolyte: [
    { id: 'blade-slice', name: 'Blade Slice', slot: 'primary', calc: every(0.75, H(1.5, 0.7, { aoe: true })) },
    { id: 'quickstrike', icon: 'blade-slice', name: 'Quickstrike', slot: 'primary', calc: c => ({ cycle: 8 / c.as, hits: [H(2, 0.7, { n: 3 * c.as, aoe: true })] }), note: 'Limited by the 8 s charge time. Hit count scales with attack speed.' },
    { id: 'bola-throw', name: 'Bola Throw', slot: 'secondary', calc: c => ({ cycle: c.cd(7), hits: [H(2, 1, { others: Math.min(4, c.enemies - 1) })] }) },
    { id: 'soul-jar', name: 'Soul Jar', slot: 'secondary', calc: onCd(6, H(1.5, 1, { aoe: true, label: 'Jar' }), H(4, 0, { dot: true, aoe: true, label: 'Haunt (8 s)' })) },
    { id: 'blade-sling', name: 'Blade Sling', slot: 'utility', calc: onCd(7.5, H(0.4, 1, { n: 40, aoe: true, label: 'Glaive' }), H(3, 1, { aoe: true, label: 'Blade Dash' })), note: 'Assumes the glaive stays on the target for its full 8 s.' },
    { id: 'javelin', name: 'Javelin', slot: 'utility', calc: onCd(7.5, H(4, 1, { aoe: true, label: 'Explosion' }), H(3, 1, { aoe: true, label: 'Blade Dash' })) },
    { id: 'sacrifice', name: 'Sacrifice', slot: 'special', calc: onCd(10, H(10, 1)) },
  ],
  heretic: [],
};

// Lunar "heresy" items replace a skill slot on whoever holds them.
export const HERESY_SKILLS = [
  { id: 'hungering-gaze', name: 'Hungering Gaze', slot: 'primary', item: 'visions-of-heresy',
    calc: c => { const n = c.heresy['visions-of-heresy'], shots = 12 * n; return { cycle: 0.1 * shots / c.as + c.cd(2 * n), hits: [H(0.05, 0.1, { n: shots, label: 'Shard' }), H(1.2, 1, { n: shots, label: 'Detonation' })] }; },
    approx: 'Fire rate is not documented; assumes 10 shards per second.', note: 'One use is a full set of charges.' },
  { id: 'slicing-maelstrom', name: 'Slicing Maelstrom', slot: 'secondary', item: 'hooks-of-heresy',
    calc: c => ({ cycle: c.cd(5 * c.heresy['hooks-of-heresy']), hits: [H(1.75, 0.2, { n: 16, aoe: true, label: 'Maelstrom' }), H(7, 1, { aoe: true, label: 'Explosion' })] }) },
  { id: 'ruin', name: 'Ruin', slot: 'special', item: 'essence-of-heresy', params: [slider('ruinStacks', 'Ruin stacks detonated', 0, 200, 30)],
    calc: c => ({ cycle: c.cd(8 * c.heresy['essence-of-heresy']), hits: [H(3 + 1.2 * c.p.ruinStacks, 1)] }) },
];

// Equipment that deals damage, treated like one more skill.
export const EQUIPMENT_SKILLS = [
  { id: 'disposable-missile-launcher', name: 'Disposable Missile Launcher', calc: onCd(45, H(3, 1, { n: 12, missile: true })) },
  { id: 'glowing-meteorite', name: 'Glowing Meteorite', calc: onCd(140, H(6, 1)), lunar: true, note: 'Damage of a single blast hitting the target.' },
  { id: 'molotov-6-pack', name: 'Molotov (6-Pack)', calc: onCd(45, H(5, 1, { n: 6, ignite: 1, aoe: true })), note: 'Six direct hits; fire pools are not counted.' },
  { id: 'preon-accumulator', name: 'Preon Accumulator', calc: onCd(140, H(40, 1, { aoe: true, electric: true })), note: 'Detonation only.' },
  { id: 'remote-caffeinator', name: 'Remote Caffeinator', calc: onCd(60, H(20, 1, { aoe: true })) },
  { id: 'royal-capacitor', name: 'Royal Capacitor', calc: onCd(20, H(30, 1, { electric: true })) },
  { id: 'sawmerang', name: 'Sawmerang', calc: onCd(45, H(4, 1, { n: 6, aoe: true })), note: 'Three blades hitting out and back.' },
  { id: 'volcanic-egg', name: 'Volcanic Egg', calc: onCd(30, H(5, 1, { aoe: true, label: 'Impact' }), H(8, 1, { aoe: true, label: 'Detonation' })) },
  // Buff equipment: handled as conditions in effects.js, listed so it can be picked.
  { id: 'ocular-hud', name: 'Ocular HUD', buff: true, about: '+100% crit chance for 8 s (60 s cooldown).' },
  { id: 'spinel-tonic', name: 'Spinel Tonic', buff: true, lunar: true, about: 'Damage x2 and attack speed x1.7 for 20 s (60 s cooldown).' },
  { id: 'gorags-opus', name: "Gorag's Opus", buff: true, about: '+100% attack speed for 7 s (45 s cooldown).' },
];

// Options that belong to the survivor rather than one skill.
export const SURVIVOR_OPTIONS = {
  bandit: [toggle('backstab', 'Attacking from behind (always crits)', false)],
  rex: [toggle('weakened', 'Target weakened (-30 armor)', true)],
  chef: [toggle('weakened', 'Target weakened by Glaze (-30 armor)', false)],
  acrid: [{ id: 'toxin', label: 'Passive', options: [['poison', 'Poison'], ['blight', 'Blight']], def: 'poison' }],
  seeker: [slider(TRANQ, 'Tranquility', 0, 7, 3)],
  'false-son': [slider('spikesHeld', 'Unused Lunar Spikes (+5% attack speed each)', 0, 20, 4), slider('lunarRuin', 'Lunar Ruin on target (+10% each)', 0, 30, 0)],
  drifter: [slider('redScrap', 'Red scrap carried (+30% attack speed each)', 0, 10, 0)],
  acolyte: [slider('recoverable', 'Attack speed from passive (%)', 0, 200, 25, { step: 5 })],
};

export const SLOTS = ['primary', 'secondary', 'utility', 'special', 'boosted', 'equipment'];
