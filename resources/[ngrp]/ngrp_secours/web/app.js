// Secours NGRP : la fenêtre montre et demande, le serveur vérifie tout.
const $ = s => document.querySelector(s);
const root = $('#root'), death = $('#death'), progress = $('#progress');
const post = (name, body = {}) => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) }).then(r => r.json()).catch(() => null);
const list = v => Array.isArray(v) ? v : v ? Object.values(v) : [];   // une table vide de Lua arrive comme {}
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const clock = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
const since = s => s < 60 ? 'moins d’une minute' : `${Math.floor(s / 60)} min`;

let ui = null, waiting = false;

async function api(action, data = {}) {
  if (waiting) return;
  waiting = true;
  const r = await post('api', { action, data });
  waiting = false;
  if (r?.ok && r.ui && ui) open(r.ui);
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

const head = (title, sub) => `<header class="head"><div><h1>${esc(title)}</h1><p>${esc(sub)}</p></div><button class="close" data-act="close">Fermer</button></header>`;

const SCREENS = {
  care(d) {
    const known = d.health != null;
    const state = d.down
      ? `<div class="state down"><b>Inconscient</b><p>${esc(d.cause)}${d.since != null ? `, à terre depuis ${since(d.since)}` : ''}</p></div>`
      : `<div class="state"><b>Conscient</b><p>${known ? `État général : ${d.health} %` : 'État général : non mesuré'}</p>${known ? `<div class="bar"><i class="${d.health < 40 ? 'low' : ''}" style="width:${d.health}%"></i></div>` : ''}</div>`;
    return `${head('Bilan du patient', d.service)}<div class="body">${state}
      ${d.treated ? '<p class="empty">Un autre secouriste s’occupe déjà de ce patient.</p>' : list(d.care).map(c => `
        <button class="line" data-act="care" data-v="${esc(c.id)}" ${c.why ? 'disabled' : ''}>
          <div><b>${esc(c.label)}</b><small>${esc(c.why || (c.item ? `${c.item} : ${c.count} sur vous` : 'Sans matériel'))}</small></div><span class="time">${c.seconds} s</span></button>`).join('')}</div>`;
  },

  locker(d) {
    return `${head(`Armoire : ${d.service}`, 'Réservée aux agents en service')}<div class="body">${list(d.items).map(i => `
      <div class="line"><div><b>${esc(i.label)}</b><small>${i.locked ? 'Réservé aux infirmiers et médecins' : `${i.count} sur ${i.max}`}</small></div>
        <button class="btn" data-act="store" data-v="${esc(i.name)}" ${i.count > 0 ? '' : 'disabled'}>Ranger</button>
        <button class="btn main" data-act="take" data-v="${esc(i.name)}" ${i.locked || i.count >= i.max ? 'disabled' : ''}>Prendre</button></div>`).join('')}</div>`;
  },

  admin(d) {
    const points = list(d.points);
    return `${head('Lieux des secours', 'Staff : le lieu se place où vous êtes')}<div class="body">
      <div class="kinds">${list(d.kinds).map(k => `<button class="btn" data-act="create" data-v="${esc(k.kind)}">Placer ici : ${esc(k.label)}</button>`).join('')}</div>
      <h2>Lieux placés (${points.length})</h2>
      ${points.map(p => `<div class="line"><div><b>${esc(p.label)}</b><small>${p.distance != null ? `à ${p.distance} m` : ''}</small></div>
        <button class="btn" data-act="remove" data-v="${p.id}" data-sure="Confirmer">Supprimer</button></div>`).join('') || '<p class="empty">Aucun lieu. Sans hôpital, un joueur à terre se réveille sur place.</p>'}</div>`;
  },
};

function open(next) {
  ui = next;
  const top = $('.body')?.scrollTop || 0;
  document.documentElement.style.setProperty('--svc', next.color || '#5b8def');
  root.innerHTML = SCREENS[next.type](next);
  root.hidden = false;
  $('.body').scrollTop = top;
}

const ACTIONS = {
  close,
  care(id) { api('care', { id: ui.id, care: id }); },
  take(name) { api('equip', { point: ui.point, name, take: true }); },
  store(name) { api('equip', { point: ui.point, name }); },
  create(kind) { api('admin', { op: 'create', kind }); },
  remove(id) { api('admin', { op: 'delete', id: Number(id) }); },
};

root.addEventListener('click', e => {
  const el = e.target.closest('[data-act]');
  if (!el || el.disabled) return;
  if (el.dataset.sure && !el.classList.contains('sure')) {   // un second clic pour supprimer
    el.classList.add('sure');
    el.textContent = el.dataset.sure;
    return;
  }
  ACTIONS[el.dataset.act]?.(el.dataset.v);
});
addEventListener('keydown', e => { if (e.key === 'Escape' && ui) close(); });

// À terre ------------------------------------------------------------------------------------------

function drawDeath(d) {
  const place = d.hospital ? 'à l’hôpital' : 'sur place';
  let title = 'Vous êtes à terre', text = '', act = '';
  if (d.treated) [title, text] = ['Les secours s’occupent de vous', 'Restez calme.'];
  else if (d.left == null) text = 'Un instant…';
  else if (d.left > 0) text = d.rescue > 0 ? (d.called ? 'Les secours sont prévenus.' : `${d.rescue} secouriste${d.rescue > 1 ? 's' : ''} en service.`) : 'Aucun secouriste en service.';
  if (d.choice === 'call') act = 'Appeler les secours';
  if (d.choice === 'wake') act = `Se réveiller ${place}`;
  death.innerHTML = `<h1>${title}</h1>${!d.treated && d.left > 0 ? `<div class="count">${clock(d.left)}</div>` : ''}${text ? `<p>${text}</p>` : ''}${act ? `<div class="do"><kbd>E</kbd>${act}</div>` : ''}`;
  death.hidden = false;
}

// Progression --------------------------------------------------------------------------------------

let run = null;
function drawProgress(label, seconds) {
  run?.cancel();
  run = null;
  progress.hidden = !label;
  if (!label) return;
  progress.querySelector('span').textContent = label;
  run = progress.querySelector('i').animate([{ width: '0%' }, { width: '100%' }], { duration: seconds * 1000, fill: 'forwards' });
}

addEventListener('message', e => {
  const m = e.data || {};
  if (m.type === 'hide') hide();
  else if (m.type === 'death') drawDeath(m);
  else if (m.type === 'deathEnd') death.hidden = true;
  else if (m.type === 'progress') drawProgress(m.label, m.seconds);
  else if (SCREENS[m.type]) open(m);
});

post('ready');
