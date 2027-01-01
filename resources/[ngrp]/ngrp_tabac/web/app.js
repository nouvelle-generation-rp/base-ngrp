// Bar-tabac NGRP : la fenêtre montre et demande, le serveur vérifie tout.
const root = document.getElementById('root'), progress = document.getElementById('progress');
const post = (name, body = {}) => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) }).then(r => r.json()).catch(() => null);
const list = v => Array.isArray(v) ? v : v ? Object.values(v) : [];   // une table vide de Lua arrive comme {}
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const money = n => `${Math.round(Number(n) || 0).toLocaleString('fr-FR')}\u00a0€`;
const image = name => `<img src="https://cfx-nui-zex_inventory/page/images/${encodeURIComponent(name)}.png" alt="" onerror="this.style.visibility='hidden'">`;

let ui = null, waiting = false, tab = 'service', cat = null;
let cart = {}, lots = {}, picked = [], cells = [], shown = false;   // panier, commande, numéros du loto, cases du ticket

async function api(action, data = {}) {
  if (waiting) return null;
  waiting = true;
  const r = await post('api', { action, data });
  waiting = false;
  if (r?.ok && action === 'buy') cart = {};
  if (r?.ok && action === 'order') lots = {};
  if (r?.ui && ui && ui.type !== 'ask') open(r.ui);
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

const head = (title, sub, x = true) => `<header class="head"><div><h1>${esc(title)}</h1><p>${esc(sub)}</p></div>${x ? '<button class="close" data-act="close" aria-label="Fermer">×</button>' : ''}</header>`;
const tabs = (all, on, act) => `<nav class="tabs">${all.map(t => `<button class="btn${t.id === on ? ' on' : ''}" data-act="${act}" data-v="${esc(t.id)}">${esc(t.label)}</button>`).join('')}</nav>`;
const steps = (act, id, n) => `<button class="btn step" data-act="${act}" data-v="${esc(id)}" data-n="-1" aria-label="Enlever">−</button><span class="qty">${n}</span><button class="btn step" data-act="${act}" data-v="${esc(id)}" data-n="1" aria-label="Ajouter">+</button>`;
const cartTotal = () => list(ui.products).reduce((s, p) => s + (cart[p.item] || 0) * (p.price || 0), 0);

// Le menu de l'employé -----------------------------------------------------------------------------

const byCat = (d, row) => list(d.cats).map(c => {
  const l = list(d.stock).filter(s => s.cat === c.id);
  return l.length ? `<div><h2>${esc(c.label)}</h2>${l.map(row).join('')}</div>` : '';
}).join('');

const TABS = {
  service: d => `
    <div class="line"><div class="grow"><b>${d.duty ? 'En service' : 'Hors service'}</b><span class="muted">${d.duty ? `Restez près du comptoir : ${d.commission} % des ventes du rayon sont pour vous.` : 'Prenez votre service pour travailler.'}</span></div>
      <button class="btn main" data-act="duty">${d.duty ? 'Fin de service' : 'Prendre mon service'}</button></div>
    <h2>Commandes attendues</h2>${list(d.orders).map(o => `<div class="line"><div class="grow"><b>N° ${o.id} · ${o.carrier ? `chargée par ${esc(o.carrier)}` : `livrée dans ${o.minutes} min`}</b><span class="muted">${esc(o.text)}</span></div></div>`).join('') || '<p class="empty">Aucune. Le responsable commande au grossiste.</p>'}
    ${d.announces ? `<h2>Annonce à la ville</h2><div class="row">${list(d.announces).map(a => `<button class="btn" data-act="announce" data-v="${esc(a.id)}" ${d.duty ? '' : 'disabled'}>${esc(a.label)}</button>`).join('')}</div>` : ''}
    <h2>Contrat</h2><div class="row"><button class="btn danger" data-act="resign" data-sure="Vraiment démissionner ?">Démissionner</button></div>`,

  stock: d => `<div class="cols">${byCat(d, s => `<div class="line"><div class="grow"><b>${esc(s.label)}</b></div><span class="state">Rayon ${s.shelf} / ${d.shelf}</span><span class="state">Réserve ${s.reserve}</span></div>`)}</div>`,

  commandes(d) {
    const sum = list(d.stock).reduce((s, x) => s + (lots[x.item] || 0) * x.cost, 0);
    return `<div class="line"><div class="grow"><b>Caisse : ${money(d.balance)}</b><span class="muted">Livrée en réserve dans ${d.minutes} min, ou à retirer chez le grossiste.</span></div><span class="price">${money(sum)}</span>
      <button class="btn main" data-act="order" ${sum && d.duty ? '' : 'disabled'}>Commander</button></div>${d.duty ? '' : '<p class="empty">Prenez votre service pour commander.</p>'}
      <div class="cols">${byCat(d, s => `<div class="line"><div class="grow"><b>${esc(s.label)}</b><span class="muted">Lot de ${s.lot} · ${money(s.cost)} · en stock ${s.shelf + s.reserve}</span></div>${steps('lot', s.item, lots[s.item] || 0)}</div>`)}</div>`;
  },

  prix: d => `${d.duty ? '' : '<p class="empty">Prenez votre service pour changer un prix.</p>'}<div class="cols">${byCat(d, s => `<div class="line"><div class="grow"><b>${esc(s.label)}</b><span class="muted">${s.min === s.max ? 'Prix fixe' : `De ${money(s.min)} à ${money(s.max)}`}</span></div>
      ${s.min === s.max ? `<span class="price">${money(s.price)}</span>` : `<input class="p-${esc(s.item)}" type="number" min="${s.min}" max="${s.max}" value="${s.price}" aria-label="Prix"><button class="btn" data-act="price" data-v="${esc(s.item)}" ${d.duty ? '' : 'disabled'}>OK</button>`}</div>`)}</div>`,

  entreprise(d) {
    const b = d.boss, staff = list(b.employees), known = new Set(staff.map(e => e.id)), near = list(d.near).filter(n => !known.has(n.id)), log = list(b.log);
    return `<div class="cols"><div><h2>Caisse</h2><div class="big">${money(d.balance)}</div><p class="muted">Ventes en 7 jours : ${money(b.week)}. La caisse paie le grossiste.</p>
        <div class="row"><input class="f-cash grow" type="number" min="1" placeholder="Montant"><button class="btn" data-act="deposit">Déposer</button><button class="btn" data-act="withdraw">Retirer</button></div>
        <h2>Embaucher</h2>${near.length ? `<div class="row"><select class="f-hire grow">${near.map(n => `<option value="${n.id}">${esc(n.name)}</option>`).join('')}</select><button class="btn main" data-act="hire">Proposer</button></div>` : '<p class="empty">Personne à côté de vous.</p>'}</div>
      <div><h2>Employés en ville (${staff.length})</h2>${staff.map(e => `<div class="line"><div class="grow"><b>${esc(e.name)}</b><span class="muted">${esc(e.gradeLabel)} · ${e.duty ? 'en service' : 'hors service'}</span></div>
        ${e.grade < b.grade ? `<button class="btn" data-act="up" data-v="${e.id}" ${e.grade + 1 < b.grade ? '' : 'disabled'}>Monter</button><button class="btn" data-act="down" data-v="${e.id}" ${e.grade > 0 ? '' : 'disabled'}>Baisser</button><button class="btn danger" data-act="fire" data-v="${e.id}" data-sure="Confirmer">Renvoyer</button>` : ''}</div>`).join('')}</div></div>
      <h2>Journal</h2>${log.length ? `<div class="log">${log.map(l => `<span>${esc(l.at)}</span><span>${esc(l.actor)} : ${esc(l.text)}</span><span>${Number(l.amount) ? money(l.amount) : ''}</span>`).join('')}</div>` : '<p class="empty">Rien pour le moment.</p>'}`;
  },
};
const TAB_NAMES = { service: 'Service', stock: 'Stock', commandes: 'Commander', prix: 'Prix', entreprise: 'Entreprise' };

// Les écrans ---------------------------------------------------------------------------------------

const SCREENS = {
  menu(d) {
    const all = Object.keys(TABS).filter(t => t === 'service' || t === 'stock' || (t === 'entreprise' ? d.boss : d.announces)).map(id => ({ id, label: TAB_NAMES[id] }));
    if (!all.some(t => t.id === tab)) tab = 'service';
    return `<div class="window">${head(d.company, d.gradeLabel)}${tabs(all, tab, 'tab')}<div class="body">${TABS[tab](d)}</div></div>`;
  },

  shop(d) {
    const cats = list(d.cats), all = list(d.products);
    if (!cats.some(c => c.id === cat)) cat = cats[0]?.id;
    const chosen = all.filter(p => cart[p.item]), sum = cartTotal(), l = d.loto;
    return `<div class="window">${head(d.title, `Liquide : ${money(d.money)} · Banque : ${money(d.bank)}`)}${cats.length > 1 ? tabs(cats, cat, 'cat') : ''}<div class="body shop">
      <div class="goods">${all.filter(p => p.cat === cat).map(p => `<button class="card" data-act="more" data-v="${esc(p.item)}" data-n="1" ${p.price == null ? 'disabled' : ''}>${image(p.item)}<b>${esc(p.label)}</b><span class="muted">${esc(p.text)}</span>
        <span class="muted">${p.price == null ? 'Rupture de stock' : p.stock ? `${p.stock} en rayon` : 'Dépannage'}</span><span class="price">${p.price == null ? '–' : money(p.price)}</span>${cart[p.item] ? `<span class="n">${cart[p.item]}</span>` : ''}</button>`).join('')}</div>
      <div class="cart">
        ${d.owed ? `<div class="note row"><span class="grow">Gains à encaisser : <b>${money(d.owed)}</b></span><button class="btn main" data-act="cash">Encaisser</button></div>` : ''}
        ${l && cat === 'jeux' ? `<div class="note"><b>Loto : ${money(l.jackpot)}</b><p class="muted">Tirage ${esc(l.draw)}.${l.last ? ` Dernier : ${esc(l.last.numbers)}. ${esc(l.last.text)}` : ''}</p>${list(l.mine).length ? `<p class="muted">Vos grilles : ${list(l.mine).map(esc).join(' / ')}</p>` : ''}</div>` : ''}
        <h2>Panier</h2><div class="lines">${chosen.map(p => `<div class="line"><div class="grow"><b>${esc(p.label)}</b><span class="muted">${money(p.price * cart[p.item])}</span></div>${steps('more', p.item, cart[p.item])}</div>`).join('') || '<p class="empty">Cliquez sur un produit.</p>'}</div>
        <div class="big">${money(sum)}</div>
        <div class="row"><button class="btn main grow" data-act="buy" data-v="money" ${sum && sum <= d.money ? '' : 'disabled'}>Liquide</button><button class="btn main grow" data-act="buy" data-v="bank" ${sum && sum <= d.bank ? '' : 'disabled'}>Carte</button></div>
        ${d.rob ? '<button class="btn danger" data-act="rob" data-sure="Arme en main : braquer ?">Braquer la caisse</button>' : ''}
      </div></div></div>`;
  },

  reserve(d) {
    return `<div class="window">${head('Réserve', d.manage ? 'Dépôt et sortie' : 'Dépôt. Un responsable peut sortir du stock')}<div class="body">
      ${d.carrying ? `<div class="line"><div class="grow"><b>Commande n° ${d.carrying}</b><span class="muted">Elle est dans votre véhicule.</span></div><button class="btn main" data-act="unload">Décharger</button></div>` : ''}
      <div class="cols">${[0, 1].map(k => `<div>${list(d.products).filter((_, i, a) => (i < Math.ceil(a.length / 2)) === (k === 0)).map(p => `<div class="line"><div class="grow"><b>${esc(p.label)}</b><span class="muted">Réserve ${p.reserve} · rayon ${p.shelf} · sur vous ${p.mine}</span></div>
        <input class="q-${esc(p.item)}" type="number" min="1" max="${d.max}" value="${Math.min(d.max, p.mine || p.reserve || 1)}" aria-label="Quantité"><button class="btn" data-act="put" data-v="${esc(p.item)}" ${p.mine ? '' : 'disabled'}>Déposer</button>${d.manage ? `<button class="btn" data-act="take" data-v="${esc(p.item)}" ${p.reserve ? '' : 'disabled'}>Sortir</button>` : ''}</div>`).join('')}</div>`).join('')}</div></div></div>`;
  },

  pickup(d) {
    return `<div class="window small">${head('Grossiste', 'Garez un véhicule à côté, puis chargez')}<div class="body">
      ${d.carrying ? `<p class="note">La commande n° ${d.carrying} est déjà dans votre véhicule : rapportez-la en réserve.</p>` : ''}
      ${list(d.orders).map(o => `<div class="line"><div class="grow"><b>N° ${o.id} · ${money(o.total)}</b><span class="muted">${esc(o.text)}</span></div><button class="btn main" data-act="load" data-v="${o.id}" ${d.carrying ? 'disabled' : ''}>Charger</button></div>`).join('') || '<p class="empty">Aucune commande à retirer.</p>'}
      <p class="muted">Retirée ici, la commande arrive tout de suite. L’entreprise récupère ${d.discount} % et vous touchez une prime.</p></div></div>`;
  },

  smuggler(d) {
    return `<div class="window small">${head('Sans timbre, sans question', `Liquide : ${money(d.money)}`)}<div class="body">
      <div class="line">${image('tabac_contrebande').replace('<img', '<img style="width:7vh;height:7vh;object-fit:contain"')}<div class="grow"><b>${esc(d.label)}</b><span class="muted">${d.left ? `${d.left} paquets pour vous` : `Plus rien. Prochain arrivage dans ${d.minutes} min`}</span></div><span class="price">${money(d.price)}</span></div>
      <div class="row"><input class="f-packs grow" type="number" min="1" max="${d.left}" value="${Math.min(10, d.left)}" aria-label="Paquets"><button class="btn main" data-act="smuggle" ${d.left ? '' : 'disabled'}>Acheter</button></div>
      <p class="muted">Les forces de l’ordre saisissent ces paquets lors d’une fouille.</p></div></div>`;
  },

  scratch(d) {
    return `<div class="window small">${head(d.title, 'Trois montants identiques : vous gagnez ce montant')}<div class="body">
      <div class="ticket" style="--jeu:${/^#[0-9a-f]{6}$/i.test(d.colour) ? d.colour : '#1f9d55'}"><div class="zone"><div class="cells">${cells.map(n => `<span class="${shown && n === d.prize ? 'win' : ''}">${money(n)}</span>`).join('')}</div>${shown ? '' : '<canvas></canvas>'}</div></div>
      ${shown ? `<div class="big center">${d.prize ? money(d.prize) : 'Perdu'}</div><p class="muted center">${d.prize ? (d.prize <= d.instant ? 'Payé en liquide.' : 'À encaisser au comptoir du tabac.') : 'Ce sera pour la prochaine fois.'}</p><button class="btn main" data-act="close">Fermer</button>`
        : '<p class="muted center">Grattez avec la souris.</p><button class="btn" data-act="reveal">Tout gratter</button>'}</div></div>`;
  },

  loto(d) {
    const full = picked.length === d.picks;
    return `<div class="window small">${head('Loto', `Cagnotte : ${money(d.jackpot)} · tirage ${d.draw}`)}<div class="body">
      <p>Cochez ${d.picks} numéros.</p><div class="balls">${Array.from({ length: d.numbers }, (_, i) => i + 1).map(n => `<button class="ball${picked.includes(n) ? ' on' : ''}" data-act="ball" data-v="${n}" ${full && !picked.includes(n) ? 'disabled' : ''}>${n}</button>`).join('')}</div>
      <p class="muted">2 bons numéros : ${money(d.prizes.two)}. 3 : ${money(d.prizes.three)}. ${d.picks} : la cagnotte, partagée entre les gagnants. Les gains attendent au comptoir.</p>
      <div class="row"><button class="btn main grow" data-act="play" ${full ? '' : 'disabled'}>Valider ma grille</button><button class="btn" data-act="flash">Flash : au hasard</button></div></div></div>`;
  },

  ask(d) {
    return `<div class="window small">${head(d.title, `De la part de ${d.from}`, false)}<div class="body"><p>${esc(d.text)}</p>
      <p class="muted">Sans réponse dans ${d.seconds} secondes, c’est refusé.</p>
      <div class="row"><button class="btn main grow" data-act="yes">${esc(d.yes)}</button><button class="btn grow" data-act="no">${esc(d.no)}</button></div></div></div>`;
  },

  admin(d) {
    const here = list(d.points), count = k => here.filter(p => p.kind === k).length;
    return `<div class="window">${head('Bar-tabac', 'Staff : le lieu se place où vous êtes')}<div class="body"><div class="cols">
      <div><h2>Placer ici</h2>${list(d.kinds).map(k => `<button class="line" data-act="create" data-v="${esc(k.id)}"><div class="grow"><b>${esc(k.label)}</b></div><span class="state">${count(k.id) || ''}</span></button>`).join('')}</div>
      <div><h2>Lieux placés (${here.length})</h2>${here.map(p => `<div class="line"><div class="grow"><b>${esc(p.label)}</b><span class="muted">${p.distance != null ? `à ${p.distance} m` : ''}</span></div>
        <button class="btn danger" data-act="remove" data-v="${p.id}" data-sure="Confirmer">Supprimer</button></div>`).join('') || '<p class="empty">Aucun lieu : le tabac n’existe pas encore pour les joueurs.</p>'}
        <p class="muted">Un personnage se place où vous êtes, tourné comme vous.</p>
        <h2>Essai</h2><button class="btn" data-act="fill" data-sure="Confirmer">Remplir la réserve d’un lot de chaque produit</button></div></div></div></div>`;
  },
};

function open(next) {
  if (ui?.type !== next.type) { tab = 'service'; cat = null; cart = {}; lots = {}; }
  ui = next;
  if (next.tab) tab = next.tab;
  if (next.type === 'loto') picked = [];
  if (next.type === 'scratch') { cells = ticket(next.prize, list(next.amounts)); shown = false; }
  for (const p of list(ui.products)) if (ui.type === 'shop' && cart[p.item]) cart[p.item] = p.price == null ? 0 : Math.min(cart[p.item], p.stock || ui.max);
  paint();
}
function paint() {
  const where = ['.body', '.goods', '.lines'], tops = where.map(s => root.querySelector(s)?.scrollTop || 0);
  root.innerHTML = SCREENS[ui.type](ui);
  root.hidden = false;
  where.forEach((s, i) => { const el = root.querySelector(s); if (el) el.scrollTop = tops[i]; });
  const canvas = root.querySelector('canvas');
  if (canvas) cover(canvas);
}

// Le ticket à gratter --------------------------------------------------------------------------------

// Neuf cases : trois fois le gain, et jamais trois fois un autre montant.
function ticket(prize, amounts) {
  const out = prize ? [prize, prize, prize] : [], others = amounts.filter(a => a !== prize).flatMap(a => [a, a]);
  const shuffle = l => { for (let i = l.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [l[i], l[j]] = [l[j], l[i]]; } return l; };
  return shuffle(out.concat(shuffle(others).slice(0, 9 - out.length)));
}

function cover(canvas) {
  const box = canvas.getBoundingClientRect(), g = canvas.getContext('2d');
  canvas.width = box.width; canvas.height = box.height;
  const paintCoat = g.createLinearGradient(0, 0, box.width, box.height);
  paintCoat.addColorStop(0, '#b9bcc9'); paintCoat.addColorStop(.5, '#e4e6ee'); paintCoat.addColorStop(1, '#9a9eb0');
  g.fillStyle = paintCoat;
  g.fillRect(0, 0, box.width, box.height);
  g.fillStyle = '#5d6178'; g.textAlign = 'center'; g.font = `800 ${box.height / 9}px sans-serif`;
  g.fillText('GRATTEZ ICI', box.width / 2, box.height / 2);
  g.globalCompositeOperation = 'destination-out';
  g.lineWidth = box.height / 6; g.lineCap = 'round';
  const done = new Set();
  let last = null;
  const at = e => ({ x: e.clientX - box.left, y: e.clientY - box.top });
  canvas.onpointerdown = e => { last = at(e); canvas.setPointerCapture(e.pointerId); };
  canvas.onpointerup = () => { last = null; };
  canvas.onpointermove = e => {
    if (!last) return;
    const p = at(e);
    g.beginPath(); g.moveTo(last.x, last.y); g.lineTo(p.x, p.y); g.stroke();
    last = p;
    done.add(`${Math.floor(p.x / box.width * 12)}:${Math.floor(p.y / box.height * 9)}`);   // 108 petites zones
    if (done.size >= 60) reveal();
  };
}
function reveal() { if (ui?.type === 'scratch' && !shown) { shown = true; paint(); } }

// Actions ------------------------------------------------------------------------------------------

const field = name => root.querySelector(`.${name}`)?.value;
const boss = (op, data = {}) => api('boss', { op, ...data });
const reply = yes => { hide(); post('answer', { yes }); };
const wanted = all => Object.fromEntries(Object.entries(all).filter(([, n]) => n > 0));

const ACTIONS = {
  close, reveal,
  tab(name) { tab = name; paint(); },
  cat(name) { cat = name; paint(); },
  duty() { api('duty'); },
  announce(id) { api('announce', { id }); },
  resign() { api('resign'); },
  more(item, el) {
    const p = list(ui.products).find(x => x.item === item);
    cart[item] = Math.max(0, Math.min(ui.max, p.stock || ui.max, (cart[item] || 0) + Number(el.dataset.n)));
    paint();
  },
  buy(account) { api('buy', { point: ui.point, account, total: cartTotal(), lines: wanted(cart) }); },
  cash() { api('cash', { point: ui.point }); },
  rob() { api('rob', { point: ui.point }); },
  lot(item, el) { lots[item] = Math.max(0, Math.min(ui.lots, (lots[item] || 0) + Number(el.dataset.n))); paint(); },
  order() { api('order', { lines: wanted(lots) }); },
  price(item) { api('price', { item, price: Number(field(`p-${item}`)) }); },
  put(item) { api('deposit', { point: ui.point, item, count: Number(field(`q-${item}`)) }); },
  take(item) { api('withdraw', { point: ui.point, item, count: Number(field(`q-${item}`)) }); },
  load(id) { api('load', { point: ui.point, id: Number(id) }); },
  unload() { api('unload', { point: ui.point }); },
  smuggle() { api('smuggle', { point: ui.point, count: Number(field('f-packs')) }); },
  ball(n) { n = Number(n); picked = picked.includes(n) ? picked.filter(x => x !== n) : [...picked, n].slice(0, ui.picks); paint(); },
  play() { api('loto', { numbers: picked }); },
  flash() { api('loto', { flash: true }); },
  deposit() { boss('deposit', { amount: Number(field('f-cash')) }); },
  withdraw() { boss('withdraw', { amount: Number(field('f-cash')) }); },
  hire() { boss('hire', { id: Number(field('f-hire')) }); },
  up(id) { boss('grade', { id: Number(id), up: true }); },
  down(id) { boss('grade', { id: Number(id), up: false }); },
  fire(id) { boss('fire', { id: Number(id) }); },
  create(kind) { api('admin', { op: 'create', kind }); },
  remove(id) { api('admin', { op: 'delete', id: Number(id) }); },
  fill() { api('admin', { op: 'fill' }); },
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
