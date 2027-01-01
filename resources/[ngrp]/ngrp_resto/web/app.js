// Restaurants NGRP : la fenêtre montre et demande, le serveur vérifie tout.
const root = document.getElementById('root'), progress = document.getElementById('progress');
const post = (name, body = {}) => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) }).then(r => r.json()).catch(() => null);
const list = v => Array.isArray(v) ? v : v ? Object.values(v) : [];   // une table vide de Lua arrive comme {}
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const money = n => `${Math.round(Number(n) || 0).toLocaleString('fr-FR')} €`;

let ui = null, waiting = false, tab = 'service';
let cart = {}, client = null, pick = {}, edit = null, place = null;   // commande, PNJ, recette ouverte, restaurant du staff

async function api(action, data = {}) {
  if (waiting) return null;
  waiting = true;
  const r = await post('api', { action, data });
  waiting = false;
  if (r?.ok && r.ui && ui && ui.type !== 'ask') open(r.ui);
  return r;
}

function hide() {
  ui = edit = null;
  root.hidden = true;
  root.innerHTML = '';
}
function close() {
  hide();
  post('close');
}

const head = (title, sub, x = true) => `<header class="head"><div><h1>${esc(title)}</h1><p>${esc(sub)}</p></div>${x ? '<button class="close" data-act="close" aria-label="Fermer">×</button>' : ''}</header>`;
const total = () => list(ui.dishes).reduce((s, d) => s + (cart[d.key] || 0) * (d.price || 0), 0);

// Le menu de l'employé -----------------------------------------------------------------------------

