// Concession NGRP : la fenêtre montre et demande, le serveur vérifie tout.
const root = document.getElementById('root');
const timerBox = document.getElementById('timer');
const post = (name, body = {}) => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) }).then(r => r.json()).catch(() => null);

// Une table vide de Lua arrive comme {} : toujours une liste.
const list = v => Array.isArray(v) ? v : v ? Object.values(v) : [];
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const money = n => `${Math.round(Number(n) || 0).toLocaleString('fr-FR')} €`;
const rgb = c => `rgb(${list(c).join(',')})`;

let ui = null, waiting = false, tick = null;
let pick = { vehicle: null, category: 'Tous', colour: 0 };

async function api(action, data = {}) {
  if (waiting) return;
  waiting = true;
  const r = await post('api', { action, data });
  waiting = false;
  if (r?.ok && r.ui && ui) render(r.ui);
  return r;
}

function hide() {
  ui = null;
  root.hidden = true;
  root.innerHTML = '';
}

function close() {
  if (ui?.type === 'offer') post('api', { action: 'answer', data: { id: ui.id, accept: false } });
  hide();
  post('close');
}

const head = (title, sub) => `<header class="head"><div><h1>${esc(title)}</h1><p>${esc(sub)}</p></div><button class="close" data-act="close">×</button></header>`;
const frame = (title, sub, body, small) => `<div class="window${small ? ' small' : ''}">${head(title, sub)}<div class="body">${body}</div></div>`;
const colourSelect = colours => `<select class="colour">${list(colours).map((c, i) => `<option value="${i}">${esc(c.name)}</option>`).join('')}</select>`;

// Les écrans -------------------------------------------------------------------------------------

