// Cuenta única para todos los juegos (Supabase Auth) y registro de puntos.
// Requiere cargar antes comun/config.js y la librería supabase-js.
(function () {
  // ---- Modo carrera: el juego está dentro de la página "Carrera" (iframe) ----
  // ?carrera=1&semilla=XYZ → mismo desafío para todos (azar con semilla), sin menú y sin guardar puntos aquí.
  const QS = new URLSearchParams(location.search);
  const CARRERA = QS.get('carrera') === '1' && window.parent !== window;
  if (CARRERA) {
    let h = 1779033703 ^ (QS.get('semilla') || '').length;
    for (const ch of (QS.get('semilla') || 'x')) { h = Math.imul(h ^ ch.charCodeAt(0), 3432918353); h = (h << 13) | (h >>> 19) }
    let a = h >>> 0;
    Math.random = function () { a |= 0; a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296 };
    document.documentElement.classList.add('carrera');
    const st = document.createElement('style');
    st.textContent = 'html.carrera .solo-normal{display:none!important}';
    document.head.appendChild(st);
  }
  // ---- Modo torneo: un juego de grupo (Carrera, Plano S en línea) dentro de la página "Torneo" ----
  // ?torneo=1&sala=…&n=…&host=0|1&hasta=… → sin menú, sin guardar en el score general; los puntos van al torneo.
  const TORNEO = QS.get('torneo') === '1' && window.parent !== window;
  if (TORNEO) {
    document.documentElement.classList.add('carrera');
    const st = document.createElement('style');
    st.textContent = 'html.carrera .solo-normal{display:none!important}';
    document.head.appendChild(st);
  }
  const aTorneo = (tipo, extra) => { if (TORNEO) window.parent.postMessage(Object.assign({ torneo: true, tipo }, extra || {}), location.origin) };
  const avisar = tipo => { if (CARRERA) window.parent.postMessage({ carrera: true, tipo }, location.origin) };
  const C = window.PLANS_CONFIG || {};
  const sb = (C.SUPABASE_URL && C.SUPABASE_ANON_KEY && window.supabase)
    ? window.supabase.createClient(C.SUPABASE_URL, C.SUPABASE_ANON_KEY) : null;
  let user = null;
  const fns = [];
  const emit = () => fns.forEach(f => { try { f(user) } catch (e) { } });
  const ready = sb
    ? sb.auth.getSession().then(({ data }) => { user = data.session ? data.session.user : null; emit(); return user })
      .catch(() => null)
    : Promise.resolve(null);
  if (sb) sb.auth.onAuthStateChange((_e, s) => {
    const u = s ? s.user : null;
    if ((u && u.id) !== (user && user.id)) { user = u; emit() }
  });
  const nombre = u => String((u && u.user_metadata && u.user_metadata.nombre) || (u && u.email) || 'Estudiante').slice(0, 40);

  async function miTotal() {
    if (!sb || !user) return null;
    const { data } = await sb.from('ranking').select('total,desafios').eq('user_id', user.id).maybeSingle();
    return data ? data.total : 0;
  }
  // Total y puesto en la tabla general (1 = primer lugar).
  async function miPuesto() {
    const total = await miTotal();
    if (total == null) return null;
    const { count } = await sb.from('ranking').select('user_id', { count: 'exact', head: true }).gt('total', total);
    return { total, puesto: (count || 0) + 1 };
  }

  // Barra de navegación común: menú de juegos + quién juega, su total y su puesto.
  const MENU = [['', 'Inicio'], ['torneo/', 'Torneo'], ['emparejar/', 'Empareja'], ['plan-s-en-linea/', 'Plano S en línea'], ['realimentacion/', 'Ponle la realimentación'], ['nivel/', 'Cierra el lazo'], ['armar-lazo/', 'Arma el lazo'], ['sintoniza/', 'Sintoniza el PID'], ['carrera/', 'Carrera (4 jugadores)']];
  function barra(home) {
    if (CARRERA || TORNEO) return { refrescar() { } };
    home = home || '../';
    const st = document.createElement('style');
    st.textContent = '.cnav{position:sticky;top:0;z-index:50;background:#1d2327;color:#f4f7f5;font:600 14px/1.3 Archivo,system-ui,sans-serif;' +
      'display:flex;flex-wrap:wrap;align-items:center;gap:4px 16px;padding:6px max(3vw,12px)}' +
      '.cnav nav{display:flex;gap:4px;overflow-x:auto;flex:1 1 auto;scrollbar-width:none}' +
      '.cnav nav a{flex:none;color:#f4f7f5;text-decoration:none;padding:8px 10px;border-radius:8px;white-space:nowrap}' +
      '.cnav nav a:hover,.cnav nav a:focus-visible{background:rgba(255,255,255,.12);outline:none}' +
      '.cnav nav a[aria-current=page]{background:#ffcc4d;color:#1d2327}' +
      '.cnav .who{white-space:nowrap;opacity:.92}.cnav .who a{color:#ffcc4d;text-decoration:none}';
    document.head.appendChild(st);
    const b = document.createElement('div');
    b.className = 'cnav';
    const nav = document.createElement('nav');
    nav.setAttribute('aria-label', 'Juegos');
    const here = location.pathname.replace(/index\.html$/, '');
    MENU.forEach(([path, label]) => {
      const a = document.createElement('a');
      a.href = home + path;
      a.textContent = label;
      const abs = new URL(a.href, location.href).pathname;
      if (abs === here) a.setAttribute('aria-current', 'page');
      nav.append(a);
    });
    const who = document.createElement('span');
    who.className = 'who';
    who.setAttribute('role', 'status');
    b.append(nav, who);
    document.body.prepend(b);
    const pintar = async () => {
      who.textContent = '';
      if (!sb) { who.textContent = 'Modo práctica (tabla no configurada)'; return }
      if (!user) {
        who.append('Modo práctica: no sumas puntos · ');
        const a = document.createElement('a'); a.href = home; a.textContent = 'Iniciar sesión'; who.append(a); return
      }
      who.textContent = nombre(user);
      const r = await miPuesto();
      if (r && user) who.textContent = nombre(user) + ' · ' + r.total + ' pts · puesto ' + r.puesto;
    };
    fns.push(pintar);
    ready.then(pintar);
    window.__barra = { refrescar: pintar };
    return window.__barra;
  }

  async function guardar(juego, puntos, extra) {
    extra = extra || {};
    if (CARRERA) return { ok: false, motivo: 'carrera' };
    if (TORNEO) return { ok: false, motivo: 'torneo' };
    if (!sb || !user) return { ok: false, motivo: 'sin-sesion' };
    puntos = Math.max(-1000, Math.min(1000, Math.round(puntos)));   // los errores se guardan en negativo
    if (!puntos) return { ok: false, motivo: 'cero' };
    const { error } = await sb.from('scores').insert({
      juego, nombre: nombre(user), puntos,
      aciertos: Math.min(10, extra.aciertos || 0), errores: extra.errores || 0, segundos: extra.segundos || 0
    });
    return { ok: !error, error };
  }

  // Evita sumar dos veces el mismo logro el mismo día (por cuenta y navegador).
  function unaVezHoy(clave) {
    if (!user) return false;
    const d = new Date(), hoy = d.getFullYear() + '-' + (d.getMonth() + 1) + '-' + d.getDate();
    const k = 'pts:' + user.id + ':' + clave + ':' + hoy;
    try { if (localStorage.getItem(k)) return false; localStorage.setItem(k, '1') } catch (e) { }
    return true;
  }

  // Da puntos por un logro de una sola vez al día y devuelve el texto para mostrar.
  async function premiar(juego, clave, puntos, extra) {
    if (!sb) return '';
    if (!user) return 'Inicia sesión en la página de inicio para sumar estos puntos a tu cuenta.';
    if (!unaVezHoy(juego + ':' + clave)) return 'Ya sumaste los puntos de este reto hoy; vuelve mañana o prueba otro.';
    const r = await guardar(juego, puntos, extra);
    if (window.__barra) window.__barra.refrescar();
    return r.ok ? '+' + Math.round(puntos) + ' puntos para tu cuenta.' : 'No se pudieron guardar los puntos.';
  }

  window.CUENTA = { sb, ready, user: () => user, nombre, onUser: f => fns.push(f), guardar, barra, miTotal, miPuesto, premiar, carrera: CARRERA, avisar, torneo: TORNEO, aTorneo, qs: QS };
})();
