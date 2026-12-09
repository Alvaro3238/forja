'use strict';
// Forja para iPhone: web app instalable desde Safari. Los datos se guardan
// solo en el móvil. Misma lógica que la app Flutter: doble progresión,
// 1RM estimado (Epley), ~10 series semanales por músculo, racha con comodín.
(() => {
  // ---------- Utilidades ----------
  const $ = (s, el = document) => el.querySelector(s);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const EX = Object.fromEntries(EXERCISES.map((e) => [e.id, e]));
  const exOf = (id) => EX[id] || { id, name: id, primary: 'core', secondary: [], equipment: '-', cues: [], mistakes: [] };
  const MONTHS = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  const WD = ['dom', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb'];
  const DAY = 864e5;
  const dayKey = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  const parseKey = (k) => { const [y, m, d] = k.split('-').map(Number); return new Date(y, m - 1, d); };
  const startOfDay = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate());
  const addDays = (d, n) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n);
  const weekStart = (d) => addDays(startOfDay(d), -((d.getDay() + 6) % 7));
  const fmtDate = (t) => { const d = new Date(t); return `${WD[d.getDay()]} ${d.getDate()} ${MONTHS[d.getMonth()]}`; };
  const fmtShort = (t) => { const d = new Date(t); return `${d.getDate()} ${MONTHS[d.getMonth()]}`; };
  const fmtKg = (v) => (Math.round(v * 100) / 100).toString().replace('.', ',');
  const parseNum = (s) => { const v = parseFloat(String(s).trim().replace(',', '.')); return Number.isFinite(v) ? v : null; };
  const fmtDur = (ms) => { const m = Math.max(0, Math.round(ms / 60000)); return m >= 60 ? `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, '0')} min` : `${m} min`; };
  const fmtClock = (s) => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  const e1rm = (w, r) => (!w || !r || w <= 0 || r <= 0 || r > 12) ? null : (r === 1 ? w : w * (1 + r / 30));
  const roundTo = (v, step) => Math.round(v / step) * step;
  const isIOS = /iPhone|iPad|iPod/.test(navigator.userAgent);
  const standalone = window.navigator.standalone === true || matchMedia('(display-mode: standalone)').matches;

  // ---------- Datos (solo en el móvil) ----------
  const KEY = 'forja.v1';
  const fresh = () => ({ v: 1, settings: { setup: false, plan: 'casa4', next: 0, placeAsked: true, dbMax: 5 }, sessions: [], weights: [], seen: [] });
  function load() {
    try { const d = JSON.parse(localStorage.getItem(KEY)); if (d && d.v === 1) return d; } catch (_) {}
    return fresh();
  }
  let db = load();
  if (db.settings.dbMax == null) db.settings.dbMax = 5;
  // Los primeros planes eran de gimnasio. Si aún no has entrenado con ellos,
  // la app te vuelve a enseñar la bienvenida para que elijas un plan en casa.
  if (!db.settings.placeAsked) {
    db.settings.placeAsked = true;
    const p0 = PLANS.find((p) => p.id === db.settings.plan);
    if ((!p0 || p0.place !== 'casa') && !db.sessions.some((x) => x.end)) { db.settings.setup = false; db.settings.plan = 'casa4'; }
    try { localStorage.setItem(KEY, JSON.stringify(db)); } catch (_) {}
  }
  function save() {
    try { localStorage.setItem(KEY, JSON.stringify(db)); }
    catch (_) { toast('⚠️', 'No se pudo guardar', 'El almacenamiento del móvil está lleno.'); }
  }
  try { navigator.storage && navigator.storage.persist && navigator.storage.persist(); } catch (_) {}

  // ---------- Háptica y sonido ----------
  function haptic() { try { $('#hap input').click(); } catch (_) {} }
  let audio = null;
  function unlockAudio() {
    if (audio) return;
    try { audio = new (window.AudioContext || window.webkitAudioContext)(); } catch (_) {}
  }
  function beep() {
    if (!audio) return;
    try {
      [0, 0.25].forEach((t) => {
        const o = audio.createOscillator(); const g = audio.createGain();
        o.frequency.value = 880; o.connect(g); g.connect(audio.destination);
        const at = audio.currentTime + t;
        g.gain.setValueAtTime(0.0001, at); g.gain.exponentialRampToValueAtTime(0.3, at + 0.02);
        g.gain.exponentialRampToValueAtTime(0.0001, at + 0.18);
        o.start(at); o.stop(at + 0.2);
      });
    } catch (_) {}
  }

  // ---------- Plan y sugerencias ----------
  const plan = () => PLANS.find((p) => p.id === db.settings.plan) || PLANS[0];
  const goal = () => plan().days.length;
  const finished = () => db.sessions.filter((s) => s.end).sort((a, b) => b.start - a.start);
  const active = () => db.sessions.find((s) => !s.end);
  const increment = (ex) => (ex.lower && ex.compound) ? 5 : (ex.equipment === 'Mancuernas' ? (ex.compound ? 2 : 1) : 2.5);
  const restOf = (item) => item.rest || (exOf(item.ex).compound ? 150 : 90);

  function lastSets(exId) {
    for (const s of finished()) {
      const sets = s.sets.filter((x) => x.ex === exId && x.done);
      if (sets.length) return sets;
    }
    return [];
  }

  function suggest(item) {
    const ex = exOf(item.ex);
    const unit = ex.timed ? 's' : 'reps';
    const last = lastSets(item.ex);
    const homeDb = atHome() && ex.equipment === 'Mancuernas' && db.settings.dbMax;
    if (!last.length) {
      if (homeDb) return { kg: db.settings.dbMax, text: `Con tus mancuernas de ${fmtKg(db.settings.dbMax)} kg: para cuando te queden 1–2 repeticiones.` };
      return { kg: null, text: ex.bodyweight ? 'Primera vez: las que puedas con buena técnica.' : 'Primera vez: un peso con el que te sobren 2–3 reps.' };
    }
    const top = Math.max(...last.map((s) => s.kg || 0));
    const atTop = last.filter((s) => (s.kg || 0) === top);
    const minReps = Math.min(...atTop.map((s) => s.reps || 0));
    const allTop = atTop.length >= item.sets && atTop.every((s) => (s.reps || 0) >= item.max);
    const target = Math.min(item.max, Math.max(item.min, minReps + 1));
    if (ex.bodyweight && top <= 0) {
      return allTop
        ? { kg: null, text: `Hiciste ${item.max} en todas: añade lastre o una variante más difícil.` }
        : { kg: null, text: `Busca ${target} ${unit} por serie.` };
    }
    if (allTop) {
      const next = top + increment(ex);
      if (homeDb && next > db.settings.dbMax) {
        return { kg: top, text: `¡Rango completo! Ahora baja cada repetición en 3 s con pausa abajo: cuesta más con el mismo peso.` };
      }
      if (ex.equipment === 'Gomas') return { kg: null, text: 'Rango completo: usa una goma más dura o sepárate más del anclaje.' };
      return { kg: next, up: true, text: `¡Subes a ${fmtKg(next)} kg! Completaste todas las series.` };
    }
    return { kg: top, text: `Mantén ${fmtKg(top)} kg y busca ${target} ${unit}.` };
  }

  // ---------- Estadísticas ----------
  function doneSets() {
    const out = [];
    for (const s of finished().slice().reverse()) {
      for (const x of s.sets) if (x.done) out.push({ set: x, date: s.start, sid: s.id });
    }
    return out;
  }
  // En casa, con mancuernas fijas o tu propio cuerpo, se progresa sumando
  // repeticiones: esa es la marca. En el gimnasio, el 1RM estimado.
  const atHome = () => plan().place === 'casa';
  const repsMode = (ex) => ex.bodyweight || ex.timed || (atHome() && (ex.equipment === 'Mancuernas' || ex.equipment === 'Gomas'));
  const unitOf = (ex) => (repsMode(ex) ? (ex.timed ? 's' : 'reps') : 'kg');
  const score = (x) => (repsMode(exOf(x.ex)) ? (x.reps > 0 ? x.reps : null) : e1rm(x.kg, x.reps));
  const fmtScore = (ex, v) => `${fmtKg(repsMode(ex) ? Math.round(v) : Math.round(v * 10) / 10)} ${unitOf(ex)}`;
  function bestE1rm(exId, excludeSid) {
    let best = 0;
    for (const d of doneSets()) {
      if (d.sid === excludeSid || d.set.ex !== exId) continue;
      const v = score(d.set);
      if (v && v > best) best = v;
    }
    return best || null;
  }
  function e1rmSeries(exId) {
    const by = new Map();
    for (const d of doneSets()) {
      if (d.set.ex !== exId) continue;
      const v = score(d.set);
      if (!v) continue;
      const p = by.get(d.sid);
      if (!p || v > p.y) by.set(d.sid, { x: d.date, y: v });
    }
    return [...by.values()].sort((a, b) => a.x - b.x);
  }
  function prEvents() {
    const best = {}; const ev = [];
    for (const s of finished().slice().reverse()) {
      const sb = {};
      for (const x of s.sets) {
        if (!x.done) continue;
        const v = score(x);
        if (v && v > (sb[x.ex] || 0)) sb[x.ex] = v;
      }
      for (const [id, v] of Object.entries(sb)) {
        if (best[id] && v > best[id]) ev.push({ date: s.start, ex: id, v, prev: best[id] });
        if (!best[id] || v > best[id]) best[id] = v;
      }
    }
    return ev;
  }
  function weeklySets(now = new Date()) {
    const start = weekStart(now).getTime();
    const out = Object.fromEntries(Object.keys(MUSCLES).map((m) => [m, 0]));
    for (const d of doneSets()) {
      if (d.date < start) continue;
      const ex = exOf(d.set.ex);
      out[ex.primary] += 1;
      for (const m of ex.secondary) out[m] += 0.5;
    }
    return out;
  }
  const sessionsThisWeek = (now = new Date()) => finished().filter((s) => s.start >= weekStart(now).getTime()).length;

  // Racha: semanas seguidas cumpliendo el plan. Un comodín al mes salva una
  // semana floja si la anterior se cumplió. La semana en curso no la rompe.
  function streak(now = new Date()) {
    const counts = {};
    let earliest = null;
    for (const s of finished()) {
      const k = dayKey(weekStart(new Date(s.start)));
      counts[k] = (counts[k] || 0) + 1;
      if (!earliest || k < earliest) earliest = k;
    }
    const met = (w) => (counts[dayKey(w)] || 0) >= goal();
    const mk = (w) => `${w.getFullYear()}-${w.getMonth()}`;
    const used = new Set();
    let n = 0; let w = weekStart(now);
    if (met(w)) n++;
    w = addDays(w, -7);
    while (earliest && dayKey(w) >= earliest) {
      if (met(w)) n++;
      else if (!used.has(mk(w)) && met(addDays(w, -7))) { used.add(mk(w)); n++; }
      else break;
      w = addDays(w, -7);
    }
    return { weeks: n, joker: !used.has(mk(weekStart(now))) };
  }
  function daysOff(now = new Date()) {
    const f = finished();
    if (!f.length) return null;
    return Math.round((startOfDay(now) - startOfDay(new Date(f[0].start))) / DAY);
  }

  // Hitos.
  const mainLifts = () => (atHome() ? ['dominadas', 'flexiones', 'bulgara', 'sentadilla_silla'] : ['press_banca', 'sentadilla', 'pm_convencional', 'press_militar']);
  function milestones() {
    const got = []; const next = [];
    const f = finished().slice().reverse();
    for (const n of [1, 5, 10, 25, 50, 100, 200]) {
      if (f.length >= n) got.push({ id: `ses_${n}`, icon: '🔥', title: n === 1 ? 'Primer entreno' : `${n} entrenos`, date: f[n - 1].start });
      else { next.push({ title: `${n} entrenos`, cur: f.length, target: n }); break; }
    }
    const st = streak().weeks;
    for (const n of [2, 4, 8, 12, 26, 52]) {
      if (st >= n) got.push({ id: `racha_${n}`, icon: '📅', title: `${n} semanas seguidas`, date: Date.now() });
      else { next.push({ title: `${n} semanas seguidas`, cur: st, target: n }); break; }
    }
    const prs = prEvents();
    for (const n of [1, 10, 25, 50, 100]) {
      if (prs.length >= n) got.push({ id: `pr_${n}`, icon: '🏆', title: n === 1 ? 'Primer récord' : `${n} récords`, date: prs[n - 1].date });
      else { next.push({ title: `${n} récords`, cur: prs.length, target: n }); break; }
    }
    for (const id of mainLifts()) {
      const s = e1rmSeries(id);
      if (!s.length) continue;
      for (const pct of [10, 20, 30, 50]) {
        const target = repsMode(exOf(id)) ? Math.ceil(s[0].y * (1 + pct / 100)) : s[0].y * (1 + pct / 100);
        const hit = s.find((p) => p.y >= target);
        if (hit) got.push({ id: `gain_${id}_${pct}`, icon: '💪', title: `${exOf(id).name} +${pct} %`, date: hit.x });
        else { next.push({ title: `${exOf(id).name} +${pct} %`, cur: s[s.length - 1].y, target, kg: true }); break; }
      }
    }
    got.sort((a, b) => b.date - a.date);
    next.sort((a, b) => b.cur / b.target - a.cur / a.target);
    return { got, next };
  }

  // Peso corporal.
  const weights = () => db.weights.slice().sort((a, b) => a.d.localeCompare(b.d));
  function movingAvg(ws) {
    return ws.map((w) => {
      const to = parseKey(w.d); const from = addDays(to, -6);
      const win = ws.filter((x) => { const t = parseKey(x.d); return t >= from && t <= to; });
      return { x: to.getTime(), y: win.reduce((a, b) => a + b.kg, 0) / win.length };
    });
  }
  function weeklyRate(ws) {
    if (!ws.length) return null;
    const last = parseKey(ws[ws.length - 1].d);
    const aFrom = addDays(last, -6); const bFrom = addDays(last, -13);
    const a = ws.filter((w) => parseKey(w.d) >= aFrom).map((w) => w.kg);
    const b = ws.filter((w) => { const t = parseKey(w.d); return t >= bFrom && t < aFrom; }).map((w) => w.kg);
    if (!a.length || !b.length) return null;
    const ma = a.reduce((x, y) => x + y, 0) / a.length; const mb = b.reduce((x, y) => x + y, 0) / b.length;
    return (ma - mb) / mb * 100;
  }
  function rateVerdict(p) {
    if (p < 0.1) return 'Casi no subes: prueba a comer algo más.';
    if (p < 0.25) return 'Subes despacio: puedes comer un poco más.';
    if (p <= 0.5) return 'Buen ritmo para ganar músculo.';
    return 'Subes rápido: modera un poco.';
  }

  // Frase de ánimo con tus datos reales.
  function motivation() {
    const done = sessionsThisWeek(); const g = goal(); const st = streak();
    const f = finished();
    if (!f.length) return 'Hoy solo se trata de empezar. Elige pesos con los que te sobren 2–3 repeticiones.';
    if (done >= g) return 'Semana cumplida. Descansa tranquilo: la racha está a salvo.';
    const prs = prEvents();
    const lastPr = prs[prs.length - 1];
    const left = g - done;
    if (lastPr && Date.now() - lastPr.date < 7 * DAY) {
      return `Hace poco batiste tu récord en ${exOf(lastPr.ex).name}. Te ${left === 1 ? 'queda 1 entreno' : `quedan ${left} entrenos`} esta semana.`;
    }
    if (st.weeks >= 2) return `${st.weeks} semanas seguidas cumpliendo. Te ${left === 1 ? 'queda 1 entreno' : `quedan ${left}`} para la siguiente.`;
    return `Te ${left === 1 ? 'queda 1 entreno' : `quedan ${left} entrenos`} esta semana. Cada serie cuenta.`;
  }

  // ---------- Sesiones ----------
  function startSession(dayIdx, comeback) {
    const p = plan(); const day = p.days[dayIdx];
    const items = comeback ? day.items.slice(0, 4) : day.items;
    const sets = [];
    items.forEach((it, pos) => {
      const ex = exOf(it.ex); const sg = suggest(it);
      let kg = sg.kg;
      if (comeback && kg) kg = roundTo(kg * 0.9, increment(ex) >= 2.5 ? 2.5 : increment(ex));
      const n = comeback ? 2 : it.sets;
      for (let k = 0; k < n; k++) sets.push({ ex: it.ex, pos, kg, reps: null, done: false, min: it.min, max: it.max, rest: restOf(it) });
    });
    const s = { id: Date.now(), start: Date.now(), end: null, day: day.name + (comeback ? ' · regreso' : ''), dayIndex: dayIdx, plan: p.id, rpe: null, sets };
    db.sessions.push(s); save();
    return s;
  }

  // ---------- Navegación ----------
  const ui = { tab: 'hoy', stack: [], liftSel: null, q: '', lastBase: null, pop: null };
  const scrollMemo = {};
  const svg = (inner, sw = 1.8) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${sw}" stroke-linecap="round" stroke-linejoin="round">${inner}</svg>`;
  const ICONS = {
    hoy: svg('<path d="M12 3c.6 3.2 4.5 4.8 4.5 9.2A4.5 4.5 0 0 1 12 16.7a4.5 4.5 0 0 1-4.5-4.5c0-1.7.8-2.9 1.6-3.8.3 1.3 1 2 1.9 2.3C11 8.5 11.2 5.6 12 3z"/><path d="M5 20.5h14"/>'),
    historial: svg('<rect x="3.5" y="4.5" width="17" height="16" rx="3.5"/><path d="M3.5 9.5h17M8 2.5v4M16 2.5v4M8 14h3M8 17h6"/>'),
    progreso: svg('<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>'),
    ejercicios: svg('<path d="M6.5 6.5v11M17.5 6.5v11M3.5 9v6M20.5 9v6M6.5 12h11"/>'),
    gear: svg('<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>'),
    back: '<svg viewBox="0 0 12 20" width="11" height="19" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M10 2L2 10l8 8"/></svg>',
    chev: '<svg class="chev" viewBox="0 0 8 14" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M1 1l6 6-6 6"/></svg>',
    tick: svg('<path d="M4.5 12.5l4.5 4.5L19.5 6.5"/>', 3),
    share: svg('<path d="M12 3v12M7.5 7.5L12 3l4.5 4.5"/><path d="M5 11v8a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-8"/>'),
    flame: svg('<path d="M12 2.5c.7 3.6 5.5 5.4 5.5 10.5a5.5 5.5 0 0 1-11 0c0-2 .9-3.4 1.9-4.4.3 1.5 1.1 2.4 2.2 2.7C10.4 8.3 10.9 5 12 2.5z"/>', 2),
    play: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8 5.5v13a1 1 0 0 0 1.5.9l10.4-6.5a1 1 0 0 0 0-1.8L9.5 4.6A1 1 0 0 0 8 5.5z"/></svg>',
    trophy: svg('<path d="M7 4h10v5a5 5 0 0 1-10 0V4z"/><path d="M7 6H4v1.5A3.5 3.5 0 0 0 7.5 11M17 6h3v1.5a3.5 3.5 0 0 1-3.5 3.5M12 14v3.5M8 21h8M9.5 17.5h5V21h-5z"/>', 2),
    bolt: svg('<path d="M13 2.5L4.5 13.5H11l-1 8 8.5-11H12l1-8z"/>', 2),
    info: svg('<circle cx="12" cy="12" r="9"/><path d="M12 11v5.5M12 7.6v.1"/>', 2.2),
    search: svg('<circle cx="11" cy="11" r="6.5"/><path d="M20 20l-4.2-4.2"/>', 2),
    plus: svg('<path d="M12 5v14M5 12h14"/>', 2.4),
    check: svg('<path d="M4.5 12.5l4.5 4.5L19.5 6.5"/>', 2.6),
    rotate: svg('<path d="M3.5 12a8.5 8.5 0 1 0 2.6-6.1"/><path d="M3 4v4.5h4.5"/>', 2),
    empty: svg('<path d="M6.5 6.5v11M17.5 6.5v11M3.5 9v6M20.5 9v6M6.5 12h11"/>', 1.4),
  };
  // Iconos de hitos: un trazo coherente en lugar de emojis.
  const MS_ICON = { '🔥': ICONS.flame, '📅': ICONS.historial, '🏆': ICONS.trophy, '💪': ICONS.bolt };

  function push(name, params = {}) { ui.stack.push({ name, params, fresh: true }); render(); }
  function pop() {
    const el = $('.screen.pushed:last-of-type');
    const done = () => { ui.stack.pop(); render(); };
    if (el) { el.classList.add('leaving'); setTimeout(done, 240); } else done();
  }

  // ---------- Piezas ----------
  function top(title, { back, right, clear = false } = {}) {
    return `<div class="top ${clear ? 'clear' : ''}">
      <div class="side">${back ? `<button class="navbtn" data-act="back">${ICONS.back}<span>${esc(back)}</span></button>` : ''}</div>
      <div class="title">${esc(title || '')}</div>
      <div class="side right">${right || ''}</div></div>`;
  }
  const rise = (i) => `rise d${Math.min(i, 19)}`;
  function heroTitle(eyebrow, title, i = 0) {
    return `<div class="hero-title ${rise(i)}">${eyebrow ? `<div class="eyebrow">${esc(eyebrow)}</div>` : ''}<div class="h1">${esc(title)}</div></div>`;
  }
  const today = () => { const d = new Date(); return `${['Domingo', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'][d.getDay()]} ${d.getDate()} de ${['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'][d.getMonth()]}`; };
  const fmtInt = (v) => Math.round(v).toLocaleString('es-ES');
  const estMinutes = (items) => Math.max(15, Math.round(items.reduce((a, it) => a + it.sets * (45 + restOf(it)), 0) / 60 / 5) * 5);

  function ring(done, g) {
    const C = 2 * Math.PI * 42; const f = Math.min(1, g ? done / g : 0); const full = done >= g;
    return `<div class="ring"><svg viewBox="0 0 96 96">
      <defs><linearGradient id="wg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FF7A2E"/><stop offset="1" stop-color="#F2263A"/></linearGradient></defs>
      <circle class="track" cx="48" cy="48" r="42" fill="none" stroke-width="10"/>
      ${f > 0 ? `<circle class="bar" cx="48" cy="48" r="42" fill="none" stroke-width="10" stroke="${full ? 'var(--volt)' : 'url(#wg)'}" stroke-dasharray="${C.toFixed(1)}" stroke-dashoffset="${(C * (1 - f)).toFixed(1)}" style="--full:${C.toFixed(1)}"/>` : ''}
      </svg><div class="center"><b>${done}</b><span>de ${g}</span></div></div>`;
  }

  // ---------- Pantallas ----------
  function viewSetup() {
    const sel = ui.setupPlan || db.settings.plan;
    let n = 3;
    const card = (p) => `<button class="plan ${p.id === sel ? 'on' : ''} ${rise(n++)}" data-act="setup-plan" data-id="${p.id}">
        <b>${esc(p.name)}</b><div class="muted">${esc(p.summary)}</div>
        <div class="small" style="margin-top:8px">${p.days.map((d) => esc(d.name)).join(' · ')}</div></button>`;
    return `<div class="screen" data-key="setup">
      <div class="welcome ${rise(0)}"><div class="logo">${ICONS.ejercicios}</div>
        <div class="eyebrow">Fuerza · músculo · constancia</div><div class="h1">Forja</div></div>
      <div class="lead ${rise(1)}">Un plan que cada semana te propone las cargas según lo que hiciste. Tú solo tienes que aparecer.</div>
      <div class="label ${rise(2)}">Entrenas en casa · ¿cuántos días?</div>
      ${PLANS.filter((p) => p.place === 'casa').map(card).join('')}
      <div class="small ${rise(n++)}" style="padding:0 20px 4px">Necesitas una barra de dominadas, mancuernas y una goma. Para el resto valen una silla, un escalón y una toalla.</div>
      <div class="label ${rise(n++)}">Si algún día vas a un gimnasio</div>
      ${PLANS.filter((p) => p.place !== 'casa').map(card).join('')}
      <div class="label ${rise(n++)}">Tu peso de hoy (opcional)</div>
      <div class="field ${rise(n++)}"><input id="setup-kg" inputmode="decimal" placeholder="72,5"><span>kg</span></div>
      <div class="small" style="padding:6px 20px 0">Sirve para calcular tu proteína diaria y tu ritmo de subida.</div>
      <button class="btn" data-act="setup-go">Empezar ${ICONS.play}</button>
    </div>`;
  }

  function viewHoy() {
    const p = plan(); const st = streak(); const done = sessionsThisWeek(); const g = goal();
    const act = active(); const off = daysOff();
    const dayIdx = db.settings.next % p.days.length; const day = p.days[dayIdx];
    const comeback = !act && off !== null && off >= 7;
    const ms = milestones().got.filter((m) => !db.seen.includes(m.id));
    const sug = day.items.map((it) => ({ it, ex: exOf(it.ex), sg: suggest(it) }));
    const totalSets = day.items.reduce((a, it) => a + it.sets, 0);
    let i = 0;
    return `<div class="screen" data-key="hoy">
      ${top('', { clear: true, right: `<button class="iconbtn" data-act="settings" aria-label="Ajustes">${ICONS.gear}</button>` })}
      ${heroTitle(today(), 'Hoy', i++)}
      ${isIOS && !standalone ? `<div class="card banner ember ${rise(i++)}"><div class="ico">${ICONS.share}</div>
        <div class="muted"><b style="color:var(--ink)">Instálala como app</b>Pulsa Compartir y luego «Añadir a pantalla de inicio».</div></div>` : ''}
      <div class="card ${rise(i++)}"><div class="week">${ring(done, g)}
        <div><h3>${done >= g ? 'Semana cumplida' : 'Esta semana'}</h3><p>${esc(motivation())}</p>
        <span class="flame ${st.weeks ? '' : 'off'}">${ICONS.flame}${st.weeks ? `${st.weeks} ${st.weeks === 1 ? 'semana' : 'semanas'} de racha` : 'Empieza tu racha'}</span></div></div>
        <div class="small" style="margin-top:12px">${st.joker ? 'Tienes 1 comodín este mes: una semana floja no rompe la racha.' : 'Comodín de este mes ya usado.'}</div></div>
      ${ms.length ? `<div class="card banner volt ${rise(i++)}"><div class="ico" style="color:#0A0A0C">${MS_ICON[ms[0].icon] || ICONS.trophy}</div>
        <div style="flex:1"><b>${ms.length > 1 ? `¡${ms.length} hitos nuevos!` : '¡Nuevo hito!'}</b><div class="muted">${esc(ms[0].title)}${ms.length > 1 ? ` y ${ms.length - 1} más` : ''}</div></div>
        <button class="pill" data-act="seen">Genial</button></div>` : ''}
      ${act ? `<div class="card ${rise(i++)}"><div class="eyebrow" style="color:var(--ember)">Entreno a medias</div>
        <div style="font:800 30px/1 var(--display);text-transform:uppercase;margin:6px 0 4px">${esc(act.day)}</div>
        <div class="muted">Empezado el ${fmtDate(act.start)} · ${act.sets.filter((x) => x.done).length}/${act.sets.length} series</div>
        <div style="display:flex;gap:10px;margin-top:14px"><button class="pill" data-act="discard">Descartar</button><div style="flex:1"></div>
        <button class="pill solid" data-act="resume">Continuar</button></div></div>` : ''}
      ${comeback ? `<div class="card banner ember ${rise(i++)}" style="flex-wrap:wrap"><div class="ico">${ICONS.rotate}</div>
        <div style="flex:1"><b>Plan de regreso</b><div class="muted">Llevas ${off} días sin entrenar, y no pasa nada. Sesión corta: 4 ejercicios, 2 series y un 10 % menos de carga.</div></div>
        <button class="btn" style="margin:4px 0 0;width:100%" data-act="start" data-comeback="1">Sesión corta ${ICONS.play}</button></div>` : ''}
      ${!act ? `<div class="next ${rise(i++)}"><div class="eyebrow">Próximo entreno</div>
        <div class="name">${esc(day.name)}</div>
        <div class="meta"><span>${day.items.length} ejercicios</span><span>${totalSets} series</span><span>~${estMinutes(day.items)} min</span></div>
        <ul>${sug.slice(0, 3).map(({ it, ex, sg }) => `<li><span>${esc(ex.name)}</span><span class="${sg.up ? 'up' : ''}">${sg.kg ? `${sg.up ? '↑ ' : ''}${fmtKg(sg.kg)} kg` : `${it.sets} × ${it.min}–${it.max}`}</span></li>`).join('')}
        ${sug.length > 3 ? `<li style="opacity:.75"><span>y ${sug.length - 3} más</span><span></span></li>` : ''}</ul>
        <button class="btn white" data-act="start">Empezar ${ICONS.play}</button></div>` : ''}
      <div class="label ${rise(i++)}">Elige el día</div>
      <div class="seg ${rise(i)}">${p.days.map((d, k) => `<button class="${k === dayIdx ? 'on' : ''}" data-act="pick-day" data-i="${k}">${esc(d.name)}</button>`).join('')}</div>
      <div class="label ${rise(i++)}"><span>Ejercicios de ${esc(day.name)}</span></div>
      <div class="group ${rise(i++)}">${sug.map(({ it, ex, sg }, k) => `<button class="row" data-act="exercise" data-id="${it.ex}"><span class="idx">${k + 1}</span>
        <div class="main"><div class="t">${esc(ex.name)}</div><div class="s">${esc(sg.text)}</div></div>
        <span class="tag ${sg.up ? 'up' : ''}">${sg.kg ? `${fmtKg(sg.kg)} kg` : `${it.sets}×${it.min}–${it.max}${ex.timed ? ' s' : ''}`}</span></button>`).join('')}</div>
    </div>`;
  }

  function viewWorkout() {
    const s = active();
    if (!s) return `<div class="screen pushed" data-key="workout">${top('Entreno', { back: 'Hoy' })}<div class="empty">No hay ningún entreno en curso.</div></div>`;
    const positions = [...new Set(s.sets.map((x) => x.pos))].sort((a, b) => a - b);
    const nDone = s.sets.filter((x) => x.done).length;
    const vol = s.sets.filter((x) => x.done).reduce((a, x) => a + (exOf(x.ex).timed ? 0 : (x.kg || 0) * (x.reps || 0)), 0);
    return `<div class="screen pushed" data-key="workout">
      ${top('', { back: 'Hoy', right: '<button class="navbtn strong" data-act="finish">Terminar</button>' })}
      <div class="wk-head"><div class="eyebrow" style="color:var(--ember)">Entreno en curso</div><div class="h1">${esc(s.day)}</div>
        <div class="wk-stats"><span><b id="elapsed">${fmtDur(Date.now() - s.start)}</b></span><span><b>${nDone}/${s.sets.length}</b> series</span><span>${atHome() ? `<b>${s.sets.filter((x) => x.done && !exOf(x.ex).timed).reduce((a, x) => a + (x.reps || 0), 0)}</b> reps` : `<b>${fmtInt(vol)}</b> kg`}</span></div></div>
      <div class="progress"><i style="width:${s.sets.length ? nDone / s.sets.length * 100 : 0}%"></i></div>
      ${positions.map((pos) => {
        const sets = s.sets.map((x, i) => ({ x, i })).filter((o) => o.x.pos === pos);
        const ex = exOf(sets[0].x.ex); const best = bestE1rm(ex.id, s.id);
        const complete = sets.every((o) => o.x.done);
        return `<div class="ex ${complete ? 'complete' : ''}"><div class="ex-h"><div style="flex:1">
          <div class="name">${esc(ex.name)}</div>
          <div class="meta">${complete ? '<span class="doneflag">✓ Completado · </span>' : ''}${sets[0].x.min}–${sets[0].x.max}${ex.timed ? ' s' : ' reps'} · descanso ${fmtClock(sets[0].x.rest)}${best ? ` · récord ${fmtScore(ex, best)}` : ''}</div></div>
          <button class="iconbtn" style="width:36px;height:36px" data-act="exercise" data-id="${ex.id}" aria-label="Técnica">${ICONS.info}</button></div>
          ${ex.cues[0] && !complete ? `<div class="tip">${ICONS.bolt}<span>${esc(ex.cues[0])}</span></div>` : ''}
          <div class="sethead"><span>Serie</span><span>${ex.bodyweight ? 'Lastre' : 'Kg'}</span><span></span><span>${ex.timed ? 'Seg' : 'Reps'}</span><span></span></div>
          ${sets.map((o, n) => `<div class="set ${o.x.done ? 'done' : ''}" data-i="${o.i}">
            <span class="n">${n + 1}</span>
            <input inputmode="decimal" data-field="kg" data-i="${o.i}" value="${o.x.kg != null ? fmtKg(o.x.kg) : ''}" placeholder="${ex.bodyweight ? '0' : '–'}">
            <span class="x">×</span>
            <input inputmode="numeric" pattern="[0-9]*" data-field="reps" data-i="${o.i}" value="${o.x.reps ?? ''}" placeholder="${o.x.min}–${o.x.max}">
            <button class="tick" data-act="tick" data-i="${o.i}" aria-label="Serie hecha">${ICONS.tick}</button></div>`).join('')}
          <div class="ex-f"><button class="linkbtn" data-act="add-set" data-pos="${pos}">+ Serie</button>
          <button class="linkbtn gray" data-act="del-set" data-pos="${pos}">Quitar serie</button></div></div>`;
      }).join('')}
      <button class="btn ghost" data-act="add-ex">${ICONS.plus} Añadir ejercicio</button>
      <button class="btn danger" style="margin-top:0" data-act="discard">Descartar entreno</button>
    </div>`;
  }

  function viewHistorial() {
    const f = finished();
    const total = f.reduce((a, s) => a + s.sets.reduce((b, x) => b + (exOf(x.ex).timed ? 0 : (x.kg || 0) * (x.reps || 0)), 0), 0);
    return `<div class="screen" data-key="historial">${top('', { clear: true })}${heroTitle(f.length ? `${f.length} entrenos · ${fmtInt(total)} kg movidos` : 'Tu diario', 'Historial')}
      ${!f.length ? `<div class="empty ${rise(1)}">${ICONS.empty}<b>Aún nada</b>Cuando termines tu primer entreno aparecerá aquí.</div>` : `<div class="group ${rise(1)}" style="margin-top:16px">${f.map((s) => {
        const d = s.sets.filter((x) => x.done); const dt = new Date(s.start);
        const vol = d.reduce((a, x) => a + (exOf(x.ex).timed ? 0 : (x.kg || 0) * (x.reps || 0)), 0);
        return `<button class="row" data-act="session" data-id="${s.id}"><div class="datebox"><b>${dt.getDate()}</b><span>${MONTHS[dt.getMonth()]}</span></div>
          <div class="main"><div class="t">${esc(s.day)}</div><div class="s">${fmtDur(s.end - s.start)} · ${d.length} series · ${fmtInt(vol)} kg</div></div>${ICONS.chev}</button>`;
      }).join('')}</div>`}</div>`;
  }

  function viewSession(id) {
    const s = db.sessions.find((x) => x.id === id);
    if (!s) return `<div class="screen pushed">${top('Entreno', { back: 'Historial' })}</div>`;
    const positions = [...new Set(s.sets.map((x) => x.pos))].sort((a, b) => a - b);
    const vol = s.sets.reduce((a, x) => a + (exOf(x.ex).timed ? 0 : (x.kg || 0) * (x.reps || 0)), 0);
    return `<div class="screen pushed" data-key="session-${id}">${top('', { back: 'Historial' })}
      ${heroTitle(fmtDate(s.start), s.day)}
      <div class="tiles"><div class="tile"><b>${Math.round((s.end - s.start) / 60000)}</b><span>minutos</span></div>
        <div class="tile"><b>${s.sets.length}</b><span>series</span></div><div class="tile ember"><b>${s.rpe || '–'}</b><span>esfuerzo</span></div></div>
      <div class="small" style="padding:10px 20px 0">${fmtInt(vol)} kg movidos en total</div>
      ${positions.map((pos) => {
        const sets = s.sets.filter((x) => x.pos === pos && x.done);
        if (!sets.length) return '';
        const ex = exOf(sets[0].ex);
        return `<div class="label">${esc(ex.name)}</div><div class="group">${sets.map((x, n) => {
          const v = repsMode(ex) ? null : e1rm(x.kg, x.reps);
          return `<div class="row"><span class="idx">${n + 1}</span><div class="main t" style="font-variant-numeric:tabular-nums">${x.kg ? `${fmtKg(x.kg)} kg` : (ex.bodyweight ? 'Peso corporal' : '—')} × ${x.reps}${ex.timed ? ' s' : ''}</div>${v ? `<span class="tag">1RM ${fmtKg(Math.round(v * 10) / 10)}</span>` : ''}</div>`;
        }).join('')}</div>`;
      }).join('')}
      <button class="btn danger" data-act="del-session" data-id="${id}">Borrar entreno</button></div>`;
  }

  let chartN = 0;
  function lineChart(line, dots = []) {
    const all = [...line, ...dots];
    if (!all.length) return '<div class="small" style="padding:24px 0;text-align:center">Aún no hay datos.</div>';
    const W = 340, H = 160, L = 4, R = 40, T = 12, B = 22; const id = `ag${++chartN}`;
    let x0 = Math.min(...all.map((p) => p.x)), x1 = Math.max(...all.map((p) => p.x));
    let y0 = Math.min(...all.map((p) => p.y)), y1 = Math.max(...all.map((p) => p.y));
    if (x0 === x1) { x0 -= DAY; x1 += DAY; }
    const pad = y1 === y0 ? Math.max(1, y1 * 0.05) : (y1 - y0) * 0.18; y0 -= pad; y1 += pad;
    const X = (x) => L + (x - x0) / (x1 - x0) * (W - L - R);
    const Y = (y) => T + (1 - (y - y0) / (y1 - y0)) * (H - T - B);
    const grid = [0, 0.5, 1].map((f) => { const v = y0 + (y1 - y0) * f; const y = Y(v);
      return `<line x1="${L}" x2="${W - R}" y1="${y}" y2="${y}" stroke="rgba(255,255,255,.06)" stroke-dasharray="3 4"/><text x="${W - R + 6}" y="${y + 4}" font-size="10" font-weight="600" fill="#6E6E78">${fmtKg(y1 - y0 < 6 ? Math.round(v * 10) / 10 : Math.round(v))}</text>`; }).join('');
    const pts = line.map((p) => [X(p.x).toFixed(1), Y(p.y).toFixed(1)]);
    const path = pts.map((p, i) => `${i ? 'L' : 'M'}${p[0]},${p[1]}`).join('');
    const area = pts.length ? `${path}L${pts[pts.length - 1][0]},${H - B}L${pts[0][0]},${H - B}Z` : '';
    const last = line[line.length - 1];
    return `<svg class="chart" viewBox="0 0 ${W} ${H}" role="img">
      <defs><linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FF5A1F" stop-opacity=".38"/><stop offset="1" stop-color="#FF5A1F" stop-opacity="0"/></linearGradient></defs>${grid}
      ${dots.map((p) => `<circle cx="${X(p.x)}" cy="${Y(p.y)}" r="2.6" fill="#A3A3AD" opacity=".45"/>`).join('')}
      ${line.length > 1 ? `<path d="${area}" fill="url(#${id})"/>` : ''}
      ${line.length ? `<path d="${path}" fill="none" stroke="#FF5A1F" stroke-width="2.6" stroke-linejoin="round" stroke-linecap="round"/>
      <circle cx="${X(last.x)}" cy="${Y(last.y)}" r="9" fill="#D4FF3A" opacity=".18"/><circle cx="${X(last.x)}" cy="${Y(last.y)}" r="4.5" fill="#D4FF3A"/>` : ''}
      <text x="${L}" y="${H - 5}" font-size="10" font-weight="600" fill="#6E6E78">${fmtShort(x0)}</text>
      <text x="${W - R}" y="${H - 5}" font-size="10" font-weight="600" text-anchor="end" fill="#6E6E78">${fmtShort(x1)}</text></svg>`;
  }

  function viewProgreso() {
    chartN = 0;
    const MAIN = mainLifts();
    const lifts = [...new Set(doneSets().filter((d) => score(d.set)).map((d) => d.set.ex))]
      .sort((a, b) => ((MAIN.indexOf(a) + 1 || 99) - (MAIN.indexOf(b) + 1 || 99)) || exOf(a).name.localeCompare(exOf(b).name));
    const sel = lifts.includes(ui.liftSel) ? ui.liftSel : lifts[0];
    const series = sel ? e1rmSeries(sel) : [];
    const best = series.length ? Math.max(...series.map((p) => p.y)) : 0;
    const gain = series.length > 1 ? series[series.length - 1].y - series[0].y : 0;
    const sx = sel ? exOf(sel) : null; const rm = sx && repsMode(sx); const u = sx ? unitOf(sx) : 'kg';
    const ws = weights(); const avg = movingAvg(ws); const rate = weeklyRate(ws);
    const per = weeklySets(); const m = milestones(); const prs = prEvents().length;
    return `<div class="screen" data-key="progreso">${top('', { clear: true })}${heroTitle('Tus números', 'Progreso')}
      <div class="tiles ${rise(1)}"><div class="tile ember"><b>${finished().length}</b><span>entrenos</span></div>
        <div class="tile"><b>${streak().weeks}</b><span>sem. racha</span></div><div class="tile volt"><b>${prs}</b><span>récords</span></div></div>
      <div class="label ${rise(2)}">Fuerza · tu mejor marca</div>
      ${!lifts.length ? `<div class="card ${rise(3)}" style="margin-top:0"><div class="muted">Termina tu primer entreno y aquí verás cómo sube tu fuerza.</div></div>` : `
        <div class="chips ${rise(3)}">${lifts.map((id) => `<button class="chip ${id === sel ? 'on' : ''}" data-act="lift" data-id="${id}">${esc(exOf(id).name)}</button>`).join('')}</div>
        <div class="card ${rise(4)}" style="margin-top:0"><div class="bigstat"><b>${fmtKg(rm ? Math.round(best) : Math.round(best * 10) / 10)}</b><small>${u.toUpperCase()}</small>
          ${series.length > 1 ? `<span class="delta" style="${gain < 0 ? 'color:var(--ink3)' : ''}">${gain >= 0 ? '▲ +' : '▼ '}${fmtKg(rm ? Math.round(gain) : Math.round(gain * 10) / 10)} ${u}</span>` : ''}</div>
          <div class="small" style="margin-top:2px">${rm ? (sx.timed ? 'Más segundos en una serie' : 'Más repeticiones en una serie') : '1RM estimado'}${series.length > 1 ? ' · cambio desde tu primera sesión' : ''}</div>${lineChart(series)}</div>`}
      <div class="label ${rise(5)}"><span>Series esta semana</span><span style="letter-spacing:.04em">objetivo 10</span></div>
      <div class="group ${rise(6)}" style="padding:6px 0">${Object.keys(MUSCLES).filter((k) => k !== 'core').map((k) =>
        `<div class="mbar"><span>${esc(MUSCLES[k])}</span><div class="track"><i class="${per[k] >= 10 ? 'full' : ''}" style="width:${Math.min(100, per[k] / 10 * 100)}%"></i></div><span class="n">${fmtKg(per[k])}</span></div>`).join('')}</div>
      <div class="label ${rise(7)}">Peso corporal</div>
      <div class="card ${rise(8)}" style="margin-top:0">${avg.length ? `<div class="bigstat"><b>${fmtKg(Math.round(avg[avg.length - 1].y * 10) / 10)}</b><small>KG</small>
          ${rate != null ? `<span class="delta" style="${rate < 0.25 || rate > 0.5 ? 'color:var(--ember)' : ''}">${rate >= 0 ? '+' : ''}${fmtKg(Math.round(rate * 100) / 100)} %/sem</span>` : ''}</div>
        <div class="small" style="margin-top:2px">Media de 7 días · proteína orientativa ${Math.round(avg[avg.length - 1].y * 1.6)} g/día</div>` : ''}
        ${lineChart(avg, ws.map((w) => ({ x: parseKey(w.d).getTime(), y: w.kg })))}
        <div class="muted">${rate == null ? 'Con dos semanas de pesajes verás tu ritmo. Para ganar músculo: 0,25–0,5 % por semana.' : rateVerdict(rate)}</div>
        <button class="btn ghost" style="width:100%;margin:14px 0 0;height:48px;font-size:18px" data-act="add-weight">${ICONS.plus} Anotar peso de hoy</button></div>
      <div class="label">Próximos hitos</div>
      <div class="group">${m.next.slice(0, 4).map((n) =>
        `<div class="row"><div class="badge" style="color:var(--ink3)">${n.title.includes('récord') ? ICONS.trophy : n.title.includes('semana') ? ICONS.historial : n.kg ? ICONS.bolt : ICONS.flame}</div>
          <div class="main"><div class="t" style="font-size:16px">${esc(n.title)}</div><div class="minibar"><i style="width:${Math.min(100, n.cur / n.target * 100)}%"></i></div></div>
          <span class="v" style="font-size:14px">${n.kg ? `${fmtKg(Math.round(n.cur))}/${fmtKg(Math.round(n.target))}` : `${n.cur}/${n.target}`}</span></div>`).join('')}</div>
      ${m.got.length ? `<div class="label">Conseguidos · ${m.got.length}</div><div class="group">${m.got.map((g) =>
        `<div class="row"><div class="badge got" style="color:var(--volt)">${MS_ICON[g.icon] || ICONS.trophy}</div><div class="main t" style="font-size:16px">${esc(g.title)}</div><div class="v">${fmtShort(g.date)}</div></div>`).join('')}</div>` : ''}
    </div>`;
  }

  function viewEjercicios() {
    const q = ui.q.toLowerCase();
    const list = EXERCISES.filter((e) => !q || e.name.toLowerCase().includes(q) || MUSCLES[e.primary].toLowerCase().includes(q) || e.equipment.toLowerCase().includes(q));
    const groups = Object.keys(MUSCLES).map((m) => [m, list.filter((e) => e.primary === m)]).filter(([, l]) => l.length);
    return `<div class="screen" data-key="ejercicios">${top('', { clear: true })}${heroTitle(`${EXERCISES.length} ejercicios con técnica`, 'Ejercicios')}
      <div class="search ${rise(1)}">${ICONS.search}<input type="search" data-field="q" value="${esc(ui.q)}" placeholder="Nombre, músculo o material"></div>
      <div id="exlist" class="${rise(2)}">${exListHtml(groups)}</div></div>`;
  }
  function exListHtml(groups) {
    if (!groups.length) return '<div class="empty">Ningún ejercicio coincide.</div>';
    return groups.map(([m, l]) => `<div class="label">${esc(MUSCLES[m])}</div><div class="group">${l.map((e) =>
      `<button class="row" data-act="exercise" data-id="${e.id}"><div class="main"><div class="t">${esc(e.name)}</div><div class="s">${esc(e.equipment)}${e.compound ? ' · multiarticular' : ''}</div></div>${ICONS.chev}</button>`).join('')}</div>`).join('');
  }

  function viewExercise(id, backLabel) {
    const e = exOf(id);
    return `<div class="screen pushed" data-key="ex-${id}">${top('', { back: backLabel })}
      <div class="hero-title"><div class="eyebrow">${esc(MUSCLES[e.primary])}</div><div class="h1" style="font-size:40px">${esc(e.name)}</div></div>
      <div style="padding:10px 20px 0"><span class="mtag main">${esc(MUSCLES[e.primary])}</span>${e.secondary.map((m) => `<span class="mtag">${esc(MUSCLES[m])}</span>`).join('')}<span class="mtag">${esc(e.equipment)}</span></div>
      <div class="label">Claves de técnica</div><div class="group">${e.cues.map((c) => `<div class="cue"><i>✓</i><span>${esc(c)}</span></div>`).join('')}</div>
      <div class="label">Errores comunes</div><div class="group">${e.mistakes.map((c) => `<div class="cue bad"><i>✕</i><span>${esc(c)}</span></div>`).join('')}</div>
      ${e.easier || e.harder ? `<div class="label">Variantes</div><div class="group">
        ${e.easier ? `<div class="row"><div class="main"><div class="t">${esc(e.easier)}</div><div class="s">Más fácil</div></div></div>` : ''}
        ${e.harder ? `<div class="row"><div class="main"><div class="t">${esc(e.harder)}</div><div class="s">Más difícil</div></div></div>` : ''}</div>` : ''}
      <div class="small" style="padding:16px 20px 0">Consejos orientativos, pendientes de revisión por un profesional.</div></div>`;
  }

  function viewSettings() {
    return `<div class="screen pushed" data-key="settings">${top('Ajustes', { back: 'Hoy' })}
      ${[['casa', 'Plan · en casa'], ['gimnasio', 'Plan · gimnasio']].map(([pl, lbl]) => `<div class="label">${lbl}</div><div class="group">${PLANS.filter((p) => p.place === pl).map((p) =>
        `<button class="row" data-act="set-plan" data-id="${p.id}"><div class="main"><div class="t">${esc(p.name)}</div><div class="s">${esc(p.summary)}</div></div>${p.id === db.settings.plan ? `<span style="color:var(--ember);width:22px">${ICONS.check}</span>` : ''}</button>`).join('')}</div>`).join('')}
      <div class="small" style="padding:8px 20px 0">Si cambias de plan, empiezas por su primer día. Tu historial se conserva.</div>
      <div class="label">Tu material</div><div class="group">
        <button class="row" data-act="set-db"><div class="main"><div class="t">Mancuernas</div><div class="s">Peso de cada una; la app no te pedirá más</div></div><span class="v">${fmtKg(db.settings.dbMax || 0)} kg</span>${ICONS.chev}</button></div>
      <div class="label">Copia de seguridad</div><div class="group">
        <button class="row" data-act="export"><div class="main"><div class="t" style="color:var(--ember)">Exportar mis datos</div><div class="s">Guárdala en Archivos o envíatela</div></div></button>
        <button class="row" data-act="import"><div class="main"><div class="t" style="color:var(--ember)">Importar copia</div></div></button></div>
      <div class="small" style="padding:8px 20px 0">Tus datos solo están en este iPhone. Exporta una copia de vez en cuando.</div>
      <div class="label"> </div><div class="group"><button class="row" data-act="reset"><div class="main t" style="color:var(--danger)">Borrar todos los datos</div></button></div>
      <input type="file" id="import-file" accept="application/json,.json" hidden>
    </div>`;
  }

  // ---------- Render ----------
  function render() {
    const app = $('#app');
    document.querySelectorAll('.screen').forEach((el) => { scrollMemo[el.dataset.key] = el.scrollTop; });
    let html; let baseKey;
    if (!db.settings.setup) { html = viewSetup(); baseKey = 'setup'; }
    else {
      baseKey = ui.tab;
      const base = { hoy: viewHoy, historial: viewHistorial, progreso: viewProgreso, ejercicios: viewEjercicios }[ui.tab]();
      const t = ui.stack[ui.stack.length - 1];
      let over = '';
      if (t) {
        const backLbl = ui.stack.length > 1 ? 'Atrás' : ({ hoy: 'Hoy', historial: 'Historial', progreso: 'Progreso', ejercicios: 'Ejercicios' }[ui.tab]);
        over = { workout: viewWorkout, session: () => viewSession(t.params.id), exercise: () => viewExercise(t.params.id, backLbl), settings: viewSettings }[t.name]();
        if (!t.fresh) over = over.replace('class="screen pushed"', 'class="screen pushed still"');
        t.fresh = false;
      }
      const inWorkout = t && t.name === 'workout';
      html = base + over + (inWorkout ? '<div class="dock" id="dock"></div>' : `<nav class="tabbar">${['hoy', 'historial', 'progreso', 'ejercicios'].map((k) =>
        `<button class="tab ${k === ui.tab ? 'on' : ''}" data-act="tab" data-tab="${k}">${ICONS[k]}<span>${{ hoy: 'Hoy', historial: 'Historial', progreso: 'Progreso', ejercicios: 'Ejercicios' }[k]}</span></button>`).join('')}</nav>`);
    }
    // La animación de entrada solo se reproduce al cambiar de pantalla.
    if (baseKey !== ui.lastBase) { html = html.replace('class="screen"', 'class="screen enter"'); ui.lastBase = baseKey; }
    app.innerHTML = html;
    document.querySelectorAll('.screen').forEach((el) => { if (scrollMemo[el.dataset.key]) el.scrollTop = scrollMemo[el.dataset.key]; });
    if (ui.pop != null) { const r = $(`.set[data-i="${ui.pop}"]`); if (r) r.classList.add('pop'); ui.pop = null; }
    updateDock();
  }

  // ---------- Hojas, avisos y celebración ----------
  function sheet(inner) {
    const bg = document.createElement('div'); bg.className = 'sheet-bg';
    const sh = document.createElement('div'); sh.className = 'sheet';
    sh.innerHTML = `<div class="grab"></div>${inner}`;
    document.body.append(bg, sh);
    const close = () => { sh.classList.add('closing'); bg.classList.add('closing'); setTimeout(() => { sh.remove(); bg.remove(); }, 220); };
    bg.addEventListener('click', close);
    return { el: sh, close };
  }
  function toast(icon, title, text, kind = '') {
    document.querySelectorAll('.island').forEach((x) => x.remove());
    const t = document.createElement('div'); t.className = `island ${kind}`;
    t.innerHTML = `<div class="ico">${icon}</div><div><b>${esc(title)}</b><span>${esc(text)}</span></div>`;
    document.body.append(t);
    setTimeout(() => { t.classList.add('out'); setTimeout(() => t.remove(), 350); }, 3000);
  }
  const reduced = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
  function confetti(big = false) {
    if (reduced()) return;
    const c = document.createElement('canvas'); c.className = 'confetti';
    const dpr = window.devicePixelRatio || 1; c.width = innerWidth * dpr; c.height = innerHeight * dpr;
    document.body.append(c); const g = c.getContext('2d'); g.scale(dpr, dpr);
    const cols = ['#FF7A2E', '#FF4A22', '#D4FF3A', '#F5F5F7', '#F2263A'];
    const P = Array.from({ length: big ? 150 : 80 }, () => ({
      x: innerWidth / 2 + (Math.random() - 0.5) * 60, y: innerHeight * (big ? 0.42 : 0.2),
      vx: (Math.random() - 0.5) * (big ? 15 : 10), vy: -Math.random() * (big ? 15 : 9) - 3,
      w: 5 + Math.random() * 5, h: 8 + Math.random() * 6, r: Math.random() * 6, vr: (Math.random() - 0.5) * 0.35,
      c: cols[Math.floor(Math.random() * cols.length)],
    }));
    const t0 = performance.now();
    (function frame(t) {
      const k = (t - t0) / 1000; g.clearRect(0, 0, innerWidth, innerHeight);
      for (const p of P) {
        p.vy += 0.42; p.vx *= 0.99; p.x += p.vx; p.y += p.vy; p.r += p.vr;
        g.save(); g.globalAlpha = Math.max(0, 1 - k / 2.2); g.translate(p.x, p.y); g.rotate(p.r);
        g.fillStyle = p.c; g.fillRect(-p.w / 2, -p.h / 2, p.w, p.h * Math.abs(Math.cos(p.r * 2))); g.restore();
      }
      if (k < 2.2) requestAnimationFrame(frame); else c.remove();
    })(t0);
  }
  function countUp(root) {
    root.querySelectorAll('[data-count]').forEach((el) => {
      const to = +el.dataset.count; if (reduced()) { el.textContent = fmtInt(to); return; }
      const t0 = performance.now(); const d = 900;
      (function f(t) { const k = Math.min(1, (t - t0) / d); el.textContent = fmtInt(to * (1 - Math.pow(1 - k, 3))); if (k < 1) requestAnimationFrame(f); })(t0);
    });
  }

  // ---------- Temporizador de descanso (dock inferior) ----------
  const rest = { end: 0, total: 0 };
  function startRest(sec) { rest.total = sec; rest.end = Date.now() + sec * 1000; updateDock(); }
  function updateDock() {
    const d = $('#dock'); if (!d) return;
    const s = active(); if (!s) { d.remove(); return; }
    const left = Math.ceil((rest.end - Date.now()) / 1000);
    const resting = rest.end && left > 0;
    const mode = resting ? 'rest' : 'idle';
    const C = 2 * Math.PI * 19;
    if (d.dataset.mode !== mode) {
      d.dataset.mode = mode;
      d.innerHTML = resting
        ? `<div class="rring"><svg viewBox="0 0 48 48"><circle cx="24" cy="24" r="19" fill="none" stroke="var(--s3)" stroke-width="5"/>
            <circle class="rb" cx="24" cy="24" r="19" fill="none" stroke="var(--ember)" stroke-width="5" stroke-linecap="round" stroke-dasharray="${C.toFixed(1)}" style="transition:stroke-dashoffset 1s linear"/></svg></div>
          <div style="flex:1"><div class="lbl">Descanso</div><div class="clock"></div></div>
          <button class="sm" data-act="rest-add">+15 s</button><button class="sm" data-act="rest-skip">Saltar</button>`
        : `<div style="flex:1;padding-left:6px"><div class="lbl">Series hechas</div><div class="sets"></div></div>
          <button class="go" data-act="finish">Terminar</button>`;
    }
    if (resting) {
      $('.clock', d).textContent = fmtClock(left);
      $('.rb', d).style.strokeDashoffset = (C * (1 - left / rest.total)).toFixed(1);
    } else {
      $('.sets', d).textContent = `${s.sets.filter((x) => x.done).length} / ${s.sets.length}`;
    }
  }
  setInterval(() => {
    if (rest.end) {
      const left = Math.ceil((rest.end - Date.now()) / 1000);
      if (left <= 0) { rest.end = 0; haptic(); beep(); toast(ICONS.bolt, 'Descanso terminado', 'A por la siguiente serie.'); }
    }
    updateDock();
    const el = $('#elapsed'); const s = active();
    if (el && s) el.textContent = fmtDur(Date.now() - s.start);
  }, 1000);

  // ---------- Acciones ----------
  const A = {
    tab(el) { ui.tab = el.dataset.tab; ui.stack = []; haptic(); render(); },
    back() { pop(); },
    'setup-plan'(el) { ui.setupPlan = el.dataset.id; haptic(); render(); },
    'setup-go'() {
      const kg = parseNum($('#setup-kg').value);
      db.settings.plan = ui.setupPlan || db.settings.plan; db.settings.next = 0; db.settings.setup = true; db.settings.placeAsked = true;
      if (kg && kg > 20 && kg < 400) { const k = dayKey(new Date()); db.weights = db.weights.filter((w) => w.d !== k); db.weights.push({ d: k, kg }); }
      save(); haptic(); render();
    },
    settings() { push('settings'); },
    'pick-day'(el) { db.settings.next = +el.dataset.i; save(); haptic(); render(); },
    start(el) {
      if (active()) return;
      startSession(db.settings.next % plan().days.length, el.dataset.comeback === '1');
      haptic(); push('workout');
    },
    resume() { push('workout'); },
    discard() {
      if (!confirm('¿Descartar el entreno? Se borrarán sus series.')) return;
      const s = active(); db.sessions = db.sessions.filter((x) => x !== s); save(); rest.end = 0;
      if (ui.stack.length) ui.stack = []; render();
    },
    seen() { db.seen.push(...milestones().got.map((m) => m.id)); db.seen = [...new Set(db.seen)]; save(); haptic(); render(); },
    exercise(el) { push('exercise', { id: el.dataset.id }); },
    session(el) { push('session', { id: +el.dataset.id }); },
    'del-session'(el) {
      if (!confirm('¿Borrar este entreno del historial?')) return;
      db.sessions = db.sessions.filter((x) => x.id !== +el.dataset.id); save(); pop();
    },
    lift(el) { ui.liftSel = el.dataset.id; haptic(); render(); },
    tick(el) {
      const s = active(); const x = s.sets[+el.dataset.i]; const ex = exOf(x.ex);
      if (!x.done && !(x.reps > 0)) { toast('✍️', 'Falta un dato', ex.timed ? 'Anota los segundos.' : 'Anota las repeticiones.'); return; }
      x.done = !x.done;
      if (x.done && x.kg != null) {
        // Rellena el peso de las series siguientes del mismo ejercicio.
        for (const y of s.sets) if (y.pos === x.pos && !y.done && y.kg == null) y.kg = x.kg;
      }
      save(); haptic();
      if (x.done) {
        const v = score(x); const prev = bestE1rm(x.ex, s.id);
        const inSession = Math.max(0, ...s.sets.filter((y) => y !== x && y.done && y.ex === x.ex).map((y) => score(y) || 0));
        if (v && prev && v > prev && v > inSession) {
          toast(ICONS.trophy, '¡Nuevo récord!', repsMode(ex) ? `${ex.name}: ${fmtScore(ex, v)} en una serie` : `${ex.name}: 1RM ${fmtScore(ex, v)}`, 'pr');
          confetti(); setTimeout(haptic, 120);
        }
        startRest(x.rest);
        ui.pop = +el.dataset.i;
      }
      render();
    },
    'add-set'(el) {
      const s = active(); const pos = +el.dataset.pos;
      const idx = s.sets.map((x, i) => (x.pos === pos ? i : -1)).filter((i) => i >= 0);
      const last = s.sets[idx[idx.length - 1]];
      s.sets.splice(idx[idx.length - 1] + 1, 0, { ...last, reps: null, done: false });
      save(); haptic(); render();
    },
    'del-set'(el) {
      const s = active(); const pos = +el.dataset.pos;
      const idx = s.sets.map((x, i) => (x.pos === pos ? i : -1)).filter((i) => i >= 0);
      const lastI = idx[idx.length - 1];
      if (idx.length === 1) { if (!confirm(`¿Quitar ${exOf(s.sets[lastI].ex).name} del entreno?`)) return; }
      s.sets.splice(lastI, 1); save(); haptic(); render();
    },
    'add-ex'() {
      const sh = sheet(`<h2>Añadir ejercicio</h2><div class="search">${ICONS.search}<input type="search" id="pick-q" placeholder="Buscar"></div><div class="group" id="pick-list" style="margin-top:8px"></div>`);
      const draw = (q) => {
        $('#pick-list', sh.el).innerHTML = EXERCISES.filter((e) => !q || e.name.toLowerCase().includes(q) || MUSCLES[e.primary].toLowerCase().includes(q))
          .map((e) => `<button class="row" data-pick="${e.id}"><div class="main"><div class="t">${esc(e.name)}</div><div class="s">${esc(MUSCLES[e.primary])} · ${esc(e.equipment)}</div></div></button>`).join('');
      };
      draw('');
      $('#pick-q', sh.el).addEventListener('input', (e) => draw(e.target.value.toLowerCase()));
      sh.el.addEventListener('click', (e) => {
        const b = e.target.closest('[data-pick]'); if (!b) return;
        const s = active(); const ex = exOf(b.dataset.pick);
        const it = { ex: ex.id, sets: 3, min: ex.compound ? 6 : 10, max: ex.compound ? 10 : 15 };
        const sg = suggest(it); const pos = Math.max(-1, ...s.sets.map((x) => x.pos)) + 1;
        for (let k = 0; k < 3; k++) s.sets.push({ ex: ex.id, pos, kg: sg.kg, reps: null, done: false, min: it.min, max: it.max, rest: restOf(it) });
        save(); haptic(); sh.close(); render();
      });
    },
    finish() {
      const s = active(); const done = s.sets.filter((x) => x.done);
      if (!done.length) { if (confirm('No has marcado ninguna serie. ¿Descartar el entreno?')) { db.sessions = db.sessions.filter((x) => x !== s); save(); ui.stack = []; render(); } return; }
      const pending = s.sets.length - done.length;
      if (pending && !confirm(`Quedan ${pending} series sin marcar y no se guardarán. ¿Terminar?`)) return;
      const before = new Set(milestones().got.map((m) => m.id));
      const prevBest = {}; for (const x of done) if (!(x.ex in prevBest)) prevBest[x.ex] = bestE1rm(x.ex, s.id);
      s.sets = done; s.end = Date.now();
      if (s.plan === db.settings.plan) db.settings.next = (s.dayIndex + 1) % plan().days.length;
      save(); rest.end = 0; haptic();
      const recs = Object.entries(prevBest).filter(([id, pb]) => {
        const v = Math.max(...done.filter((x) => x.ex === id).map((x) => score(x) || 0));
        return pb && v > pb;
      }).map(([id]) => exOf(id).name);
      const newMs = milestones().got.filter((m) => !before.has(m.id));
      const vol = done.reduce((a, x) => a + (exOf(x.ex).timed ? 0 : (x.kg || 0) * (x.reps || 0)), 0);
      ui.stack = []; ui.tab = 'hoy'; render();
      const mins = Math.max(1, Math.round((s.end - s.start) / 60000));
      const RPE = ['', 'Muy suave', 'Suave', 'Suave', 'Moderado', 'Moderado', 'Exigente', 'Duro', 'Muy duro', 'Casi al límite', 'Al límite'];
      const sh = sheet(`<div class="celebrate"><div class="medal ${recs.length ? 'volt' : ''}">${recs.length ? ICONS.trophy : ICONS.flame}</div>
          <h2>${recs.length ? (recs.length > 1 ? `¡${recs.length} récords!` : '¡Nuevo récord!') : '¡Entreno hecho!'}</h2>
          <p>${esc(s.day)} · ${recs.length ? 'Hoy eres más fuerte que nunca.' : 'Un ladrillo más. Así se construye.'}</p></div>
        <div class="stats"><div class="stat"><b data-count="${mins}">0</b><span>minutos</span></div><div class="stat"><b data-count="${done.length}">0</b><span>series</span></div>${atHome() ? `<div class="stat"><b data-count="${done.filter((x) => !exOf(x.ex).timed).reduce((a, x) => a + (x.reps || 0), 0)}">0</b><span>repeticiones</span></div>` : `<div class="stat"><b data-count="${Math.round(vol)}">0</b><span>kg movidos</span></div>`}</div>
        ${recs.length ? `<div class="label">Récords de hoy</div><div class="group">${recs.map((r) => `<div class="row"><div class="badge got" style="color:var(--volt)">${ICONS.trophy}</div><div class="main t">${esc(r)}</div></div>`).join('')}</div>` : ''}
        ${newMs.length ? `<div class="label">Hitos desbloqueados</div><div class="group">${newMs.map((m) => `<div class="row"><div class="badge got" style="color:var(--volt)">${MS_ICON[m.icon] || ICONS.trophy}</div><div class="main t">${esc(m.title)}</div></div>`).join('')}</div>` : ''}
        <div class="label">¿Cómo de duro ha sido?</div>
        <div class="rpe">${Array.from({ length: 10 }, (_, i) => `<button data-rpe="${i + 1}">${i + 1}</button>`).join('')}</div>
        <div class="rpe-lbl" id="rpe-lbl">Toca un número del 1 al 10</div>
        <button class="btn" data-ok>Hecho</button>`);
      countUp(sh.el);
      setTimeout(() => { confetti(true); haptic(); }, 250);
      sh.el.addEventListener('click', (e) => {
        const r = e.target.closest('[data-rpe]');
        if (r) { s.rpe = +r.dataset.rpe; save(); haptic(); sh.el.querySelectorAll('[data-rpe]').forEach((b) => b.classList.toggle('on', b === r)); $('#rpe-lbl', sh.el).textContent = RPE[s.rpe]; }
        if (e.target.closest('[data-ok]')) { if (newMs.length) { db.seen.push(...newMs.map((m) => m.id)); save(); } sh.close(); render(); }
      });
    },
    'add-weight'() {
      const sh = sheet(`<h2>Peso de hoy</h2><div class="muted" style="padding:0 20px 8px">Mejor por la mañana, siempre a la misma hora.</div>
        <div class="field"><input id="w-kg" inputmode="decimal" placeholder="72,5"><span>kg</span></div><button class="btn" data-ok>Guardar</button>`);
      setTimeout(() => $('#w-kg', sh.el).focus(), 350);
      sh.el.addEventListener('click', (e) => {
        if (!e.target.closest('[data-ok]')) return;
        const kg = parseNum($('#w-kg', sh.el).value);
        if (!kg || kg < 20 || kg > 400) { toast('✍️', 'Peso no válido', 'Escribe tu peso en kg.'); return; }
        const k = dayKey(new Date()); db.weights = db.weights.filter((w) => w.d !== k); db.weights.push({ d: k, kg });
        save(); haptic(); sh.close(); render(); toast(ICONS.check, 'Peso anotado', `${fmtKg(kg)} kg · ${fmtShort(Date.now())}`);
      });
    },
    'set-db'() {
      const sh = sheet(`<h2>Tus mancuernas</h2><div class="muted" style="padding:0 20px 8px">Lo que pesa la más pesada que tengas. Si compras más, cámbialo aquí.</div>
        <div class="field"><input id="db-kg" inputmode="decimal" value="${fmtKg(db.settings.dbMax || 5)}"><span>kg</span></div><button class="btn" data-ok>Guardar</button>`);
      sh.el.addEventListener('click', (e) => {
        if (!e.target.closest('[data-ok]')) return;
        const kg = parseNum($('#db-kg', sh.el).value);
        if (!kg || kg <= 0 || kg > 80) { toast('✍️', 'Peso no válido', 'Escribe los kg de una mancuerna.'); return; }
        db.settings.dbMax = kg; save(); haptic(); sh.close(); render();
      });
    },
    'set-plan'(el) {
      if (el.dataset.id === db.settings.plan) return;
      db.settings.plan = el.dataset.id; db.settings.next = 0; save(); haptic(); render();
    },
    async export() {
      const blob = new Blob([JSON.stringify(db)], { type: 'application/json' });
      const name = `forja-${dayKey(new Date())}.json`;
      try {
        const file = new File([blob], name, { type: 'application/json' });
        if (navigator.canShare && navigator.canShare({ files: [file] })) { await navigator.share({ files: [file], title: 'Copia de Forja' }); return; }
      } catch (e) { if (e && e.name === 'AbortError') return; }
      const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; a.click();
    },
    import() { $('#import-file').click(); },
    reset() {
      if (!confirm('¿Borrar todos tus datos de Forja? No se puede deshacer.')) return;
      if (!confirm('¿Seguro? Se perderán tus entrenos y tu peso.')) return;
      db = fresh(); save(); ui.stack = []; ui.tab = 'hoy'; render();
    },
    'rest-add'() { rest.end += 15000; rest.total += 15; haptic(); updateDock(); },
    'rest-skip'() { rest.end = 0; haptic(); updateDock(); },
  };

  document.addEventListener('click', (e) => {
    unlockAudio();
    const el = e.target.closest('[data-act]');
    if (!el || el.disabled) return;
    const fn = A[el.dataset.act];
    if (fn) fn(el);
  });
  document.addEventListener('input', (e) => {
    const f = e.target.dataset && e.target.dataset.field;
    if (!f) return;
    if (f === 'q') {
      ui.q = e.target.value;
      const q = ui.q.toLowerCase();
      const list = EXERCISES.filter((x) => !q || x.name.toLowerCase().includes(q) || MUSCLES[x.primary].toLowerCase().includes(q) || x.equipment.toLowerCase().includes(q));
      $('#exlist').innerHTML = exListHtml(Object.keys(MUSCLES).map((m) => [m, list.filter((x) => x.primary === m)]).filter(([, l]) => l.length));
      return;
    }
    const s = active(); if (!s) return;
    const x = s.sets[+e.target.dataset.i]; if (!x) return;
    if (f === 'kg') x.kg = parseNum(e.target.value);
    if (f === 'reps') { const r = parseInt(e.target.value, 10); x.reps = Number.isFinite(r) ? r : null; }
    save();
  });
  document.addEventListener('change', (e) => {
    if (e.target.id !== 'import-file' || !e.target.files[0]) return;
    const r = new FileReader();
    r.onload = () => {
      try {
        const d = JSON.parse(r.result);
        if (!d || d.v !== 1 || !Array.isArray(d.sessions)) throw new Error('formato');
        if (!confirm(`¿Reemplazar tus datos por esta copia (${d.sessions.length} entrenos)?`)) return;
        db = d; save(); ui.stack = []; ui.tab = 'hoy'; render(); toast('✅', 'Copia importada', 'Tus datos están restaurados.');
      } catch (_) { toast('⚠️', 'Archivo no válido', 'No es una copia de Forja.'); }
    };
    r.readAsText(e.target.files[0]);
  });

  render();
  if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(() => {});
})();
