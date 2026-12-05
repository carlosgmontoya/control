// Motor de "Sintoniza el PID": simulación del lazo cerrado y generación de desafíos con solución garantizada.
(function (root) {
  // Plantas: G(s) = k / den(s)   (den en potencias descendentes de s)
  const PLANTAS = [
    { id: 'pt2', nombre: 'Elemento PT2', tf: '2 / ((s + 1)(s + 2))', k: 2, den: [1, 3, 2], T: 8, base: { kp: 3, ki: 2, kd: 0.6 } },            // 2/((s+1)(s+2))
    { id: 'tanque', nombre: 'Tanque con bomba', tf: '1 / (2s + 1)', k: 1, den: [2, 1], T: 8, base: { kp: 4, ki: 2, kd: 0 }, defectos: ['lento', 'error', 'integral'] },      // 1/(2s+1)
    { id: 'motor', nombre: 'Motor–generador', tf: '6 / ((s + 1)(s + 2)(s + 3))', k: 6, den: [1, 6, 11, 6], T: 8, base: { kp: 1.5, ki: 1, kd: 0.4 } }   // 6/((s+1)(s+2)(s+3))
  ];
  const STEP = 1.5;

  function simular(pl, g) {
    const n = pl.den.length - 1, a = pl.den.map(c => c / pl.den[0]), b = pl.k / pl.den[0];
    const dt = pl.T / 4000, N = 4000;
    let x = new Array(n).fill(0), I = 0, yf = 0;   // yf: salida filtrada para el derivativo
    const Tf = 0.05 * pl.T / 8;
    const ys = new Float64Array(N + 1);
    let unstable = false;
    const out = st => b * st[0];
    for (let i = 0; i <= N; i++) {
      const y = out(x); ys[i] = y;
      if (!isFinite(y) || Math.abs(y) > 20) { unstable = true; for (let j = i; j <= N; j++) ys[j] = y > 0 ? 20 : -20; break }
      const e = 1 - y;
      const dTerm = g.kd * (y - yf) / Tf;          // derivativo sobre la medición, filtrado
      const u = g.kp * e + g.ki * I - dTerm;
      // planta en forma canónica controlable: x' = A x + B u
      const dx = new Array(n);
      for (let k = 0; k < n - 1; k++) dx[k] = x[k + 1];
      let s = u; for (let k = 0; k < n; k++) s -= a[n - k] * x[k]; dx[n - 1] = s;
      for (let k = 0; k < n; k++) x[k] += dt * dx[k];
      I += dt * e; yf += dt * (y - yf) / Tf;
    }
    return { ys, dt, unstable };
  }

  function metricas(pl, r) {
    const { ys, dt } = r, N = ys.length - 1;
    if (r.unstable) return { mp: Infinity, ts: Infinity, ess: Infinity, inestable: true };
    // oscilación que no se amortigua: comparar amplitud en el último cuarto
    let max = -Infinity; for (let i = 0; i <= N; i++) if (ys[i] > max) max = ys[i];
    const mp = Math.max(0, (max - 1) * 100);
    let ts = 0; for (let i = N; i >= 0; i--) if (Math.abs(ys[i] - 1) > 0.02) { ts = (i + 1) * dt; break }
    let tail = 0; for (let i = Math.floor(N * 0.9); i <= N; i++) tail = Math.max(tail, Math.abs(ys[i] - 1));
    const ess = Math.abs(ys[N] - 1) * 100;
    return { mp, ts: ts >= N * dt ? Infinity : ts, ess, tail: tail * 100, inestable: false };
  }

  const ganancias = (pl, n) => ({
    kp: pl.base.kp * Math.pow(STEP, n.kp),
    ki: n.ki === null ? 0 : (pl.base.ki || 0.5) * Math.pow(STEP, n.ki),
    kd: n.kd === null ? 0 : (pl.base.kd || 0.3) * Math.pow(STEP, n.kd)
  });

  // Distancia a la meta (0 = cumple)
  function distancia(m, meta) {
    if (m.inestable) return 50;
    const ts = isFinite(m.ts) ? m.ts : meta.T;
    return Math.max(0, m.mp - meta.mp) / Math.max(meta.mp, 2) + Math.max(0, ts - meta.ts) / meta.ts + Math.max(0, m.ess - 2) / 10;
  }
  const cumple = (m, meta) => !m.inestable && m.mp <= meta.mp + 1e-9 && m.ts <= meta.ts + 1e-9 && m.ess <= 2;

  // Defectos: cuánto se aleja la sintonía inicial de la buena (en pasos de ×1.5)
  const DEFECTOS = [
    { id: 'sobrepaso', txt: 'Sobrepasa demasiado la referencia y oscila', d: { kp: 2, ki: 0, kd: -2 }, ver: (m, t) => m.mp > t.mp },
    { id: 'lento', txt: 'Responde demasiado lento', d: { kp: -2, ki: -3, kd: 0 }, ver: (m, t) => m.mp <= t.mp && m.ts > t.ts },
    { id: 'error', txt: 'No llega a la referencia: se queda corto', d: { kp: 0, ki: 'off', kd: 0 }, ver: (m) => m.ess > 2 },
    { id: 'integral', txt: 'Oscila lento y tarda mucho en asentarse', d: { kp: 0, ki: 2, kd: 0 }, ver: (m, t) => m.mp > t.mp },
    { id: 'derivativo', txt: 'Sobrepasa la referencia', d: { kp: 1, ki: 0, kd: 'off' }, ver: (m, t) => m.mp > t.mp }
  ];
  // Mueve una ganancia un paso (×1.5). Ki y Kd pueden estar apagados (null).
  function mover(n, g, dir) {
    n = { ...n };
    if (n[g] === null) { if (dir > 0) n[g] = -2 }
    else { n[g] += dir; if (g !== 'kp' && n[g] < -4) n[g] = null; if (g === 'kp' && n[g] < -6) n[g] = -6; if (n[g] > 6) n[g] = 6 }
    return n;
  }
  // ¿Se resuelve en pocos pasos eligiendo siempre el ajuste que más acerca a la meta?
  function resoluble(pl, ini, meta) {
    let n = ini, m = metricas(pl, simular(pl, ganancias(pl, n)));
    for (let k = 0; k < 6; k++) {
      if (cumple(m, meta)) return k;
      let best = null;
      for (const g of ['kp', 'ki', 'kd']) for (const dir of [1, -1]) {
        if (g === 'kd' && !pl.base.kd) continue;
        const n2 = mover(n, g, dir); if (JSON.stringify(n2) === JSON.stringify(n)) continue;
        const m2 = metricas(pl, simular(pl, ganancias(pl, n2))), d2 = distancia(m2, meta);
        if (!best || d2 < best.d) best = { d: d2, n: n2, m: m2 };
      }
      n = best.n; m = best.m;
    }
    return cumple(m, meta) ? 6 : -1;
  }


  function nuevoDesafio(rand) {
    rand = rand || Math.random;
    for (let intento = 0; intento < 60; intento++) {
      const pl = PLANTAS[Math.floor(rand() * PLANTAS.length)];
      const defs = DEFECTOS.filter(d => !pl.defectos || pl.defectos.includes(d.id));
      const def = defs[Math.floor(rand() * defs.length)];
      if (def.d.kd === 'off' && !pl.base.kd) continue;
      const buena = { kp: 0, ki: 0, kd: pl.base.kd ? 0 : null };
      const mb = metricas(pl, simular(pl, ganancias(pl, buena)));
      if (mb.inestable || !isFinite(mb.ts)) continue;
      const meta = { mp: Math.max(5, Math.ceil((mb.mp * 1.25 + 2) / 5) * 5), ts: Math.ceil(mb.ts * 1.3 * 10) / 10, T: pl.T };
      const ini = { kp: buena.kp + (def.d.kp || 0), ki: def.d.ki === 'off' ? null : buena.ki + def.d.ki, kd: def.d.kd === 'off' ? null : (buena.kd === null ? null : buena.kd + def.d.kd) };
      const mi = metricas(pl, simular(pl, ganancias(pl, ini)));
      meta.T = pl.T;
      if (cumple(mi, meta) || !def.ver(mi, meta)) continue;   // el defecto debe notarse tal como se describe
      if (resoluble(pl, ini, meta) < 1) continue;              // y tener solución con ajustes razonables
      return { planta: pl.id, defecto: def.id, meta, ini, buena };
    }
    throw new Error('sin desafío');
  }

  const api = { PLANTAS, DEFECTOS, STEP, simular, metricas, ganancias, distancia, cumple, mover, resoluble, nuevoDesafio };
  if (typeof module !== 'undefined') module.exports = api; else root.SINT = api;
})(this);
