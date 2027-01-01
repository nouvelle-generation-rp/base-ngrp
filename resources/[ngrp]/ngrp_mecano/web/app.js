// Mécano NGRP : la fenêtre montre et demande, le serveur vérifie tout.
const root = document.getElementById('root'), progress = document.getElementById('progress');
const post = (name, body = {}) => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) }).then(r => r.json()).catch(() => null);
const list = v => Array.isArray(v) ? v : v ? Object.values(v) : [];   // une table vide de Lua arrive comme {}
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const money = n => `${Math.round(Number(n) || 0).toLocaleString('fr-FR')} €`;

let ui = null, waiting = false, tab = 'service';

async function api(action, data = {}) {
  if (waiting) return;
  waiting = true;
  const r = await post('api', { action, data });
  waiting = false;
  if (r?.ok && r.ui && ui && ui.type !== 'ask') open(r.ui);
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

const head = (title, sub, x = true) => `<header class="head"><div><h1>${esc(title)}</h1><p>${esc(sub)}</p></div>${x ? '<button class="close" data-act="close" aria-label="Fermer">×</button>' : ''}</header>`;
const gauge = (label, value) => value == null ? '' : `<div class="gauge"><div><span>${esc(label)}</span><span>${value} %</span></div><div class="bar"><i class="${value < 15 ? 'low' : value < 35 ? 'mid' : ''}" style="width:${value}%"></i></div></div>`;

// Les écrans -------------------------------------------------------------------------------------

const TABS = {
  service: d => `
    <div class="line"><div class="grow"><b>${d.duty ? 'En service' : 'Hors service'}</b><span class="muted">${d.duty ? 'Visez un véhicule avec Alt pour le diagnostiquer.' : 'Prenez votre service pour travailler.'}</span></div>
      <button class="btn main" data-act="duty">${d.duty ? 'Fin de service' : 'Prendre mon service'}</button></div>
    ${d.announces ? `<h2>Annonce à la ville</h2><div class="row">${list(d.announces).map(a => `<button class="btn" data-act="announce" data-v="${esc(a.id)}" ${d.duty ? '' : 'disabled'}>${esc(a.label)}</button>`).join('')}</div>` : ''}
    <h2>Contrat</h2><div class="row"><button class="btn danger" data-act="resign" data-sure="Vraiment démissionner ?">Démissionner</button></div>`,

  facture(d) {
    const near = list(d.near);
    if (!d.duty) return '<p class="empty">Prenez votre service pour faire une facture.</p>';
    if (!near.length) return '<p class="empty">Personne à côté de vous. Approchez-vous du client, puis rouvrez cette fenêtre.</p>';
    return `<div class="cols"><div><h2>Client</h2><select class="f-client">${near.map(c => `<option value="${c.id}">${esc(c.name)}</option>`).join('')}</select>
        <h2>Montant</h2><input class="f-amount" type="number" min="${d.bill.min}" max="${d.bill.max}" placeholder="En euros"></div>
      <div><h2>Travaux</h2><input class="f-reason" maxlength="60" placeholder="Vidange et plaquettes">
        <h2>Votre part</h2><p class="muted">${d.commission} % du montant. Le reste va à l’entreprise. Le client doit accepter.</p></div></div>
      <button class="btn main" data-act="bill">Envoyer la facture</button>`;
  },

  entreprise(d) {
    const b = d.boss, staff = list(b.employees), known = new Set(staff.map(e => e.id)), near = list(d.near).filter(n => !known.has(n.id)), log = list(b.log);
    return `<div class="cols"><div><h2>Caisse</h2><div class="big">${money(b.balance)}</div><p class="muted">Encaissé en 7 jours : ${money(b.week)}</p>
        <div class="row"><input class="f-cash grow" type="number" min="1" placeholder="Montant"><button class="btn" data-act="deposit">Déposer</button><button class="btn" data-act="withdraw">Retirer</button></div>
        <h2>Embaucher</h2>${near.length ? `<div class="row"><select class="f-hire grow">${near.map(n => `<option value="${n.id}">${esc(n.name)}</option>`).join('')}</select><button class="btn main" data-act="hire">Proposer</button></div>` : '<p class="empty">Personne à côté de vous.</p>'}</div>
      <div><h2>Employés en ville (${staff.length})</h2>${staff.map(e => `<div class="line"><div class="grow"><b>${esc(e.name)}</b><span class="muted">${esc(e.gradeLabel)} · ${e.duty ? 'en service' : 'hors service'}</span></div>
        ${e.grade < b.grade ? `<button class="btn" data-act="up" data-v="${e.id}" ${e.grade + 1 < b.grade ? '' : 'disabled'}>Monter</button><button class="btn" data-act="down" data-v="${e.id}" ${e.grade > 0 ? '' : 'disabled'}>Baisser</button><button class="btn danger" data-act="fire" data-v="${e.id}" data-sure="Confirmer">Renvoyer</button>` : ''}</div>`).join('')}</div></div>
      <h2>Journal</h2>${log.length ? `<div class="log">${log.map(l => `<span>${esc(l.at)}</span><span>${esc(l.actor)} : ${esc(l.text)}</span><span>${Number(l.amount) ? money(l.amount) : ''}</span>`).join('')}</div>` : '<p class="empty">Rien pour le moment.</p>'}`;
  },
};
const TAB_NAMES = { service: 'Service', facture: 'Facture', entreprise: 'Entreprise' };

const SCREENS = {
  menu(d) {
    const tabs = Object.keys(TABS).filter(t => t !== 'entreprise' || d.boss);
    if (!tabs.includes(tab)) tab = 'service';
    return `<div class="window">${head(d.company, d.gradeLabel)}<nav class="tabs">${tabs.map(t => `<button class="btn${t === tab ? ' on' : ''}" data-act="tab" data-v="${t}">${TAB_NAMES[t]}</button>`).join('')}</nav><div class="body">${TABS[tab](d)}</div></div>`;
  },

  vehicle(d) {
    const t = d.tune;
    return `<div class="window right">${head(d.plate || 'Véhicule', d.plate ? (d.shop ? 'À l’atelier' : 'En déplacement') : 'Sans propriétaire')}<div class="body">
      <div class="gauges">${gauge('Moteur', d.engine)}${gauge('Carrosserie', d.body)}${list(d.wear).map(w => gauge(w.label, w.value)).join('')}</div>
      ${d.shop ? '' : '<p class="muted">Le carnet d’entretien et les réparations complètes se font à l’atelier.</p>'}
      <h2>Réparer</h2>
      ${list(d.repairs).map(r => `<button class="line" data-act="repair" data-v="${esc(r.id)}" ${r.why ? 'disabled' : ''}><div class="grow"><b>${esc(r.label)}</b><span class="muted">${esc(r.item)}${r.need > 1 ? ` x ${r.need}` : ''}, ${r.count} sur vous${r.why && r.count >= r.need ? `. ${esc(r.why)}` : ''}</span></div><span class="state">${r.seconds} s</span></button>`).join('')}
      ${t ? `<h2>Préparation moteur (${t.level} sur ${t.max})</h2>${t.label ? `<button class="line" data-act="tune" data-sure="Envoyer la demande ?" ${t.locked ? 'disabled' : ''}><div class="grow"><b>${esc(t.label)}</b><span class="muted">${t.locked ? 'Votre grade ne suffit pas' : `Vitesse et force : + ${t.gain} %. Payé par le propriétaire`}</span></div><span class="price">${money(t.price)}</span></button>` : '<p class="empty">Ce moteur est au maximum.</p>'}` : ''}
      <h2>Autres gestes</h2>
      ${list(d.services).map(s => `<button class="line" data-act="service" data-v="${esc(s.id)}" ${s.sure ? 'data-sure="Confirmer ?"' : ''}><div class="grow"><b>${esc(s.label)}</b></div><span class="state">${s.seconds} s</span></button>`).join('')}
    </div></div>`;
  },

  shop(d) {
    return `<div class="window small">${head('Comptoir de pièces', `${d.company}. Votre banque : ${money(d.bank)}`)}<div class="body">
      <p class="muted">Vous payez avec votre banque, l’argent va à l’entreprise.</p>
      ${list(d.items).map(i => `<div class="line"><div class="grow"><b>${esc(i.label)}</b><span class="muted">${i.count} sur vous</span></div><span class="price">${money(i.price)}</span>
        <button class="btn main" data-act="buy" data-v="${esc(i.name)}">Acheter</button><button class="btn" data-act="buy4" data-v="${esc(i.name)}">x 4</button></div>`).join('')}</div></div>`;
  },

  ask(d) {
    return `<div class="window small">${head(d.title, `De la part de ${d.from}`, false)}<div class="body"><p>${esc(d.text)}</p>${d.amount ? `<div class="big">${money(d.amount)}</div>` : ''}
      <p class="muted">Sans réponse dans ${d.seconds} secondes, c’est refusé.</p>
      <div class="row"><button class="btn main grow" data-act="yes">${esc(d.yes)}</button><button class="btn grow" data-act="no">${esc(d.no)}</button></div></div></div>`;
  },

  admin(d) {
    const points = list(d.points);
    return `<div class="window small">${head('Ateliers', 'Staff : le lieu se place où vous êtes')}<div class="body">
      ${list(d.kinds).map(k => `<button class="btn main" data-act="create" data-v="${esc(k.kind)}" data-job="${esc(k.job)}">Placer ici : ${esc(k.label)}</button>`).join('')}
      <p class="muted">Les réparations complètes sont possibles à ${d.radius} mètres autour de l’atelier.</p>
      <h2>Lieux placés (${points.length})</h2>
      ${points.map(p => `<div class="line"><div class="grow"><b>${esc(p.label)}</b><span class="muted">${p.distance != null ? `à ${p.distance} m` : ''}</span></div>
        <button class="btn danger" data-act="remove" data-v="${p.id}" data-sure="Confirmer">Supprimer</button></div>`).join('') || '<p class="empty">Aucun lieu. Sans atelier, les mécanos ne font que des dépannages.</p>'}</div></div>`;
  },
};

function open(next) {
  if (ui?.type !== next.type) tab = 'service';
  ui = next;
  if (next.tab) tab = next.tab;
  paint();
}
function paint() {
  const top = root.querySelector('.body')?.scrollTop || 0;
  root.innerHTML = SCREENS[ui.type](ui);
  root.hidden = false;
  root.querySelector('.body').scrollTop = top;
}

// Actions ----------------------------------------------------------------------------------------

const field = name => root.querySelector(`.f-${name}`)?.value;
const boss = (op, data = {}) => api('boss', { op, ...data });
const reply = yes => { hide(); post('answer', { yes }); };

const ACTIONS = {
  close,
  tab(name) { tab = name; paint(); },
  duty() { api('duty'); },
  announce(id) { api('announce', { id }); },
  resign() { api('resign'); },
  bill() { api('bill', { client: Number(field('client')), amount: Number(field('amount')), reason: field('reason') }); },
  deposit() { boss('deposit', { amount: Number(field('cash')) }); },
  withdraw() { boss('withdraw', { amount: Number(field('cash')) }); },
  hire() { boss('hire', { id: Number(field('hire')) }); },
  up(id) { boss('grade', { id: Number(id), up: true }); },
  down(id) { boss('grade', { id: Number(id), up: false }); },
  fire(id) { boss('fire', { id: Number(id) }); },
  repair(what) { api('repair', { id: ui.id, what }); },
  service(what) { api('service', { id: ui.id, what }); },
  tune() { api('tune', { id: ui.id }); },
  buy(name) { api('buy', { point: ui.point, name, count: 1 }); },
  buy4(name) { api('buy', { point: ui.point, name, count: 4 }); },
  create(kind, el) { api('admin', { op: 'create', kind, job: el.dataset.job }); },
  remove(id) { api('admin', { op: 'delete', id: Number(id) }); },
  yes() { reply(true); },
  no() { reply(false); },
};

root.addEventListener('click', e => {
  const el = e.target.closest('[data-act]');
  if (!el || el.disabled) return;
  if (el.dataset.sure && !el.classList.contains('sure')) {   // ce qui engage demande un second clic
    el.classList.add('sure');
    (el.querySelector('b') || el).textContent = el.dataset.sure;
    return;
  }
  ACTIONS[el.dataset.act]?.(el.dataset.v, el);
});
addEventListener('keydown', e => { if (e.key === 'Escape' && ui) close(); });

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
  else if (m.type === 'progress') drawProgress(m.label, m.seconds);
  else if (SCREENS[m.type]) open(m);
});