const TABS = {
  service: d => `
    <div class="line"><div class="grow"><b>${d.duty ? 'En service' : 'Hors service'}</b><span class="muted">${d.duty ? 'Cuisine, stock et caisse : approchez-vous du lieu.' : 'Prenez votre service pour travailler.'}</span></div>
      <button class="btn main" data-act="duty">${d.duty ? 'Fin de service' : 'Prendre mon service'}</button></div>
    ${d.announces ? `<h2>Annonce à la ville</h2><div class="row">${list(d.announces).map(a => `<button class="btn" data-act="announce" data-v="${esc(a.id)}" ${d.duty ? '' : 'disabled'}>${esc(a.label)}</button>`).join('')}</div>` : ''}
    <h2>Contrat</h2><div class="row"><button class="btn danger" data-act="resign" data-sure="Vraiment démissionner ?">Démissionner</button></div>`,

  vendre(d) {
    const near = list(d.near), dishes = list(d.dishes);
    if (!d.duty) return '<p class="empty">Prenez votre service pour vendre.</p>';
    if (!dishes.length) return '<p class="empty">Vous n’avez aucun plat sur vous. Passez en cuisine.</p>';
    return `<div class="cols"><div><h2>Plats sur vous</h2>${dishes.map(x => `<div class="line"><div class="grow"><b>${esc(x.label)}</b><span class="muted">${x.count} sur vous${x.price ? '' : '. N’est plus sur la carte'}</span></div>
        ${x.price ? `<span class="price">${money(x.price)}</span><button class="btn step" data-act="less" data-v="${esc(x.key)}" aria-label="Enlever">−</button><span class="qty">${cart[x.key] || 0}</span><button class="btn step" data-act="more" data-v="${esc(x.key)}" aria-label="Ajouter">+</button>` : ''}</div>`).join('')}</div>
      <div><h2>Client</h2>${near.length ? `<select class="f-client">${near.map(c => `<option value="${c.id}" ${c.id === client ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select>` : '<p class="empty">Personne à côté de vous. Approchez-vous, puis rouvrez cette fenêtre.</p>'}
        <h2>Total</h2><div class="big">${money(total())}</div><p class="muted">Payé par la banque du client. Votre part : ${d.commission} %.</p>
        <button class="btn main" data-act="order" ${near.length && total() ? '' : 'disabled'}>Envoyer la commande</button></div></div>`;
  },

  recettes(d) {
    const r = d.recipes, all = list(r.list);
    if (edit) return editor(r);
    if (!all.length) return `<p class="empty">Votre carte est vide.</p><div class="row"><button class="btn main" data-act="starter">Poser une carte de départ</button><button class="btn" data-act="new" data-v="food">Nouveau plat</button><button class="btn" data-act="new" data-v="drink">Nouvelle boisson</button></div>`;
    return `<div class="cols">${['food', 'drink'].map(mode => {
      const l = all.filter(x => x.mode === mode);
      return `<div><div class="row"><h2 class="grow">${esc(r[mode].label)} (${l.length})</h2><button class="btn" data-act="new" data-v="${mode}">${mode === 'food' ? 'Nouveau plat' : 'Nouvelle boisson'}</button></div>
        ${l.map(x => `<div class="line"><div class="grow"><b>${esc(x.label)}</b><span class="muted">${esc(x.ingredients)}</span></div><span class="price">${money(x.price)}</span>
          <button class="btn" data-act="edit" data-v="${x.id}">Modifier</button><button class="btn danger" data-act="drop" data-v="${x.id}" data-sure="Confirmer">Retirer</button></div>`).join('') || '<p class="empty">Rien pour le moment.</p>'}</div>`;
    }).join('')}</div>`;
  },

  entreprise(d) {
    const b = d.boss, staff = list(b.employees), known = new Set(staff.map(e => e.id)), near = list(d.near).filter(n => !known.has(n.id)), log = list(b.log);
    return `<div class="cols"><div><h2>Caisse</h2><div class="big">${money(b.balance)}</div><p class="muted">Ventes en 7 jours : ${money(b.week)}. La caisse paie les ingrédients.</p>
        <div class="row"><input class="f-cash grow" type="number" min="1" placeholder="Montant"><button class="btn" data-act="deposit">Déposer</button><button class="btn" data-act="withdraw">Retirer</button></div>
        <h2>Embaucher</h2>${near.length ? `<div class="row"><select class="f-hire grow">${near.map(n => `<option value="${n.id}">${esc(n.name)}</option>`).join('')}</select><button class="btn main" data-act="hire">Proposer</button></div>` : '<p class="empty">Personne à côté de vous.</p>'}</div>
      <div><h2>Employés en ville (${staff.length})</h2>${staff.map(e => `<div class="line"><div class="grow"><b>${esc(e.name)}</b><span class="muted">${esc(e.gradeLabel)} · ${e.duty ? 'en service' : 'hors service'}</span></div>
        ${e.grade < b.grade ? `<button class="btn" data-act="up" data-v="${e.id}" ${e.grade + 1 < b.grade ? '' : 'disabled'}>Monter</button><button class="btn" data-act="down" data-v="${e.id}" ${e.grade > 0 ? '' : 'disabled'}>Baisser</button><button class="btn danger" data-act="fire" data-v="${e.id}" data-sure="Confirmer">Renvoyer</button>` : ''}</div>`).join('')}</div></div>
      <h2>Journal</h2>${log.length ? `<div class="log">${log.map(l => `<span>${esc(l.at)}</span><span>${esc(l.actor)} : ${esc(l.text)}</span><span>${Number(l.amount) ? money(l.amount) : ''}</span>`).join('')}</div>` : '<p class="empty">Rien pour le moment.</p>'}`;
  },
};
const TAB_NAMES = { service: 'Service', vendre: 'Vendre', recettes: 'Recettes', entreprise: 'Entreprise' };

// Le patron compose : il clique sur les ingrédients pour les ajouter, puis sur la recette pour les enlever.
function editor(r) {
  const c = r[edit.mode], names = Object.fromEntries(list(c.list).map(i => [i.id, i.label])), n = edit.ingredients.length, cost = n * c.unit;
  const groups = [...new Set(list(c.list).map(i => i.group))];
  return `<div class="cols"><div><h2>Nom</h2><input class="f-label" maxlength="${r.name[1]}" value="${esc(edit.label)}" placeholder="${edit.mode === 'food' ? 'Le Classique' : 'Citronnade'}">
      <h2>Prix sur la carte</h2><input class="f-price" type="number" min="1" max="${r.maxPrice}" value="${esc(edit.price)}" placeholder="En euros">
      <h2>Recette (${n} sur ${c.max})</h2><div class="chips">${edit.ingredients.map((id, i) => `<button class="chip on" data-act="minus" data-v="${i}">${esc(names[id] || id)} ×</button>`).join('') || '<p class="empty">Cliquez sur les ingrédients.</p>'}</div>
      <p class="muted">Coût : ${money(cost)}. Un client du comptoir paie ${money(cost * r.margin)}.</p></div>
    <div>${groups.map(g => `<h2>${esc(g)}</h2><div class="chips">${list(c.list).filter(i => i.group === g).map(i => `<button class="chip" data-act="plus" data-v="${esc(i.id)}" ${n < c.max ? '' : 'disabled'}>${esc(i.label)}</button>`).join('')}</div>`).join('')}</div></div>
    <div class="row"><button class="btn main grow" data-act="save" ${n ? '' : 'disabled'}>Enregistrer</button><button class="btn" data-act="cancel">Annuler</button></div>`;
}

// Les écrans ---------------------------------------------------------------------------------------

const SCREENS = {
  menu(d) {
    const tabs = Object.keys(TABS).filter(t => d.boss || (t !== 'entreprise' && t !== 'recettes'));
    if (!tabs.includes(tab)) tab = 'service';
    return `<div class="window">${head(d.company, d.gradeLabel)}<nav class="tabs">${tabs.map(t => `<button class="btn${t === tab ? ' on' : ''}" data-act="tab" data-v="${t}">${TAB_NAMES[t]}</button>`).join('')}</nav><div class="body">${TABS[tab](d)}</div></div>`;
  },

  kitchen(d) {
    const l = list(d.recipes);
    return `<div class="window small">${head(d.title, `${d.company}. ${d.item} : ${d.stock} sur vous`)}<div class="body">
      ${l.map(r => `<div class="line"><div class="grow"><b>${esc(r.label)}</b><span class="muted">${esc(r.ingredients)}</span></div><span class="state">${r.need} ingr.</span>
        <button class="btn main" data-act="cook" data-v="${r.id}" ${d.stock >= r.need ? '' : 'disabled'}>Préparer</button><button class="btn" data-act="cookMany" data-v="${r.id}" ${d.stock >= r.need * d.batch ? '' : 'disabled'}>x ${d.batch}</button></div>`).join('') || '<p class="empty">La carte est vide. Le patron la compose avec /restaurant, onglet Recettes.</p>'}</div></div>`;
  },

  customer(d) {
    const l = list(d.dishes), sum = l.reduce((s, x) => s + (pick[x.mode] === x.key ? x.npc : 0), 0);
    return `<div class="window small">${head('Un client', `${d.company}. Un plat et une boisson au plus`)}<div class="body">
      ${[['food', 'Plat'], ['drink', 'Boisson']].map(([mode, name]) => {
        const m = l.filter(x => x.mode === mode);
        return `<h2>${name}</h2>${m.map(x => `<button class="line${pick[mode] === x.key ? ' picked' : ''}" data-act="choose" data-v="${esc(x.key)}" data-mode="${mode}"><div class="grow"><b>${esc(x.label)}</b><span class="muted">${x.count} sur vous</span></div><span class="price">${money(x.npc)}</span></button>`).join('') || '<p class="empty">Rien sur vous.</p>'}`;
      }).join('')}
      <p class="muted">La vente va à l’entreprise. Votre part : ${d.share} %.</p>
      <div class="row"><button class="btn main grow" data-act="serve" ${sum ? '' : 'disabled'}>Servir${sum ? ` : ${money(sum)}` : ''}</button><button class="btn" data-act="dismiss">Le laisser partir</button></div></div></div>`;
  },

  supply(d) {
    return `<div class="window small">${head('Fournisseur', `${d.company}. Caisse : ${money(d.balance)}`)}<div class="body">
      <p class="muted">Payé par la caisse de l’entreprise. Les ingrédients arrivent sur vous.</p>
      ${list(d.items).map(i => `<div class="line"><div class="grow"><b>${esc(i.label)}</b><span class="muted">${i.count} sur vous</span></div><span class="price">${money(i.price)}</span>
        <button class="btn main" data-act="buy" data-v="${esc(i.mode)}" data-n="10">x 10</button><button class="btn" data-act="buy" data-v="${esc(i.mode)}" data-n="50">x 50</button></div>`).join('')}</div></div>`;
  },

  card(d) {
    const l = list(d.recipes);
    return `<div class="window">${head(d.company, 'Notre carte')}<div class="body"><div class="cols">${[['food', d.food], ['drink', 'Boissons']].map(([mode, name]) => `<div><h2>${esc(name)}</h2>
      ${l.filter(x => x.mode === mode).map(x => `<div class="line"><div class="grow"><b>${esc(x.label)}</b><span class="muted">${esc(x.ingredients)}</span></div><span class="price">${money(x.price)}</span></div>`).join('') || '<p class="empty">Rien pour le moment.</p>'}</div>`).join('')}</div>
      <p class="muted">Commandez auprès d’un employé.</p></div></div>`;
  },

  ask(d) {
    return `<div class="window small">${head(d.title, `De la part de ${d.from}`, false)}<div class="body"><p>${esc(d.text)}</p>${d.amount ? `<div class="big">${money(d.amount)}</div>` : ''}
      <p class="muted">Sans réponse dans ${d.seconds} secondes, c’est refusé.</p>
      <div class="row"><button class="btn main grow" data-act="yes">${esc(d.yes)}</button><button class="btn grow" data-act="no">${esc(d.no)}</button></div></div></div>`;
  },

  admin(d) {
    const companies = list(d.companies);
    if (!companies.some(c => c.id === place)) place = d.job || companies[0]?.id;
    const here = list(d.points).filter(p => p.job === place), count = k => here.filter(p => p.kind === k).length;
    return `<div class="window">${head('Restaurants', 'Staff : le lieu se place où vous êtes')}<nav class="tabs">${companies.map(c => `<button class="btn${c.id === place ? ' on' : ''}" data-act="place" data-v="${esc(c.id)}">${esc(c.label)}</button>`).join('')}</nav><div class="body"><div class="cols">
      <div><h2>Placer ici</h2>${list(d.kinds).map(k => `<button class="line" data-act="create" data-v="${esc(k.id)}"><div class="grow"><b>${esc(k.label)}</b></div><span class="state">${count(k.id) || ''}</span></button>`).join('')}</div>
      <div><h2>Lieux placés (${here.length})</h2>${here.map(p => `<div class="line"><div class="grow"><b>${esc(p.label)}</b><span class="muted">${p.distance != null ? `à ${p.distance} m` : ''}</span></div>
        <button class="btn danger" data-act="remove" data-v="${p.id}" data-sure="Confirmer">Supprimer</button></div>`).join('') || '<p class="empty">Aucun lieu : ce restaurant n’existe pas encore pour les joueurs.</p>'}
        <p class="muted">Le client PNJ va tout droit de l’entrée au comptoir, par les passages dans l’ordre. Rien ne doit être entre eux.</p></div></div></div></div>`;
  },
};

function open(next) {
  if (ui?.type !== next.type) { tab = 'service'; cart = {}; pick = {}; client = null; }
  ui = next;
  edit = null;
  if (next.tab) tab = next.tab;
  for (const d of list(ui.dishes)) if (cart[d.key] > d.count) cart[d.key] = d.count;
  paint();
}
function paint() {
  const top = root.querySelector('.body')?.scrollTop || 0;
  root.innerHTML = SCREENS[ui.type](ui);
  root.hidden = false;
  root.querySelector('.body').scrollTop = top;
}

// Actions ------------------------------------------------------------------------------------------

const field = name => root.querySelector(`.f-${name}`)?.value;
const boss = (op, data = {}) => api('boss', { op, ...data });
const reply = yes => { hide(); post('answer', { yes }); };
const keep = () => { if (edit) { edit.label = field('label') ?? edit.label; edit.price = field('price') ?? edit.price; } };   // ce qui est déjà écrit reste
const step = (key, n) => {
  const d = list(ui.dishes).find(x => x.key === key);
  client = Number(field('client')) || client;
  cart[key] = Math.max(0, Math.min(d?.count || 0, (cart[key] || 0) + n));
  paint();
};

const ACTIONS = {
  close,
  tab(name) { tab = name; edit = null; paint(); },
  duty() { api('duty'); },
  announce(id) { api('announce', { id }); },
  resign() { api('resign'); },
  less(key) { step(key, -1); },
  more(key) { step(key, 1); },
  order() { api('order', { client: Number(field('client')), lines: Object.fromEntries(Object.entries(cart).filter(([, n]) => n > 0)) }); },
  deposit() { boss('deposit', { amount: Number(field('cash')) }); },
  withdraw() { boss('withdraw', { amount: Number(field('cash')) }); },
  hire() { boss('hire', { id: Number(field('hire')) }); },
  up(id) { boss('grade', { id: Number(id), up: true }); },
  down(id) { boss('grade', { id: Number(id), up: false }); },
  fire(id) { boss('fire', { id: Number(id) }); },
  starter() { api('recipe', { op: 'starter' }); },
  new(mode) { edit = { mode, label: '', price: '', ingredients: [] }; paint(); },
  edit(id) {
    const r = list(ui.recipes.list).find(x => x.id === Number(id));
    edit = { id: r.id, mode: r.mode, label: r.label, price: r.price, ingredients: [...list(r.ids)] };
    paint();
  },
  drop(id) { api('recipe', { op: 'delete', id: Number(id) }); },
  plus(id) { keep(); edit.ingredients.push(id); paint(); },
  minus(i) { keep(); edit.ingredients.splice(Number(i), 1); paint(); },
  cancel() { edit = null; paint(); },
  save() { keep(); api('recipe', { op: 'save', id: edit.id, mode: edit.mode, label: edit.label, price: Number(edit.price), ingredients: edit.ingredients }); },
  cook(id) { api('cook', { point: ui.point, mode: ui.mode, recipe: Number(id), count: 1 }); },
  cookMany(id) { api('cook', { point: ui.point, mode: ui.mode, recipe: Number(id), count: ui.batch }); },
  choose(key, el) { const m = el.dataset.mode; pick[m] = pick[m] === key ? undefined : key; paint(); },
  serve() { api('serve', { food: pick.food, drink: pick.drink }); },
  dismiss() { api('serve', { no: true }); },
  buy(mode, el) { api('buy', { point: ui.point, mode, count: Number(el.dataset.n) }); },
  place(id) { place = id; paint(); },
  create(kind) { api('admin', { op: 'create', kind, job: place }); },
  remove(id) { api('admin', { op: 'delete', id: Number(id), job: place }); },
  yes() { reply(true); },
  no() { reply(false); },
};

root.addEventListener('click', e => {
  const el = e.target.closest('[data-act]');
  if (!el || el.disabled) return;
  if (el.dataset.sure && !el.classList.contains('sure')) {   // ce qui engage demande un second clic
    el.classList.add('sure');
    el.textContent = el.dataset.sure;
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
