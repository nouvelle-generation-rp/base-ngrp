'use strict';

const AA = window.AA = {
  state: { staff: false, perms: {} },
  config: {},
  tools: {},
  myId: null,
  mode: null,
  pages: [],
  page: null,
  timers: [],
  openReports: 0,
};

const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));

AA.resource = () => (typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'Aa_admin');

AA.post = (endpoint, body) => fetch(`https://${AA.resource()}/${endpoint}`, {
  method: 'POST',
  headers: { 'Content-Type': 'application/json; charset=UTF-8' },
  body: JSON.stringify(body || {}),
}).then((r) => r.json()).catch(() => ({ ok: false, error: 'fetch_failed' }));

AA.rpc = (name, args) => AA.post('rpc', { name, args: args || {} });
AA.client = (name, args) => AA.post('client', { name, args: args || {} });

// Textes -----------------------------------------------------------------------
const ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
AA.esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ESC[c]);

AA.ERR = {
  unavailable: 'Pas encore disponible sur ce serveur.', offline_only: 'Seulement quand le joueur est déconnecté.',
  no_access: 'Réservé au staff.', no_permission: 'Tu n\'as pas la permission.', off_duty: 'Prends ton service d\'abord.',
  not_found: 'Introuvable.', offline: 'Le joueur doit être connecté.', protected: 'Impossible sur ce joueur (rang égal ou supérieur).',
  no_reason: 'Indique une raison.', invalid_duration: 'Durée invalide.', already_banned: 'Ce joueur est déjà banni.',
  already_unbanned: 'Ce ban est déjà levé.', self: 'Impossible sur toi-même.', no_position: 'Aucune position précédente.',
  too_fast: 'Doucement…', invalid: 'Valeur invalide.', empty: 'Champ vide.', server_error: 'Erreur serveur (voir la console du serveur).',
  timeout: 'Le serveur ne répond pas.', fetch_failed: 'Interface déconnectée du jeu.', client_error: 'Erreur côté jeu (F8).',
  invalid_model: 'Modèle de véhicule inconnu.', no_vehicle: 'Aucun véhicule à proximité.', no_waypoint: 'Pose d\'abord un marqueur sur la carte.',
  invalid_plate: 'Plaque invalide (8 caractères max, lettres et chiffres).', plate_taken: 'Cette plaque existe déjà.',
  insert_failed: 'Enregistrement impossible en base.', invalid_account: 'Compte invalide.', invalid_amount: 'Montant invalide.',
  unknown_job: 'Métier ou grade inconnu.', unknown_item: 'Objet inconnu.', too_heavy: 'Le joueur ne peut pas porter ça.',
  give_failed: 'Don refusé.', remove_failed: 'Suppression impossible.', missing_resource: 'Ressource nécessaire non démarrée.',
  weather_locked: 'Météo bloquée par le planificateur de ps_meteo.', confirm: 'Confirmation incorrecte.', not_jailed: 'Ce joueur n\'est pas en prison.',
  protected_resource: 'Ressource protégée.', already_started: 'Déjà démarrée.', not_started: 'Pas démarrée.', busy: 'Déjà en cours.',
  insufficient_funds: 'Solde insuffisant.', invalid_name: 'Nom invalide (16 caractères max).', invalid_date: 'Date invalide (JJ/MM/AAAA).',
  already_open: 'Tu as déjà un report en cours.', cooldown: 'Attends un peu avant un nouveau report.', not_loaded: 'Personnage pas encore chargé.',
  disabled: 'Fonction désactivée.', no_cell: 'Enregistre d\'abord /prison_cellule et /prison_sortie.', failed: 'Action impossible.', unknown_action: 'Action inconnue (ressource à jour ?).',
  no_outfit: 'Aucune tenue staff pour ton grade (et ton sexe) : à créer dans Staff > Grades et permissions > Tenue staff.',
  outfit_ped: 'La tenue staff ne va que sur un personnage homme ou femme standard (pas sur un ped).',
  outfit_sex: "Ton personnage n'est pas du même sexe que cette tenue : essai impossible.",
  server_down: "La partie serveur d'Aa_admin ne tourne pas (erreur au démarrage : voir la console du serveur).",
  too_far: 'Cible trop loin.', vehicle_occupied: 'Des joueurs sont dans le véhicule.', vehicle_empty: 'Personne dans le véhicule.',
  invalid_outfit: 'Tenue invalide (aucune pièce, ou numéros incorrects).', not_wearing: 'Tu ne portes pas la tenue staff.',
  invalid_level: 'Niveau invalide (1 à 99).', level_too_high: 'Tu ne peux pas créer un grade de niveau égal ou supérieur au tien.',
};
AA.err = (code) => AA.ERR[code] || `Action impossible (${code}).`;

