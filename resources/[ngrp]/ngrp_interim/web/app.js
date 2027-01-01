// Intérim NGRP : la fenêtre montre et demande, le serveur vérifie tout.
const root = document.getElementById('root');
const hud = document.getElementById('hud');
const bar = document.getElementById('bar');
const post = (name, body = {}) => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) }).then(r => r.json()).catch(() => null);

// Une table vide de Lua arrive comme {} : toujours une liste.
const list = v => Array.isArray(v) ? v : v ? Object.values(v) : [];
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const money = n => `${Math.round(Number(n) || 0).toLocaleString('fr-FR')} €`;

let ui = null, waiting = false;
let selected = null;   // chantier choisi par le staff, gardé d'une ouverture à l'autre
let template = null;

async function api(action, data = {}) {
  if (waiting) return;
  waiting = true;
  const r = await post('api', { action, data });
  waiting = false;
  if (r?.ok && r.ui && ui) open(r.ui);
  return r;
}

function hide() {
  ui = null;
  root.hidden = true;
  root.innerHTML = '';
}

function close() {
  hide();
  post('close');
}

const head = (title, sub) => `<header class="head"><div><h1>${esc(title)}</h1><p>${esc(sub)}</p></div><button class="close" data-act="close">×</button></header>`;

// Les écrans -------------------------------------------------------------------------------------

const SCREENS = {
  job(d) {
    const busy = d.running != null;
    const label = busy ? 'Abandonner le boulot' : d.elsewhere ? 'Un autre boulot est en cours' : d.wait > 0 ? `Revenez dans ${Math.ceil(d.wait / 60)} min` : 'Commencer le boulot';
    return `<div class="window small">${head(d.label, 'Agence d’intérim')}<div class="body">
      <p>${esc(d.description)}</p>
      <div class="stats"><div><span class="muted">Paie</span><b>${money(d.pay + d.bonus)}</b>${d.bonus > 0 ? `<span class="muted">dont ${money(d.bonus)} d’expérience</span>` : ''}</div>
        <div><span class="muted">${busy ? 'Avancement' : 'Étapes'}</span><b>${busy ? `${d.running} / ${d.total}` : d.total}</b></div></div>
      <div class="muted">Expérience : ${d.xp} / ${d.maxXp}</div><div class="gauge"><i style="width:${Math.min(100, d.xp / d.maxXp * 100)}%"></i></div>
      ${busy ? `<button class="btn danger" data-act="abandon" data-sure="Sûr ? Aucune paie">${label}</button>`
    : `<button class="btn main" data-act="start" ${d.elsewhere || d.wait > 0 ? 'disabled' : ''}>${label}</button>`}
    </div></div>`;
  },

  admin(d) {
    const sites = list(d.sites), templates = list(d.templates);
    const s = sites.find(x => x.id === selected);
    return `<div class="window">${head('Intérim', 'Staff : chaque lieu se place à l’endroit où vous êtes')}<div class="cols staff">
      <div class="body" data-keep="sites">
        <select class="f-template">${templates.map(t => `<option value="${esc(t.name)}"${t.name === template ? ' selected' : ''}>${esc(t.label)}</option>`).join('')}</select>
        <button class="btn main" data-act="create">Placer l’employeur ici</button>
        ${sites.map(x => `<button class="shop${x.id === selected ? ' on' : ''}" data-act="select" data-v="${x.id}"><b>${esc(x.label)}</b><span class="muted">${!x.ready ? 'Incomplet' : x.enabled ? 'Ouvert' : 'Fermé'}</span></button>`).join('')}
      </div>
      <div class="body" data-keep="form">${!s ? '<p class="empty">Placez un employeur ou choisissez un chantier à gauche.</p>' : `
        <div class="fields">
          <label>Nom<input class="f-label" maxlength="48" value="${esc(s.label)}"></label>
          <label>Paie de base (€)<input class="f-pay" type="number" min="1" value="${s.pay}"></label>
          ${s.kind === 'carry' ? `<label>Nombre de colis<input class="f-trips" type="number" min="1" max="30" value="${s.trips}"></label>` : ''}
        </div>
        <label class="check"><input type="checkbox" class="f-enabled" ${s.enabled ? 'checked' : ''}>Ouvert aux joueurs</label>
        <h2>Employeur</h2>
        <div class="row"><button class="btn" data-act="place" data-v="employer">Déplacer ici</button></div>
        <h2>Lieux de travail</h2>
        ${s.kind === 'carry' ? `<div class="row"><button class="btn" data-act="place" data-v="pickup">Retrait ici</button><span class="muted">${s.pickup ? 'Placé' : 'À placer'}</span></div>
          <div class="row"><button class="btn" data-act="place" data-v="drop">Dépôt ici</button><span class="muted">${s.drop ? 'Placé' : 'À placer'}</span></div>`
      : `<p class="muted">${s.points} point(s) sur ${d.maxPoints}. Allez à chaque endroit, rouvrez /interim et ajoutez-le.</p>
          <div class="row"><button class="btn" data-act="place" data-v="point">Ajouter un point ici</button>
          <button class="btn" data-act="place" data-v="undo" ${s.points ? '' : 'disabled'}>Retirer le dernier</button>
          <button class="btn danger" data-act="place" data-v="clear" data-sure="Tout effacer ?" ${s.points ? '' : 'disabled'}>Effacer les points</button></div>`}
        <div class="row end"><button class="btn danger" data-act="delete" data-sure="Supprimer ?">Supprimer</button><span class="grow"></span><button class="btn main" data-act="place" data-v="save">Enregistrer</button></div>`}
      </div></div></div>`;
  },
};

