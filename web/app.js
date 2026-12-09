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
  const fresh = () => ({ v: 1, settings: { setup: false, plan: 'tp4', next: 0 }, sessions: [], weights: [], seen: [] });
  function load() {
    try { const d = JSON.parse(localStorage.getItem(KEY)); if (d && d.v === 1) return d; } catch (_) {}
    return fresh();
  }
  let db = load();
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
    if (!last.length) {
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
      return { kg: next, text: `¡Subes a ${fmtKg(next)} kg! Completaste todas las series.` };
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
  function bestE1rm(exId, excludeSid) {
    let best = 0;
    for (const d of doneSets()) {
      if (d.sid === excludeSid || d.set.ex !== exId) continue;
      const v = e1rm(d.set.kg, d.set.reps);
      if (v && v > best) best = v;
    }
    return best || null;
  }
  function e1rmSeries(exId) {
    const by = new Map();
    for (const d of doneSets()) {
      if (d.set.ex !== exId) continue;
      const v = e1rm(d.set.kg, d.set.reps);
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
        const v = e1rm(x.kg, x.reps);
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
  const MAIN = ['press_banca', 'sentadilla', 'pm_convencional', 'press_militar'];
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
    for (const id of MAIN) {
      const s = e1rmSeries(id);
      if (!s.length) continue;
      for (const pct of [10, 20, 30, 50]) {
        const target = s[0].y * (1 + pct / 100);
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
  const ui = { tab: 'hoy', stack: [], liftSel: null, q: '' };
  const scrollMemo = {};
  const ICONS = {
    hoy: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4.5" width="18" height="16" rx="3"/><path d="M3 9.5h18M8 2.5v4M16 2.5v4"/><circle cx="12" cy="15" r="1.6" fill="currentColor"/></svg>',
    historial: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 12a8.5 8.5 0 1 0 2.5-6"/><path d="M3 4v4h4"/><path d="M12 7.5V12l3 2"/></svg>',
    progreso: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3 20h18"/><path d="M4 16l5-5 4 3 7-8"/><path d="M15 6h5v5"/></svg>',
    ejercicios: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M6.5 7v10M17.5 7v10M3.5 9.5v5M20.5 9.5v5M6.5 12h11"/></svg>',
    gear: '<svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/></svg>',
    back: '<svg viewBox="0 0 12 20" width="12" height="20" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M10 2L2 10l8 8"/></svg>',
    chev: '<svg class="chev" viewBox="0 0 8 14" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M1 1l6 6-6 6"/></svg>',
    tick: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12.5l5 5L20 6.5"/></svg>',
    share: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v12M7.5 7.5L12 3l4.5 4.5"/><path d="M5 11v8a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-8"/></svg>',
  };

  function push(name, params = {}) { ui.stack.push({ name, params, fresh: true }); render(); }
  function pop() {
    const el = $('.screen.pushed:last-of-type');
    const done = () => { ui.stack.pop(); render(); };
    if (el) { el.classList.add('leaving'); setTimeout(done, 240); } else done();
  }

  // ---------- Pantallas ----------
  function navbar(title, { back, right, small = true } = {}) {
    return `<div class="navbar ${small ? 'small' : ''}">
      <div class="side">${back ? `<button class="navbtn" data-act="back">${ICONS.back}<span>${esc(back)}</span></button>` : ''}</div>
      <div class="title">${esc(title)}</div>
      <div class="side right">${right || ''}</div></div>`;
  }

  function viewSetup() {
    const sel = ui.setupPlan || db.settings.plan;
    return `<div class="screen" data-key="setup">
      <div style="height:24px"></div>
      <div class="bigtitle">Forja</div>
      <div class="subtitle">Tu plan para ganar fuerza y músculo. Cada semana te propone las cargas según lo que hiciste.</div>
      <div class="section-h">¿Cuántos días puedes entrenar?</div>
      ${PLANS.map((p) => `<button class="plan ${p.id === sel ? 'on' : ''}" data-act="setup-plan" data-id="${p.id}">
        <b>${esc(p.name)}</b><div class="muted">${esc(p.summary)}</div>
        <div class="muted" style="margin-top:6px;font-size:13px">${p.days.map((d) => esc(d.name)).join(' · ')}</div></button>`).join('')}
      <div class="section-h">Tu peso de hoy (opcional)</div>
      <div class="field"><input id="setup-kg" inputmode="decimal" placeholder="Ej. 72,5"><span>kg</span></div>
      <div class="section-f">Sirve para calcular tu proteína diaria y tu ritmo de subida.</div>
      <button class="btn" data-act="setup-go">Empezar</button>
    </div>`;
  }

  function viewHoy() {
    const p = plan(); const st = streak(); const done = sessionsThisWeek(); const g = goal();
    const act = active(); const off = daysOff();
    const dayIdx = db.settings.next % p.days.length; const day = p.days[dayIdx];
    const comeback = !act && off !== null && off >= 7;
    const ms = milestones().got.filter((m) => !db.seen.includes(m.id));
    return `<div class="screen" data-key="hoy">
      ${navbar('', { small: false, right: `<button class="navbtn" data-act="settings" aria-label="Ajustes">${ICONS.gear}</button>` })}
      <div class="bigtitle">Hoy</div>
      ${isIOS && !standalone ? `<div class="install">${ICONS.share}<div>Instálala: pulsa <b>Compartir</b> y luego <b>Añadir a pantalla de inicio</b>. Se abrirá como una app.</div></div>` : ''}
      <div class="card accent">
        <div class="flexrow"><h3 class="grow">${done >= g ? 'Semana cumplida' : 'Esta semana'}: ${done} de ${g}</h3>
          ${st.weeks ? `<span class="streak">🔥 ${st.weeks}</span>` : ''}</div>
        <div class="bars">${Array.from({ length: g }, (_, i) => `<i class="${i < done ? 'on' : ''}"></i>`).join('')}</div>
        <div>${esc(motivation())}</div>
        <div class="muted" style="margin-top:6px;font-size:13px">${st.joker ? 'Tienes 1 comodín este mes: una semana floja no rompe la racha.' : 'Comodín de este mes ya usado.'}</div>
      </div>
      ${ms.length ? `<div class="card soft"><div class="flexrow"><div style="font-size:30px">${ms[0].icon}</div>
        <div class="grow"><h3>${ms.length > 1 ? `¡${ms.length} hitos nuevos!` : '¡Nuevo hito!'}</h3><div>${esc(ms[0].title)}${ms.length > 1 ? ` y ${ms.length - 1} más` : ''}</div></div>
        <button class="btn inline secondary" data-act="seen">Genial</button></div></div>` : ''}
      ${act ? `<div class="card"><h3>${esc(act.day)} a medias</h3><div class="muted">Empezado el ${fmtDate(act.start)}</div>
        <div class="flexrow" style="margin-top:12px"><button class="btn inline plain" data-act="discard">Descartar</button><div class="grow"></div>
        <button class="btn inline" data-act="resume">Continuar</button></div></div>` : ''}
      ${comeback ? `<div class="card soft"><h3>Plan de regreso</h3>
        <div>Llevas ${off} días sin entrenar, y no pasa nada. Vuelve con una sesión corta: 4 ejercicios, 2 series y un 10 % menos de carga.</div>
        <button class="btn" style="width:100%;margin:12px 0 0" data-act="start" data-comeback="1">Empezar sesión corta</button></div>` : ''}
      <div class="section-h">Próximo entreno</div>
      <div class="chips">${p.days.map((d, i) => `<button class="chip ${i === dayIdx ? 'on' : ''}" data-act="pick-day" data-i="${i}">${esc(d.name)}</button>`).join('')}</div>
      <div class="group">${day.items.map((it) => {
        const ex = exOf(it.ex); const sg = suggest(it);
        return `<button class="row" data-act="exercise" data-id="${it.ex}"><div class="main"><div class="t">${esc(ex.name)}</div><div class="s">${esc(sg.text)}</div></div>
          <div class="v" style="text-align:right">${it.sets} × ${it.min}–${it.max}${ex.timed ? ' s' : ''}${sg.kg ? `<div style="color:var(--accent);font-size:14px">${fmtKg(sg.kg)} kg</div>` : ''}</div></button>`;
      }).join('')}</div>
      <button class="btn" data-act="start" ${act ? 'disabled' : ''}>${act ? 'Termina el entreno a medias' : `Empezar ${esc(day.name)}`}</button>
    </div>`;
  }

  function viewWorkout() {
    const s = active();
    if (!s) return `<div class="screen pushed" data-key="workout">${navbar('Entreno', { back: 'Hoy' })}<div class="empty">No hay ningún entreno en curso.</div></div>`;
    const positions = [...new Set(s.sets.map((x) => x.pos))].sort((a, b) => a - b);
    return `<div class="screen pushed" data-key="workout">
      ${navbar(s.day, { back: 'Hoy', right: '<button class="navbtn bold" data-act="finish">Terminar</button>' })}
      <div class="subtitle" style="text-align:center;padding-top:6px" id="elapsed">${fmtDur(Date.now() - s.start)}</div>
      ${positions.map((pos) => {
        const sets = s.sets.map((x, i) => ({ x, i })).filter((o) => o.x.pos === pos);
        const ex = exOf(sets[0].x.ex); const best = bestE1rm(ex.id, s.id);
        return `<div class="ex"><div class="ex-h"><div class="grow">
          <div class="name">${esc(ex.name)}</div>
          <div class="meta">${sets[0].x.min}–${sets[0].x.max}${ex.timed ? ' s' : ' reps'} · descanso ${fmtClock(sets[0].x.rest)}${best ? ` · récord ${fmtKg(best)} kg` : ''}</div>
          <div class="tip">${esc(ex.cues[0] || '')}</div></div>
          <button class="linkbtn" data-act="exercise" data-id="${ex.id}">Técnica</button></div>
          <div class="sethead"><span>#</span><span>${ex.bodyweight ? 'Lastre' : 'Kg'}</span><span></span><span>${ex.timed ? 'Seg' : 'Reps'}</span><span></span></div>
          ${sets.map((o, n) => `<div class="set ${o.x.done ? 'done' : ''}" data-i="${o.i}">
            <span class="n">${n + 1}</span>
            <input inputmode="decimal" data-field="kg" data-i="${o.i}" value="${o.x.kg != null ? fmtKg(o.x.kg) : ''}" placeholder="${ex.bodyweight ? '0' : 'kg'}">
            <span class="x">×</span>
            <input inputmode="numeric" pattern="[0-9]*" data-field="reps" data-i="${o.i}" value="${o.x.reps ?? ''}" placeholder="${o.x.min}–${o.x.max}">
            <button class="tick" data-act="tick" data-i="${o.i}" aria-label="Serie hecha">${ICONS.tick}</button></div>`).join('')}
          <div class="ex-f"><button class="linkbtn" data-act="add-set" data-pos="${pos}">+ Añadir serie</button>
          <button class="linkbtn gray" data-act="del-set" data-pos="${pos}">Quitar serie</button></div></div>`;
      }).join('')}
      <button class="btn secondary" data-act="add-ex">+ Añadir ejercicio</button>
      <button class="btn danger" style="margin-top:0" data-act="discard">Descartar entreno</button>
    </div>`;
  }

  function viewHistorial() {
    const f = finished();
    return `<div class="screen" data-key="historial">${navbar('', { small: false })}<div class="bigtitle">Historial</div>
      ${!f.length ? '<div class="empty">Aquí aparecerán tus entrenos terminados.</div>' : `<div class="group">${f.map((s) => {
        const d = s.sets.filter((x) => x.done);
        const vol = d.reduce((a, x) => a + (exOf(x.ex).timed ? 0 : (x.kg || 0) * (x.reps || 0)), 0);
        return `<button class="row" data-act="session" data-id="${s.id}"><div class="main"><div class="t">${esc(s.day)}</div>
          <div class="s">${fmtDate(s.start)} · ${fmtDur(s.end - s.start)} · ${d.length} series · ${fmtKg(Math.round(vol))} kg</div></div>${ICONS.chev}</button>`;
      }).join('')}</div>`}</div>`;
  }

  function viewSession(id) {
    const s = db.sessions.find((x) => x.id === id);
    if (!s) return `<div class="screen pushed">${navbar('Entreno', { back: 'Historial' })}</div>`;
    const positions = [...new Set(s.sets.map((x) => x.pos))].sort((a, b) => a - b);
    return `<div class="screen pushed" data-key="session-${id}">${navbar(s.day, { back: 'Historial' })}
      <div class="subtitle" style="padding-top:12px">${fmtDate(s.start)} · ${fmtDur(s.end - s.start)}${s.rpe ? ` · esfuerzo ${s.rpe}/10` : ''}</div>
      ${positions.map((pos) => {
        const sets = s.sets.filter((x) => x.pos === pos && x.done);
        if (!sets.length) return '';
        const ex = exOf(sets[0].ex);
        return `<div class="section-h">${esc(ex.name)}</div><div class="group">${sets.map((x, n) => {
          const v = e1rm(x.kg, x.reps);
          return `<div class="row"><div class="main">${n + 1}. ${x.kg ? `${fmtKg(x.kg)} kg` : (ex.bodyweight ? 'Peso corporal' : '—')} × ${x.reps}${ex.timed ? ' s' : ''}</div><div class="v">${v ? `1RM ${fmtKg(Math.round(v * 10) / 10)}` : ''}</div></div>`;
        }).join('')}</div>`;
      }).join('')}
      <button class="btn danger" data-act="del-session" data-id="${id}">Borrar entreno</button></div>`;
  }

  function lineChart(line, dots = []) {
    const all = [...line, ...dots];
    if (!all.length) return '<div class="empty" style="padding:24px">Aún no hay datos.</div>';
    const W = 340, H = 170, L = 40, R = 10, T = 10, B = 24;
    let x0 = Math.min(...all.map((p) => p.x)), x1 = Math.max(...all.map((p) => p.x));
    let y0 = Math.min(...all.map((p) => p.y)), y1 = Math.max(...all.map((p) => p.y));
    if (x0 === x1) { x0 -= DAY; x1 += DAY; }
    const pad = y1 === y0 ? Math.max(1, y1 * 0.05) : (y1 - y0) * 0.15; y0 -= pad; y1 += pad;
    const X = (x) => L + (x - x0) / (x1 - x0) * (W - L - R);
    const Y = (y) => T + (1 - (y - y0) / (y1 - y0)) * (H - T - B);
    const grid = [0, 0.5, 1].map((f) => { const v = y0 + (y1 - y0) * f; const y = Y(v);
      return `<line x1="${L}" x2="${W - R}" y1="${y}" y2="${y}" stroke="var(--sep)"/><text x="${L - 6}" y="${y + 4}" text-anchor="end" font-size="10" fill="var(--ink2)">${fmtKg(Math.round(v * 10) / 10)}</text>`; }).join('');
    const path = line.map((p, i) => `${i ? 'L' : 'M'}${X(p.x).toFixed(1)},${Y(p.y).toFixed(1)}`).join('');
    const last = line[line.length - 1];
    return `<svg class="chart" viewBox="0 0 ${W} ${H}" role="img">${grid}
      ${dots.map((p) => `<circle cx="${X(p.x)}" cy="${Y(p.y)}" r="3" fill="var(--accent)" opacity=".35"/>`).join('')}
      ${line.length ? `<path d="${path}" fill="none" stroke="var(--accent)" stroke-width="2.5" stroke-linejoin="round" stroke-linecap="round"/>
      <circle cx="${X(last.x)}" cy="${Y(last.y)}" r="4.5" fill="var(--accent)"/>` : ''}
      <text x="${L}" y="${H - 6}" font-size="10" fill="var(--ink2)">${fmtShort(x0)}</text>
      <text x="${W - R}" y="${H - 6}" font-size="10" text-anchor="end" fill="var(--ink2)">${fmtShort(x1)}</text></svg>`;
  }

  function viewProgreso() {
    const lifts = [...new Set(doneSets().filter((d) => e1rm(d.set.kg, d.set.reps)).map((d) => d.set.ex))]
      .sort((a, b) => ((MAIN.indexOf(a) + 1 || 99) - (MAIN.indexOf(b) + 1 || 99)) || exOf(a).name.localeCompare(exOf(b).name));
    const sel = lifts.includes(ui.liftSel) ? ui.liftSel : lifts[0];
    const series = sel ? e1rmSeries(sel) : [];
    const best = series.length ? Math.max(...series.map((p) => p.y)) : 0;
    const gain = series.length > 1 ? series[series.length - 1].y - series[0].y : 0;
    const ws = weights(); const avg = movingAvg(ws); const rate = weeklyRate(ws);
    const per = weeklySets();
    const m = milestones();
    return `<div class="screen" data-key="progreso">${navbar('', { small: false })}<div class="bigtitle">Progreso</div>
      <div class="section-h">Fuerza · 1RM estimado</div>
      ${!lifts.length ? '<div class="group"><div class="row"><div class="main muted">Termina tu primer entreno y aquí verás cómo subes.</div></div></div>' : `
        <div class="chips">${lifts.map((id) => `<button class="chip ${id === sel ? 'on' : ''}" data-act="lift" data-id="${id}">${esc(exOf(id).name)}</button>`).join('')}</div>
        <div class="card" style="margin-top:4px">${lineChart(series)}
        <div class="muted">Récord ${fmtKg(Math.round(best * 10) / 10)} kg${series.length > 1 ? ` · ${gain >= 0 ? '+' : ''}${fmtKg(Math.round(gain * 10) / 10)} kg desde la primera sesión` : ''}</div></div>`}
      <div class="section-h">Series esta semana · objetivo 10</div>
      <div class="group" style="padding:6px 0">${Object.keys(MUSCLES).filter((k) => k !== 'core').map((k) =>
        `<div class="mbar"><span>${esc(MUSCLES[k])}</span><div class="track"><i style="width:${Math.min(100, per[k] / 10 * 100)}%"></i></div><span class="num">${fmtKg(per[k])}</span></div>`).join('')}</div>
      <div class="section-h">Peso corporal</div>
      <div class="card" style="margin-top:0">${lineChart(avg, ws.map((w) => ({ x: parseKey(w.d).getTime(), y: w.kg })))}
        <div class="muted">${avg.length ? `Media 7 días: <b style="color:var(--ink)">${fmtKg(Math.round(avg[avg.length - 1].y * 10) / 10)} kg</b> · proteína orientativa ${Math.round(avg[avg.length - 1].y * 1.6)} g/día<br>` : ''}
        ${rate == null ? 'Con dos semanas de pesajes verás tu ritmo. Para ganar músculo: 0,25–0,5 % por semana.' : `Ritmo ${rate >= 0 ? '+' : ''}${fmtKg(Math.round(rate * 100) / 100)} %/semana. ${rateVerdict(rate)}`}</div>
        <button class="btn secondary" style="width:100%;margin:12px 0 0" data-act="add-weight">Anotar peso de hoy</button></div>
      <div class="section-h">Próximos hitos</div>
      <div class="group" style="padding:6px 0">${m.next.slice(0, 4).map((n) =>
        `<div class="mbar" style="grid-template-columns:1fr 90px"><div><div>${esc(n.title)}</div><div class="track" style="margin-top:6px"><i style="width:${Math.min(100, n.cur / n.target * 100)}%"></i></div></div>
        <span class="num">${n.kg ? `${fmtKg(Math.round(n.cur))}/${fmtKg(Math.round(n.target))} kg` : `${n.cur}/${n.target}`}</span></div>`).join('')}</div>
      ${m.got.length ? `<div class="section-h">Conseguidos (${m.got.length})</div><div class="group">${m.got.map((g) =>
        `<div class="row"><div style="font-size:22px">${g.icon}</div><div class="main">${esc(g.title)}</div><div class="v">${fmtShort(g.date)}</div></div>`).join('')}</div>` : ''}
    </div>`;
  }

  function viewEjercicios() {
    const q = ui.q.toLowerCase();
    const list = EXERCISES.filter((e) => !q || e.name.toLowerCase().includes(q) || MUSCLES[e.primary].toLowerCase().includes(q) || e.equipment.toLowerCase().includes(q));
    const groups = Object.keys(MUSCLES).map((m) => [m, list.filter((e) => e.primary === m)]).filter(([, l]) => l.length);
    return `<div class="screen" data-key="ejercicios">${navbar('', { small: false })}<div class="bigtitle">Ejercicios</div>
      <div class="search"><input type="search" data-field="q" value="${esc(ui.q)}" placeholder="Buscar por nombre, músculo o material"></div>
      <div id="exlist">${exListHtml(groups)}</div></div>`;
  }
  function exListHtml(groups) {
    if (!groups.length) return '<div class="empty">Ningún ejercicio coincide.</div>';
    return groups.map(([m, l]) => `<div class="section-h">${esc(MUSCLES[m])}</div><div class="group">${l.map((e) =>
      `<button class="row" data-act="exercise" data-id="${e.id}"><div class="main"><div class="t">${esc(e.name)}</div><div class="s">${esc(e.equipment)}</div></div>${ICONS.chev}</button>`).join('')}</div>`).join('');
  }

  function viewExercise(id, backLabel) {
    const e = exOf(id);
    return `<div class="screen pushed" data-key="ex-${id}">${navbar(e.name, { back: backLabel })}
      <div class="subtitle" style="padding-top:12px">${esc(MUSCLES[e.primary])}${e.secondary.length ? ` · ${e.secondary.map((m) => esc(MUSCLES[m])).join(', ')}` : ''} · ${esc(e.equipment)}</div>
      <div class="section-h">Claves de técnica</div><div class="group">${e.cues.map((c) => `<div class="cue"><i>✓</i><span>${esc(c)}</span></div>`).join('')}</div>
      <div class="section-h">Errores comunes</div><div class="group">${e.mistakes.map((c) => `<div class="cue bad"><i>✕</i><span>${esc(c)}</span></div>`).join('')}</div>
      ${e.easier || e.harder ? `<div class="section-h">Variantes</div><div class="group">
        ${e.easier ? `<div class="row"><div class="main"><div class="t">${esc(e.easier)}</div><div class="s">Más fácil</div></div></div>` : ''}
        ${e.harder ? `<div class="row"><div class="main"><div class="t">${esc(e.harder)}</div><div class="s">Más difícil</div></div></div>` : ''}</div>` : ''}
      <div class="section-f" style="padding-top:16px">Consejos orientativos, pendientes de revisión por un profesional.</div></div>`;
  }

  function viewSettings() {
    return `<div class="screen pushed" data-key="settings">${navbar('Ajustes', { back: 'Hoy' })}
      <div class="section-h">Plan</div><div class="group">${PLANS.map((p) =>
        `<button class="row" data-act="set-plan" data-id="${p.id}"><div class="main"><div class="t">${esc(p.name)}</div><div class="s">${esc(p.summary)}</div></div>${p.id === db.settings.plan ? '<span class="check">✓</span>' : ''}</button>`).join('')}</div>
      <div class="section-f">Si cambias de plan, empiezas por su primer día. Tu historial se conserva.</div>
      <div class="section-h">Copia de seguridad</div><div class="group">
        <button class="row" data-act="export"><div class="main"><div class="t" style="color:var(--accent)">Exportar mis datos</div><div class="s">Guárdala en Archivos o envíatela</div></div></button>
        <button class="row" data-act="import"><div class="main"><div class="t" style="color:var(--accent)">Importar copia</div></div></button></div>
      <div class="section-f">Tus datos solo están en este iPhone. Exporta una copia de vez en cuando.</div>
      <div class="section-h"> </div><div class="group"><button class="row" data-act="reset"><div class="main t" style="color:var(--bad)">Borrar todos los datos</div></button></div>
      <input type="file" id="import-file" accept="application/json,.json" hidden>
    </div>`;
  }

  // ---------- Render ----------
  function render() {
    const app = $('#app');
    document.querySelectorAll('.screen').forEach((el) => { scrollMemo[el.dataset.key] = el.scrollTop; });
    let html;
    if (!db.settings.setup) html = viewSetup();
    else {
      const base = { hoy: viewHoy, historial: viewHistorial, progreso: viewProgreso, ejercicios: viewEjercicios }[ui.tab]();
      const top = ui.stack[ui.stack.length - 1];
      let over = '';
      if (top) {
        const backLbl = ui.stack.length > 1 ? 'Atrás' : ({ hoy: 'Hoy', historial: 'Historial', progreso: 'Progreso', ejercicios: 'Ejercicios' }[ui.tab]);
        over = { workout: viewWorkout, session: () => viewSession(top.params.id), exercise: () => viewExercise(top.params.id, backLbl), settings: viewSettings }[top.name]();
        if (!top.fresh) over = over.replace('class="screen pushed"', 'class="screen pushed still"');
        top.fresh = false;
      }
      const hideTabs = top && top.name === 'workout';
      html = base + over + (hideTabs ? '' : `<nav class="tabbar">${['hoy', 'historial', 'progreso', 'ejercicios'].map((t) =>
        `<button class="tab ${t === ui.tab ? 'on' : ''}" data-act="tab" data-tab="${t}">${ICONS[t]}<span>${{ hoy: 'Hoy', historial: 'Historial', progreso: 'Progreso', ejercicios: 'Ejercicios' }[t]}</span></button>`).join('')}</nav>`);
    }
    app.innerHTML = html;
    document.querySelectorAll('.screen').forEach((el) => { if (scrollMemo[el.dataset.key]) el.scrollTop = scrollMemo[el.dataset.key]; });
    updateRestBar();
  }

  // ---------- Hojas, avisos ----------
  function sheet(inner) {
    const bg = document.createElement('div'); bg.className = 'sheet-bg';
    const sh = document.createElement('div'); sh.className = 'sheet';
    sh.innerHTML = `<div class="grab"></div>${inner}`;
    document.body.append(bg, sh);
    const close = () => { sh.classList.add('closing'); bg.classList.add('closing'); setTimeout(() => { sh.remove(); bg.remove(); }, 220); };
    bg.addEventListener('click', close);
    return { el: sh, close };
  }
  function toast(icon, title, text) {
    const t = document.createElement('div'); t.className = 'toast';
    t.innerHTML = `<div class="ico">${icon}</div><div><b>${esc(title)}</b><div class="muted">${esc(text)}</div></div>`;
    document.body.append(t);
    setTimeout(() => { t.classList.add('out'); setTimeout(() => t.remove(), 300); }, 3200);
  }

  // ---------- Temporizador de descanso ----------
  const rest = { end: 0, total: 0 };
  function startRest(sec) { rest.total = sec; rest.end = Date.now() + sec * 1000; updateRestBar(); }
  function updateRestBar() {
    let bar = $('.restbar');
    const left = Math.ceil((rest.end - Date.now()) / 1000);
    const inWorkout = ui.stack.length && ui.stack[ui.stack.length - 1].name === 'workout';
    if (left <= 0 || !inWorkout) { if (bar) bar.remove(); return; }
    if (!bar) {
      bar = document.createElement('div'); bar.className = 'restbar';
      bar.innerHTML = '<div class="grow"><div class="lbl">Descanso</div><div class="clock"></div></div><button data-act="rest-add">+15 s</button><button data-act="rest-skip">Saltar</button><div class="prog"><i></i></div>';
      document.body.append(bar);
    }
    bar.querySelector('.clock').textContent = fmtClock(left);
    bar.querySelector('.prog i').style.width = `${(left / rest.total) * 100}%`;
  }
  setInterval(() => {
    if (rest.end) {
      const left = Math.ceil((rest.end - Date.now()) / 1000);
      if (left <= 0) { rest.end = 0; haptic(); beep(); toast('⏱️', 'Descanso terminado', 'A por la siguiente serie.'); }
    }
    updateRestBar();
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
      db.settings.plan = ui.setupPlan || db.settings.plan; db.settings.next = 0; db.settings.setup = true;
      if (kg && kg > 20 && kg < 400) db.weights.push({ d: dayKey(new Date()), kg });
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
        const v = e1rm(x.kg, x.reps); const prev = bestE1rm(x.ex, s.id);
        const inSession = Math.max(0, ...s.sets.filter((y) => y !== x && y.done && y.ex === x.ex).map((y) => e1rm(y.kg, y.reps) || 0));
        if (v && prev && v > prev && v > inSession) toast('🏆', '¡Nuevo récord!', `${ex.name}: 1RM estimado ${fmtKg(Math.round(v * 10) / 10)} kg`);
        startRest(x.rest);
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
      const sh = sheet(`<h2>Añadir ejercicio</h2><div class="search"><input type="search" id="pick-q" placeholder="Buscar"></div><div class="group" id="pick-list"></div>`);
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
        const v = Math.max(...done.filter((x) => x.ex === id).map((x) => e1rm(x.kg, x.reps) || 0));
        return pb && v > pb;
      }).map(([id]) => exOf(id).name);
      const newMs = milestones().got.filter((m) => !before.has(m.id));
      const vol = done.reduce((a, x) => a + (exOf(x.ex).timed ? 0 : (x.kg || 0) * (x.reps || 0)), 0);
      ui.stack = []; ui.tab = 'hoy'; render();
      const sh = sheet(`<h2 style="text-align:center">${recs.length ? '¡Entreno con récords! 🏆' : '¡Entreno completado! 💪'}</h2>
        <div class="stats"><div class="stat"><b>${fmtDur(s.end - s.start)}</b><span>duración</span></div><div class="stat"><b>${done.length}</b><span>series</span></div><div class="stat"><b>${fmtKg(Math.round(vol))}</b><span>kg movidos</span></div></div>
        ${recs.length ? `<div class="section-h">Récords</div><div class="group">${recs.map((r) => `<div class="row">🏆 <div class="main">${esc(r)}</div></div>`).join('')}</div>` : ''}
        ${newMs.length ? `<div class="section-h">Hitos nuevos</div><div class="group">${newMs.map((m) => `<div class="row">${m.icon} <div class="main">${esc(m.title)}</div></div>`).join('')}</div>` : ''}
        <div class="section-h">¿Qué tan duro ha sido? (1–10)</div>
        <div class="rpe">${Array.from({ length: 10 }, (_, i) => `<button data-rpe="${i + 1}">${i + 1}</button>`).join('')}</div>
        <button class="btn" data-ok>Hecho</button>`);
      sh.el.addEventListener('click', (e) => {
        const r = e.target.closest('[data-rpe]');
        if (r) { s.rpe = +r.dataset.rpe; save(); haptic(); sh.el.querySelectorAll('[data-rpe]').forEach((b) => b.classList.toggle('on', b === r)); }
        if (e.target.closest('[data-ok]')) { if (newMs.length) { db.seen.push(...newMs.map((m) => m.id)); save(); } sh.close(); render(); }
      });
    },
    'add-weight'() {
      const sh = sheet(`<h2>Peso de hoy</h2><div class="section-f" style="padding:0 20px 8px">Mejor por la mañana, siempre a la misma hora.</div>
        <div class="field"><input id="w-kg" inputmode="decimal" placeholder="72,5"><span>kg</span></div><button class="btn" data-ok>Guardar</button>`);
      setTimeout(() => $('#w-kg', sh.el).focus(), 350);
      sh.el.addEventListener('click', (e) => {
        if (!e.target.closest('[data-ok]')) return;
        const kg = parseNum($('#w-kg', sh.el).value);
        if (!kg || kg < 20 || kg > 400) { toast('✍️', 'Peso no válido', 'Escribe tu peso en kg.'); return; }
        const k = dayKey(new Date()); db.weights = db.weights.filter((w) => w.d !== k); db.weights.push({ d: k, kg });
        save(); haptic(); sh.close(); render();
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
    'rest-add'() { rest.end += 15000; rest.total += 15; updateRestBar(); },
    'rest-skip'() { rest.end = 0; updateRestBar(); },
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