AA.money = (n) => `${Math.round(Number(n) || 0).toLocaleString('fr-FR')} ${AA.config.currency || '€'}`;
AA.short = (n) => {
  n = Number(n) || 0;
  const a = Math.abs(n);
  if (a >= 1e9) return `${(n / 1e9).toFixed(2).replace(/\.?0+$/, '')} Md`;
  if (a >= 1e6) return `${(n / 1e6).toFixed(2).replace(/\.?0+$/, '')} M`;
  if (a >= 1e4) return `${(n / 1e3).toFixed(1).replace(/\.0$/, '')} k`;
  return Math.round(n).toLocaleString('fr-FR');
};
AA.date = (ts) => (ts ? new Date(ts * 1000).toLocaleString('fr-FR', { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' }) : '—');
AA.time = (ts) => (ts ? new Date(ts * 1000).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' }) : '');
AA.dur = (s) => {
  s = Math.max(0, Math.floor(Number(s) || 0));
  const d = Math.floor(s / 86400); const h = Math.floor((s % 86400) / 3600); const m = Math.floor((s % 3600) / 60);
  if (d) return `${d} j ${h} h`;
  if (h) return `${h} h ${String(m).padStart(2, '0')}`;
  if (m) return `${m} min`;
  return `${s} s`;
};

// Droits -----------------------------------------------------------------------
AA.can = (perm) => !!(AA.state.perms && AA.state.perms[perm]);
AA.canAny = (list) => list.some(AA.can);
AA.onDuty = () => !AA.state.dutyRequired || !!AA.state.duty;

AA.group = (name) => (AA.config.groups || []).find((g) => g.name === name) || { name, label: name || 'Joueur', color: '#94a3b8', level: 0 };
AA.groupBadge = (name) => {
  const g = AA.group(name);
  if (!g.level) return '';
  return `<span class="badge" style="background:${AA.esc(g.color)}22;color:${AA.esc(g.color)}">${AA.esc(g.label)}</span>`;
};

// Notifications et exécution -----------------------------------------------------
const NTF = {
  success: { icon: '✓', title: 'C\'est fait', ms: 4500 },
  error: { icon: '✕', title: 'Impossible', ms: 6500 },
  warning: { icon: '!', title: 'Attention', ms: 7000 },
  info: { icon: 'i', title: 'Information', ms: 6000 },
  action: { icon: '➜', title: 'Action staff', ms: 5000 },
  sanction: { icon: '⚖', title: 'Sanction', ms: 12000 },
  report: { icon: '✉', title: 'Report', ms: 12000 },
};

function closeNotif(el) {
  if (!el || el.classList.contains('leaving')) return;
  el.classList.add('leaving');
  setTimeout(() => el.remove(), 280);
}

/**
 * Carte de notification sur le côté de l'écran (même panel fermé).
 * AA.notify({ type, title, message, fields: [{ label, value }], duration })
 */
AA.notify = (opts) => {
  const o = opts || {};
  const type = NTF[o.type] ? o.type : 'info';
  const def = NTF[type];
  const ms = Math.max(2000, Number(o.duration) || def.ms);
  const box = $('#notifs');
  const el = document.createElement('div');
  el.className = `ntf ntf-${type}`;
  const fields = Array.isArray(o.fields) ? o.fields.filter((f) => f && f.value !== undefined && f.value !== null && f.value !== '') : [];
  el.innerHTML = `
    <div class="ntf-icon">${def.icon}</div>
    <div class="ntf-body">
      <div class="ntf-head"><span class="ntf-title">${AA.esc(o.title || def.title)}</span><span class="ntf-time">${new Date().toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' })}</span></div>
      ${o.message ? `<div class="ntf-msg">${AA.esc(o.message)}</div>` : ''}
      ${fields.length ? `<dl class="ntf-fields">${fields.map((f) => `<dt>${AA.esc(f.label)}</dt><dd>${AA.esc(f.value)}</dd>`).join('')}</dl>` : ''}
    </div>
    <div class="ntf-bar"><i style="animation-duration:${ms}ms"></i></div>`;
  box.prepend(el);
  // jamais plus de 5 cartes : les plus anciennes partent
  const cards = $$('.ntf:not(.leaving)', box);
  for (let i = 5; i < cards.length; i += 1) closeNotif(cards[i]);
  setTimeout(() => closeNotif(el), ms);
  return el;
};

/** Message court (retour d'une action du panel) */
AA.toast = (message, type = 'info', ms) => AA.notify({ type, message, duration: ms });

/** Appel serveur + message d'erreur / de succès automatique */
AA.run = async (name, args, okMessage) => {
  const r = await AA.rpc(name, args);
  if (r && r.ok) { if (okMessage) AA.toast(okMessage, 'success'); } else AA.toast(AA.err(r && r.error), 'error');
  return r || { ok: false };
};
AA.runClient = async (name, args, okMessage) => {
  const r = await AA.client(name, args);
  if (r && r.ok) { if (okMessage) AA.toast(okMessage, 'success'); } else AA.toast(AA.err(r && r.error), 'error');
  return r || { ok: false };
};

// Modale -----------------------------------------------------------------------
let modalResolve = null;

function closeModal(value) {
  $('#modal').classList.add('hidden');
  $('.modal-box').classList.remove('wide');
  const resolve = modalResolve;
  modalResolve = null;
  if (resolve) resolve(value);
}
AA.closeModal = () => closeModal(null);
AA.modalOpen = () => !$('#modal').classList.contains('hidden');

function fieldHtml(f) {
  const id = `f_${f.name}`;
  const v = f.value ?? '';
  if (f.type === 'select') {
    const opts = (f.options || []).map((o) => {
      const val = typeof o === 'object' ? o.value : o;
      const lab = typeof o === 'object' ? o.label : o;
      return `<option value="${AA.esc(val)}" ${String(val) === String(v) ? 'selected' : ''}>${AA.esc(lab)}</option>`;
    }).join('');
    return `<label class="field">${AA.esc(f.label)}<select id="${id}" data-name="${AA.esc(f.name)}">${opts}</select></label>`;
  }
  if (f.type === 'textarea') {
    return `<label class="field">${AA.esc(f.label)}<textarea id="${id}" data-name="${AA.esc(f.name)}" placeholder="${AA.esc(f.placeholder || '')}" maxlength="${f.max || 1000}">${AA.esc(v)}</textarea></label>`;
  }
  if (f.type === 'color') {
    return `<label class="field">${AA.esc(f.label)}<input type="color" id="${id}" data-name="${AA.esc(f.name)}" value="${AA.esc(v || '#3b82f6')}" style="height:2.4rem;padding:.2rem"/></label>`;
  }
  if (f.type === 'checkbox') {
    return `<label class="check"><input type="checkbox" id="${id}" data-name="${AA.esc(f.name)}" ${v ? 'checked' : ''}/> ${AA.esc(f.label)}</label>`;
  }
  if (f.type === 'datalist') {
    const opts = (f.options || []).map((o) => `<option value="${AA.esc(o)}"></option>`).join('');
    return `<label class="field">${AA.esc(f.label)}<input type="text" id="${id}" data-name="${AA.esc(f.name)}" list="${id}_l" value="${AA.esc(v)}" placeholder="${AA.esc(f.placeholder || '')}" maxlength="${f.max || 300}"/><datalist id="${id}_l">${opts}</datalist></label>`;
  }
  if (f.type === 'pick') {
    return `<div class="field" data-pick="${AA.esc(f.name)}"><span>${AA.esc(f.label)}</span><input type="search" id="${id}_q" autocomplete="off" placeholder="${AA.esc(f.placeholder || 'Rechercher…')}"/><input type="hidden" id="${id}" data-name="${AA.esc(f.name)}" value="${AA.esc(v)}"/><div class="pick-meta" id="${id}_meta"></div><div class="pick-list" id="${id}_list"></div></div>`;
  }
  const type = f.type === 'number' ? 'number' : 'text';
  return `<label class="field">${AA.esc(f.label)}<input type="${type}" id="${id}" data-name="${AA.esc(f.name)}" value="${AA.esc(v)}" placeholder="${AA.esc(f.placeholder || '')}" ${f.min !== undefined ? `min="${f.min}"` : ''} ${f.max !== undefined && type === 'number' ? `max="${f.max}"` : ''} ${type === 'text' ? `maxlength="${f.max || 300}"` : ''}/></label>`;
}

function wirePicks(fields) {
  for (const f of fields) {
    if (f.type !== 'pick') continue;
    const options = f.options || [];
    for (let i = 0; i < options.length; i++) {
      const o = options[i];
      if (!o._h) o._h = `${o.label || ''} ${o.value || ''}`.toLowerCase();
    }
    const q = $(`#f_${f.name}_q`);
    const hidden = $(`#f_${f.name}`);
    const list = $(`#f_${f.name}_list`);
    const meta = $(`#f_${f.name}_meta`);
    const render = () => {
      const words = q.value.trim().toLowerCase().split(/\s+/).filter(Boolean);
      const hits = [];
      for (let i = 0; i < options.length && hits.length < 50; i++) {
        const hay = options[i]._h;
        let ok = true;
        for (let w = 0; w < words.length; w++) {
          if (!hay.includes(words[w])) { ok = false; break; }
        }
        if (ok) hits.push(options[i]);
      }
      meta.textContent = words.length
        ? `${hits.length}${hits.length === 50 ? '+' : ''} affiché(s) · ${options.length} au total`
        : `${options.length} objets · tape un nom ou un code`;
      list.innerHTML = hits.length ? hits.map((o) => `<button type="button" class="pick${hidden.value === o.value ? ' on' : ''}" data-v="${AA.esc(o.value)}"><span>${AA.esc(o.label)}</span><small>${AA.esc(o.value)}</small></button>`).join('') : '<div class="empty">Aucun objet.</div>';
    };
    q.addEventListener('input', render);
    q.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter') return;
      e.preventDefault();
      e.stopPropagation();
      const buttons = list.querySelectorAll('.pick');
      if (buttons.length === 1) buttons[0].click();
    });
    list.addEventListener('click', (e) => {
      const btn = e.target.closest('[data-v]');
      if (!btn) return;
      hidden.value = btn.dataset.v;
      const chosen = options.find((o) => o.value === hidden.value);
      q.value = chosen ? chosen.label : hidden.value;
      render();
    });
    render();
  }
}

/**
 * AA.modal({ title, html, fields, confirm, danger, wide, cancel }) → valeurs | true | null
 */
AA.modal = (opts) => new Promise((resolve) => {
  if (modalResolve) closeModal(null);
  modalResolve = resolve;
  $('#modalTitle').textContent = opts.title || '';
  const fields = opts.fields || [];
  $('#modalBody').innerHTML = `${opts.danger && opts.warning ? `<div class="danger-box">${AA.esc(opts.warning)}</div>` : ''}${opts.html || ''}${fields.map(fieldHtml).join('')}`;
  wirePicks(fields);
  const foot = $('#modalFoot');
  foot.innerHTML = '';
  if (opts.cancel !== false) {
    const cancel = document.createElement('button');
    cancel.type = 'button';
    cancel.className = 'btn ghost';
    cancel.textContent = opts.confirm === false ? 'Fermer' : 'Annuler';
    cancel.onclick = () => closeModal(null);
    foot.appendChild(cancel);
  }
  if (opts.confirm !== false) {
    const ok = document.createElement('button');
    ok.type = 'button';
    ok.className = `btn ${opts.danger ? 'bad' : ''}`;
    ok.textContent = opts.confirm || 'Valider';
    ok.onclick = () => {
      if (!fields.length) return closeModal(true);
      const values = {};
      for (const f of fields) {
        const input = $(`#f_${f.name}`);
        let v = f.type === 'checkbox' ? input.checked : input.value.trim();
        if (f.type === 'pick' && !v) {
          const typed = ($(`#f_${f.name}_q`).value || '').trim().toLowerCase();
          const exact = (f.options || []).find((o) => o.value.toLowerCase() === typed || String(o.label).toLowerCase() === typed);
          if (exact) v = exact.value;
        }
        if (f.type === 'number' && v !== '') v = Number(v);
        if (f.required && (v === '' || v === null)) { input.focus(); return; }
        values[f.name] = v;
      }
      closeModal(values);
    };
    foot.appendChild(ok);
  }
  $('.modal-box').classList.toggle('wide', !!opts.wide);
  $('#modal').classList.remove('hidden');
  const first = $('#modalBody input, #modalBody textarea, #modalBody select');
  if (first) setTimeout(() => first.focus(), 30);
});

AA.confirm = (title, text, danger = false) => AA.modal({ title, html: `<p>${AA.esc(text)}</p>`, confirm: 'Confirmer', danger });

$('#modal').addEventListener('mousedown', (e) => { if (e.target.id === 'modal') closeModal(null); });
$('[data-modal-close]').addEventListener('click', () => closeModal(null));
document.addEventListener('keydown', (e) => {
  if (e.key === 'Enter' && AA.modalOpen() && e.target.tagName === 'INPUT' && !String(e.target.id).endsWith('_q')) {
    const ok = $('#modalFoot .btn:last-child');
    if (ok) ok.click();
  }
});

// Pages ------------------------------------------------------------------------
/** AA.page({ id, label, icon, perms: [...], render(view, params), leave() }) */
AA.addPage = (def) => { AA.pages.push(def); };
// Les minuteries d'une page ne travaillent que panel ouvert
AA.every = (fn, ms) => { const id = setInterval(() => { if (AA.mode === 'panel') fn(); }, ms); AA.timers.push(id); return id; };
AA.clearTimers = () => { AA.timers.forEach(clearInterval); AA.timers = []; };

AA.debounce = (fn, ms) => {
  let t = null;
  return (...args) => { clearTimeout(t); t = setTimeout(() => fn(...args), ms); };
};

/** Délégation des clics sur [data-act] */
AA.bind = (root, handlers) => {
  root.addEventListener('click', (e) => {
    const el = e.target.closest('[data-act]');
    if (!el || !root.contains(el) || el.disabled) return;
    const fn = handlers[el.dataset.act];
    if (fn) fn(el, e);
  });
};

AA.svg = {
  home: '<path d="M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z"/>',
  users: '<path d="M16 11a3 3 0 1 0-3-3 3 3 0 0 0 3 3zm-8 0a3 3 0 1 0-3-3 3 3 0 0 0 3 3zm0 2c-2.7 0-7 1.3-7 4v3h14v-3c0-2.7-4.3-4-7-4zm8 0c-.3 0-.7 0-1.1.1A4.4 4.4 0 0 1 17 17v3h6v-3c0-2.7-4.3-4-7-4z"/>',
  flag: '<path d="M5 3v18h2v-7h5l1 2h7V5h-6l-1-2z"/>',
  gavel: '<path d="M2 21h12v-2H2zM5.2 8.2l2.8-2.8 11.3 11.3-2.8 2.8zM12.3 1.1l5.7 5.6-2.8 2.9-5.7-5.7zM3.8 9.6l5.6 5.7-2.8 2.8-5.7-5.6z"/>',
  car: '<path d="M18.9 6a1.5 1.5 0 0 0-1.4-1h-11a1.5 1.5 0 0 0-1.4 1L3 12v8a1 1 0 0 0 1 1h1a1 1 0 0 0 1-1v-1h12v1a1 1 0 0 0 1 1h1a1 1 0 0 0 1-1v-8zM6.5 16A1.5 1.5 0 1 1 8 14.5 1.5 1.5 0 0 1 6.5 16zm11 0a1.5 1.5 0 1 1 1.5-1.5 1.5 1.5 0 0 1-1.5 1.5zM5 11l1.5-4.5h11L19 11z"/>',
  wand: '<path d="M7.5 5.6L10 7 8.6 4.5 10 2 7.5 3.4 5 2l1.4 2.5L5 7zm12 9.8L17 14l1.4 2.5L17 19l2.5-1.4L22 19l-1.4-2.5L22 14zM22 2l-2.5 1.4L17 2l1.4 2.5L17 7l2.5-1.4L22 7l-1.4-2.5zM14.4 7.3a1 1 0 0 0-1.4 0L1.3 19a1 1 0 0 0 0 1.4l2.3 2.3a1 1 0 0 0 1.4 0L16.7 11a1 1 0 0 0 0-1.4zm-1.1 5.5l-2.1-2.1 2.4-2.4 2.1 2.1z"/>',
  server: '<path d="M4 3h16a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1zm0 11h16a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1v-5a1 1 0 0 1 1-1zm3-8a1 1 0 1 0 1 1 1 1 0 0 0-1-1zm0 11a1 1 0 1 0 1 1 1 1 0 0 0-1-1z"/>',
  bank: '<path d="M4 10v7h3v-7zm6 0v7h3v-7zM2 22h19v-3H2zm14-12v7h3v-7zM11.5 1L2 6v2h19V6z"/>',
  shield: '<path d="M12 1L3 5v6c0 5.5 3.8 10.7 9 12 5.2-1.3 9-6.5 9-12V5z"/>',
  list: '<path d="M3 13h2v-2H3zm0 4h2v-2H3zm0-8h2V7H3zm4 4h14v-2H7zm0 4h14v-2H7zM7 7v2h14V7z"/>',
  trash: '<path d="M6 19a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2V7H6zM19 4h-3.5l-1-1h-5l-1 1H5v2h14z"/>',
  code: '<path d="M9.4 16.6L4.8 12l4.6-4.6L8 6l-6 6 6 6zm5.2 0l4.6-4.6-4.6-4.6L16 6l6 6-6 6z"/>',
  gauge: '<path d="M12 4a10 10 0 0 0-8.7 15h17.4A10 10 0 0 0 12 4zm1.4 11.4a2 2 0 0 1-2.8-2.8l5.9-3.9-3.1 6.7z"/>',
};
AA.icon = (name) => `<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">${AA.svg[name] || ''}</svg>`;

/** Petite courbe SVG (tableau de bord) */
AA.sparkline = (points) => {
  if (!points || points.length < 2) return '<p class="muted small">Pas encore assez de mesures (une toutes les 5 min).</p>';
  const w = 600; const h = 90;
  const max = Math.max(1, ...points.map((p) => p.n));
  const step = w / (points.length - 1);
  const xy = points.map((p, i) => [i * step, h - 6 - (p.n / max) * (h - 14)]);
  const line = xy.map((p, i) => `${i ? 'L' : 'M'}${p[0].toFixed(1)},${p[1].toFixed(1)}`).join(' ');
  return `<svg class="spark" viewBox="0 0 ${w} ${h}" preserveAspectRatio="none"><path class="area" d="${line} L${w},${h} L0,${h} Z"/><path class="line" d="${line}"/></svg>`;
};

// Véhicules : catalogue du jeu (tous les modèles chargés sur le serveur, ajoutés compris) ------
/** Hash GTA (joaat) d'un nom de modèle, non signé */
AA.joaat = (str) => {
  const s = String(str).toLowerCase();
  let h = 0;
  for (let i = 0; i < s.length; i += 1) {
    h = (h + s.charCodeAt(i)) >>> 0;
    h = (h + (h << 10)) >>> 0;
    h = (h ^ (h >>> 6)) >>> 0;
  }
  h = (h + (h << 3)) >>> 0;
  h = (h ^ (h >>> 11)) >>> 0;
  h = (h + (h << 15)) >>> 0;
  return h;
};
AA.vehicles = null;
AA.vehicleByHash = {};
AA.loadVehicles = async () => {
  if (AA.vehicles) return AA.vehicles;
  const r = await AA.client('vehicleModels');
  AA.vehicles = r.ok && Array.isArray(r.data) ? r.data : [];
  for (const v of AA.vehicles) {
    const h = AA.joaat(v.name);
    v.hash = h;
    AA.vehicleByHash[h] = v;
    AA.vehicleByHash[h > 2147483647 ? h - 4294967296 : h] = v;
  }
  return AA.vehicles;
};
/** Recherche « comme luxu » : « xk » → tous les modèles dont le nom, le libellé ou la marque contient xk */
AA.searchVehicles = (query, cls, limit = 60) => {
  const q = String(query || '').trim().toLowerCase();
  const list = (AA.vehicles || []).filter((v) => (cls === '' || cls === undefined || String(v.class) === String(cls))
    && (!q || v.name.includes(q) || v.label.toLowerCase().includes(q) || (v.make || '').toLowerCase().includes(q)));
  const rank = (v) => (v.name === q ? 0 : v.name.startsWith(q) ? 1 : v.label.toLowerCase().startsWith(q) ? 2 : 3);
  list.sort((a, b) => rank(a) - rank(b) || a.name.localeCompare(b.name));
  return { total: list.length, items: list.slice(0, limit) };
};
/** Libellé lisible d'un véhicule enregistré (modèle = hash ou nom) */
AA.vehicleLabel = (v) => {
  const known = v.model !== undefined && v.model !== null && (AA.vehicleByHash[v.model] || AA.vehicleByHash[Number(v.model)]);
  if (known && (!v.label || /^modèle /.test(v.label) || /^\d+$/.test(v.label))) return `${known.label} (${known.name})`;
  return v.label || (known ? known.label : 'Inconnu');
};
AA.vehicleImage = (name) => `https://docs.fivem.net/vehicles/${encodeURIComponent(name)}.webp`;

AA.storage = {
  get(key, fallback) { try { const v = localStorage.getItem(`aa_admin_${key}`); return v === null ? fallback : JSON.parse(v); } catch (e) { return fallback; } },
  set(key, value) { try { localStorage.setItem(`aa_admin_${key}`, JSON.stringify(value)); } catch (e) { /* stockage indisponible */ } },
};