const SCREENS = {
  showroom(d) {
    const all = list(d.vehicles);
    const categories = ['Tous', ...new Set(all.map(v => v.category))];
    if (!categories.includes(pick.category)) pick.category = 'Tous';
    const shown = all.filter(v => pick.category === 'Tous' || v.category === pick.category);
    const car = shown.find(v => v.id === pick.vehicle) || shown[0];
    const colours = list(d.colours);
    const sold = car && car.stock !== undefined && car.stock < 1;
    return `<div class="showroom">${head(d.label, d.balance == null ? 'Showroom' : `Sur votre compte : ${money(d.balance)}`)}
      <div class="tabs">${categories.map(c => `<button class="btn${c === pick.category ? ' on' : ''}" data-act="category" data-v="${esc(c)}">${esc(c)}</button>`).join('')}</div>
      <div class="list">${shown.map(v => `<button class="card${v === car ? ' on' : ''}${v.stock !== undefined && v.stock < 1 ? ' out' : ''}" data-act="car" data-v="${v.id}">
        <span><b>${esc(v.label)}</b><span class="muted">${esc(v.category)}${v.stock === undefined ? '' : ` · stock ${v.stock}`}</span></span><span class="price">${money(v.price)}</span></button>`).join('')}</div>
      <div class="foot">
        <div class="row">${colours.map((c, i) => `<button class="swatch${i === pick.colour ? ' on' : ''}" style="background:${rgb(c.rgb)}" title="${esc(c.name)}" data-act="colour" data-v="${i}"></button>`).join('')}</div>
        <div class="row"><button class="btn" data-act="rotate" data-v="-1">‹ Tourner</button><button class="btn" data-act="rotate" data-v="1">Tourner ›</button>
          ${d.test ? '<button class="btn" data-act="test">Essayer</button>' : ''}</div>
        <button class="btn main" data-act="buy" data-sure="Confirmer l’achat" ${!car || sold ? 'disabled' : ''}>${sold ? 'Rupture de stock' : car ? `Acheter · ${money(car.price)}` : 'Aucun véhicule'}</button>
      </div></div>`;
  },

  management(d) {
    const cars = list(d.vehicles), expos = list(d.expos);
    return frame(d.label, d.society ? `Caisse : ${money(d.balance)}` : 'Concession automatique', `
      <h2>Véhicules</h2>
      ${cars.map(v => `<div class="item" data-vehicle="${v.id}">
        <div class="grow"><b>${esc(v.label)}</b><span class="muted">gros ${money(v.wholesale)}${d.society ? ` · stock ${v.stock}` : ''}${d.admin ? '' : ` · prix de ${money(v.min)} à ${money(v.max)}`}</span></div>
        <input class="num price-in" type="number" value="${v.price}"><button class="btn" data-act="price">Prix</button>
        ${d.society && d.boss ? '<input class="qty" type="number" value="1" min="1"><button class="btn" data-act="order" data-sure="Payer">Commander</button>' : ''}
        ${colourSelect(d.colours)}<button class="btn main" data-act="expo">Exposer ici</button></div>`).join('') || '<p class="empty">Catalogue vide : le staff l’ajoute avec /concession.</p>'}
      <h2>Exposition (${expos.length} / ${d.maxExpos})</h2>
      ${expos.map((e, i) => `<div class="item"><div class="grow"><b>${esc(e.label)}</b></div><button class="btn danger" data-act="expoRemove" data-v="${i + 1}">Retirer</button></div>`).join('') || '<p class="muted">Placez-vous à l’endroit voulu, tapez /expo, puis « Exposer ici ».</p>'}`);
  },

  finance(d) {
    const when = at => new Date(at * 1000).toLocaleString('fr-FR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
    return frame(d.label, 'Caisse de la concession', `
      <span class="big">${money(d.balance)}</span>
      ${d.boss ? '<div class="row"><input class="num amount" type="number" min="1" placeholder="Montant"><button class="btn main" data-act="deposit">Déposer</button><button class="btn" data-act="withdraw">Retirer</button></div>' : ''}
      <h2>Mouvements</h2>
      ${list(d.log).map(l => `<div class="item"><div class="grow"><b>${esc(l.type)}</b><span class="muted">${esc(l.label)} · ${when(l.at)}</span></div><span class="price">${l.amount > 0 ? '+' : ''}${money(l.amount)}</span></div>`).join('') || '<p class="empty">Aucun mouvement.</p>'}`);
  },

  resell(d) {
    return frame(d.label, `Rachat à ${d.percent} % du prix de gros`, list(d.vehicles).map(v => `<div class="item">
      <div class="grow"><b>${esc(v.label)}</b><span class="muted">${esc(v.plate)}</span></div>
      ${v.payout ? `<span class="price">${money(v.payout)}</span><button class="btn main" data-act="sell" data-v="${esc(v.plate)}" data-sure="Confirmer">Revendre</button>` : '<span class="muted">Non repris ici</span>'}</div>`).join('') || '<p class="empty">Vous n’avez aucun véhicule.</p>', true);
  },

  contract(d) {
    const cars = list(d.vehicles), buyers = list(d.buyers);
    return frame('Contrat de vente', 'Vendre un véhicule à un joueur', !cars.length ? '<p class="empty">Vous n’avez aucun véhicule à vendre.</p>' : !buyers.length ? '<p class="empty">Personne à côté de vous.</p>' : `
      <div class="fields" style="grid-template-columns:1fr">
        <label>Véhicule<select class="plate">${cars.map(c => `<option value="${esc(c.plate)}">${esc(c.label)} (${esc(c.plate)})</option>`).join('')}</select></label>
        <label>Acheteur<select class="target">${buyers.map(b => `<option value="${b.id}">${esc(b.name)}</option>`).join('')}</select></label>
        <label>Prix<input class="price-in" type="number" min="1"></label>
      </div><button class="btn main" data-act="offer">Envoyer le contrat</button>`, true);
  },

  offer(d) {
    return frame('Contrat de vente', `Proposé par ${d.seller}`, `
      <div class="item"><div class="grow"><b>${esc(d.label)}</b><span class="muted">${esc(d.plate)}</span></div><span class="price">${money(d.price)}</span></div>
      <div class="fields" style="grid-template-columns:1fr"><label>Payer avec<select class="pay"><option value="bank">Banque</option><option value="money">Liquide</option></select></label></div>
      <div class="row"><button class="btn main" data-act="accept" data-sure="Confirmer l’achat">Signer</button><button class="btn" data-act="close">Refuser</button></div>`, true);
  },

  admin(d) {
    const dealers = list(d.dealers);
    const one = dealers.find(x => x.id === d.selected) || dealers[0];
    d.selected = one?.id;
    const POINTS = [['showroom', 'Accueil du showroom'], ['preview', 'Véhicule présenté (facultatif)'], ['spawn', 'Livraison'], ['test', 'Départ d’essai'], ['management', 'Gestion'], ['finance', 'Caisse'], ['resell', 'Rachat']];
    const side = `<div class="body">${dealers.map(x => `<button class="card${x === one ? ' on' : ''}" data-act="dealer" data-v="${x.id}"><span><b>${esc(x.label)}</b><span class="muted">${x.mode === 'society' ? 'Société' : 'Automatique'}${x.enabled ? '' : ' · fermée'}</span></span></button>`).join('')}
      <input class="new-label" maxlength="48" placeholder="Nom"><button class="btn main" data-act="create">Créer</button></div>`;
    const check = (cls, label, on) => `<label class="check"><input type="checkbox" class="${cls}" ${on ? 'checked' : ''}>${label}</label>`;
    const main = !one ? '<div class="body"><p class="empty">Donnez un nom puis « Créer ».</p></div>' : `<div class="body">
      <div class="fields">
        <label>Nom<input class="f-label" maxlength="48" value="${esc(one.label)}"></label>
        <label>Fonctionnement<select class="f-mode"><option value="automatic">Automatique</option><option value="society" ${one.mode === 'society' ? 'selected' : ''}>Société (stock et caisse)</option></select></label>
        <label>Métier<input class="f-job" maxlength="32" value="${esc(one.job)}"></label>
        <label>Rachat (% du prix de gros)<input class="f-buyback" type="number" min="0" max="100" value="${one.buyback}"></label>
      </div>
      <div class="row">${check('f-enabled', 'Ouverte', one.enabled)}${check('f-blip', 'Sur la carte', one.blip)}${check('f-resell', 'Rachat', one.resell)}<button class="btn main" data-act="save">Enregistrer</button></div>
      <h2>Points (placés où vous êtes, tournés comme vous)</h2>
      ${POINTS.map(([kind, label]) => { const set = one.set && one.set[kind]; return `<div class="item"><div class="grow">${label} <span class="muted">${set ? '✔ placé' : '— non placé'}</span></div>
        <button class="btn" data-act="point" data-v="${kind}">Placer ici</button>${set ? `<button class="btn danger" data-act="clear" data-v="${kind}">Retirer</button>` : ''}</div>`; }).join('')}
      <h2>Catalogue</h2>
      <div class="fields">
        <label>Modèle<input class="f-model" list="models" placeholder="Tapez un nom"></label>
        <label>Nom affiché<input class="f-name" maxlength="48"></label>
        <label>Catégorie<input class="f-cat" maxlength="24" value="Divers"></label>
        <label>Prix de vente<input class="f-price" type="number" min="1"></label>
        <label>Prix de gros<input class="f-whole" type="number" min="1"></label>
        <label>&nbsp;<button class="btn main" data-act="addVehicle">Ajouter</button></label>
      </div>
      <datalist id="models">${list(d.models).map(m => `<option value="${esc(m[0])}">${esc(m[1])}</option>`).join('')}</datalist>
      ${list(one.catalog).map(v => `<div class="item" data-vehicle="${v.id}"><div class="grow"><b>${esc(v.label)}</b><span class="muted">${esc(v.model)} · ${esc(v.category)} · gros ${money(v.wholesale)}</span></div>
        <span class="price">${money(v.price)}</span>${colourSelect(d.colours)}<button class="btn" data-act="expo">Exposer ici</button><button class="btn danger" data-act="removeVehicle" data-sure="Sûr ?">Retirer</button></div>`).join('')}
      <h2>Exposition (${list(one.expos).length} / ${d.maxExpos})</h2>
      ${list(one.expos).map((e, i) => `<div class="item"><div class="grow">${esc(e.label)}</div><button class="btn danger" data-act="expoRemove" data-v="${i + 1}">Retirer</button></div>`).join('')}
      <div class="row"><button class="btn danger" data-act="delete" data-sure="Supprimer pour de bon">Supprimer la concession</button></div>
    </div>`;
    return `<div class="window">${head('Concessions', 'Réglages du staff')}<div class="cols">${side}${main}</div></div>`;
  },
};

function render(d) {
  const scrolls = [...root.querySelectorAll('.body, .list')].map(e => e.scrollTop);
  const same = ui?.type === d.type && ui.selected === d.selected;
  ui = d;
  root.innerHTML = SCREENS[d.type](d);
  root.hidden = false;
  if (same) [...root.querySelectorAll('.body, .list')].forEach((e, i) => { e.scrollTop = scrolls[i] || 0; });
}

// Le véhicule présenté suit le choix et la couleur.
let presented = '';
function present() {
  if (ui?.type !== 'showroom') return;
  const car = list(ui.vehicles).find(v => v.id === pick.vehicle);
  if (!car) return;
  const key = `${car.model}:${pick.colour}`;
  if (key === presented) return;
  presented = key;
  post('preview', { model: car.model, colour: list(ui.colours)[pick.colour]?.rgb });
}
function choose() {
  const on = root.querySelector('.card.on');
  if (on) pick.vehicle = Number(on.dataset.v);
  present();
}

// Les boutons ------------------------------------------------------------------------------------

const value = (scope, selector) => scope.querySelector(selector)?.value;
const number = (scope, selector) => Number(value(scope, selector));

function act(button) {
  const a = button.dataset.act, v = button.dataset.v;
  const row = button.closest('[data-vehicle]') || root;
  const vehicle = Number(row.dataset?.vehicle);
  const dealer = ui.dealer;
  const colourOf = colours => list(colours)[number(row, '.colour') || 0]?.rgb;
  const admin = data => api('admin', { id: ui.selected, ...data });

  if (a === 'close') return close();
  if (a === 'category') { pick.category = v; render(ui); return choose(); }
  if (a === 'car') { pick.vehicle = Number(v); render(ui); return present(); }
  if (a === 'colour') { pick.colour = Number(v); render(ui); return present(); }
  if (a === 'rotate') return post('rotate', { d: Number(v) });
  if (a === 'buy' || a === 'test') return api(a, { dealer, vehicle: pick.vehicle, colour: list(ui.colours)[pick.colour]?.rgb });

  if (a === 'dealer') return render({ ...ui, selected: Number(v) });
  if (a === 'create') return admin({ op: 'create', label: value(root, '.new-label') });
  if (a === 'save') return admin({ op: 'save', label: value(root, '.f-label'), mode: value(root, '.f-mode'), job: value(root, '.f-job'), buyback: number(root, '.f-buyback'),
    enabled: root.querySelector('.f-enabled').checked, blip: root.querySelector('.f-blip').checked, resell: root.querySelector('.f-resell').checked });
  if (a === 'point' || a === 'clear') return admin({ op: a, kind: v });
  if (a === 'delete') return admin({ op: 'delete' });
  if (a === 'addVehicle') return admin({ op: 'addVehicle', model: value(root, '.f-model'), label: value(root, '.f-name'), category: value(root, '.f-cat'), price: number(root, '.f-price'), wholesale: number(root, '.f-whole') });
  if (a === 'removeVehicle') return admin({ op: 'removeVehicle', vehicle });

  if (ui.type === 'admin') {
    if (a === 'expo') return api('expo', { dealer: ui.selected, vehicle, colour: colourOf(ui.colours), admin: true });
    if (a === 'expoRemove') return api('expoRemove', { dealer: ui.selected, index: Number(v), admin: true });
  }
  if (a === 'expo') return api('expo', { dealer, vehicle, colour: colourOf(ui.colours) });
  if (a === 'expoRemove') return api('expoRemove', { dealer, index: Number(v) });
  if (a === 'price') return api('price', { dealer, vehicle, price: number(row, '.price-in') });
  if (a === 'order') return api('order', { dealer, vehicle, qty: number(row, '.qty') });
  if (a === 'deposit' || a === 'withdraw') return api(a, { dealer, amount: number(root, '.amount') });
  if (a === 'sell') return api('sell', { dealer, plate: v });
  if (a === 'offer') return api('offer', { plate: value(root, '.plate'), target: number(root, '.target'), price: number(root, '.price-in') }).then(r => { if (r?.ok) close(); });
  if (a === 'accept') {
    const data = { id: ui.id, accept: true, pay: value(root, '.pay') };
    return api('answer', data).then(r => { if (r) { hide(); post('close'); } });
  }
}

root.addEventListener('click', e => {
  const button = e.target.closest('[data-act]');
  if (!button || button.disabled || !ui) return;
  // Les actions qui coûtent ou effacent demandent un second clic.
  if (button.dataset.sure && !button.classList.contains('sure')) {
    const before = button.textContent;
    button.classList.add('sure');
    button.textContent = button.dataset.sure;
    setTimeout(() => { button.classList.remove('sure'); button.textContent = before; }, 3000);
    return;
  }
  act(button);
});

// Le nom affiché reprend celui du modèle choisi.
root.addEventListener('change', e => {
  if (!e.target.matches('.f-model')) return;
  const model = list(ui.models).find(m => m[0] === e.target.value);
  const name = root.querySelector('.f-name');
  if (model && !name.value) name.value = model[1];
});

addEventListener('keydown', e => {
  if (!ui) return;
  if (e.key === 'Escape') return close();
  if (ui.type === 'showroom' && (e.key === 'ArrowLeft' || e.key === 'ArrowRight')) post('rotate', { d: e.key === 'ArrowLeft' ? -1 : 1 });
});

addEventListener('message', ({ data }) => {
  if (!data?.type) return;
  if (data.type === 'hide') { presented = ''; return hide(); }
  if (data.type === 'timer') {
    let left = data.seconds;
    const show = () => { timerBox.textContent = `Essai : ${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`; };
    clearInterval(tick);
    show();
    timerBox.hidden = false;
    tick = setInterval(() => { left = Math.max(0, left - 1); show(); }, 1000);
    return;
  }
  if (data.type === 'timerEnd') { clearInterval(tick); timerBox.hidden = true; return; }
  if (!SCREENS[data.type]) return;
  if (data.type === 'showroom') { pick = { vehicle: null, category: 'Tous', colour: 0 }; presented = ''; }
  render(data);
  choose();
});