function paint() {
  const scroll = {};
  root.querySelectorAll('[data-keep]').forEach(el => scroll[el.dataset.keep] = el.scrollTop);
  root.innerHTML = SCREENS[ui.type](ui);
  root.hidden = false;
  root.querySelectorAll('[data-keep]').forEach(el => el.scrollTop = scroll[el.dataset.keep] || 0);
}

function open(next) {
  ui = next;
  if (ui.type === 'admin' && ui.selected) selected = ui.selected;
  paint();
}

const form = () => ({
  id: selected,
  label: root.querySelector('.f-label')?.value,
  pay: Number(root.querySelector('.f-pay')?.value),
  trips: Number(root.querySelector('.f-trips')?.value || 0),
  enabled: !!root.querySelector('.f-enabled')?.checked,
});

// Actions ----------------------------------------------------------------------------------------

const ACTIONS = {
  close,
  start() { api('start', { site: ui.id }); },
  abandon() { api('abandon'); },
  create() { template = root.querySelector('.f-template').value; api('admin', { op: 'create', template }); },
  select(id) { selected = Number(id); paint(); },
  place(op) { api('admin', { op, ...form() }); },
  delete() { api('admin', { op: 'delete', id: selected }); },
};

root.addEventListener('click', e => {
  const el = e.target.closest('[data-act]');
  if (!el || el.disabled) return;
  // Ce qui ne se défait pas demande un second clic.
  if (el.dataset.sure && !el.classList.contains('sure')) {
    el.classList.add('sure');
    el.textContent = el.dataset.sure;
    return;
  }
  ACTIONS[el.dataset.act]?.(el.dataset.v);
});

// Le suivi et la barre d'action ------------------------------------------------------------------

function showHud(m) {
  hud.innerHTML = `<b>${esc(m.label)}</b><span>${esc(m.objective)}</span><div class="gauge"><i style="width:${m.step / m.total * 100}%"></i></div><span class="muted">${m.step} / ${m.total} · Retour arrière pour arrêter</span>`;
  hud.hidden = false;
}

function progress(m) {
  bar.innerHTML = `<span>${esc(m.label)}</span><div class="gauge"><i class="run" style="animation-duration:${Number(m.seconds) || 1}s"></i></div>`;
  bar.hidden = false;
}

addEventListener('keydown', e => { if (e.key === 'Escape' && ui) close(); });

addEventListener('message', e => {
  const m = e.data;
  if (m.type === 'hide') return hide();
  if (m.type === 'hud') return showHud(m);
  if (m.type === 'hudEnd') { hud.hidden = true; bar.hidden = true; return; }
  if (m.type === 'progress') return progress(m);
  if (m.type === 'progressEnd') { bar.hidden = true; return; }
  if (SCREENS[m.type]) open(m);
});
