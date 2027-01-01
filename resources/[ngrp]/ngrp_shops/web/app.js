// Magasins NGRP : la fenêtre montre et demande, le serveur vérifie tout.
const root = document.getElementById('root');
const post = (name, body = {}) => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) }).then(r => r.json()).catch(() => null);

// Une table vide de Lua arrive comme {} : toujours une liste.
const list = v => Array.isArray(v) ? v : v ? Object.values(v) : [];
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const money = n => `${Math.round(Number(n) || 0).toLocaleString('fr-FR')} €`;
const image = name => `<img src="https://cfx-nui-zex_inventory/page/images/${encodeURIComponent(name)}.png" alt="" onerror="this.style.visibility='hidden'">`;

let ui = null, waiting = false;
let cart = new Map();   // nom → quantité
let draft = null;       // le magasin que le staff modifie, pas encore enregistré

async function api(action, data = {}) {
  if (waiting) return;
  waiting = true;
  const r = await post('api', { action, data });
  waiting = false;
  if (r?.ok && r.ui && ui) {
    if (action === 'buy') cart.clear();
    open(r.ui);
  }
  return r;
}

function hide() {
  ui = null;
  draft = null;
  cart.clear();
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
  shop(d) {
    const items = list(d.items);
    const lines = items.filter(i => cart.has(i.name));
    const total = lines.reduce((sum, i) => sum + i.price * cart.get(i.name), 0);
    return `<div class="window">${head(d.label, `Liquide : ${money(d.cash)} · Banque : ${money(d.bank)}`)}<div class="cols">
      <div class="body" data-keep="shelf">${items.length ? `<div class="grid">${items.map(i => `<button class="tile" data-act="add" data-v="${esc(i.name)}">${image(i.name)}<b>${esc(i.label)}</b><span class="price">${money(i.price)}</span></button>`).join('')}</div>` : '<p class="empty">Rayons vides.</p>'}</div>
      <div class="body side" data-keep="cart"><h2>Panier</h2>
        ${lines.length ? lines.map(i => `<div class="line">${image(i.name)}<div class="grow"><b>${esc(i.label)}</b><div class="muted">${money(i.price * cart.get(i.name))}</div></div>
          <button class="btn" data-act="less" data-v="${esc(i.name)}">−</button><span class="count">${cart.get(i.name)}</span><button class="btn" data-act="add" data-v="${esc(i.name)}">+</button></div>`).join('') : '<p class="empty">Cliquez sur un article pour l’ajouter.</p>'}
        <div class="pay"><div class="total"><span>Total</span><span>${money(total)}</span></div>
          <button class="btn main" data-act="pay" data-v="money" ${lines.length ? '' : 'disabled'}>Payer en liquide</button>
          <button class="btn" data-act="pay" data-v="bank" ${lines.length ? '' : 'disabled'}>Payer par banque</button></div>
      </div></div></div>`;
  },

  admin(d) {
    const shops = list(d.shops), catalog = list(d.catalog), presets = list(d.presets);
    const label = name => catalog.find(c => c.name === name)?.label || name;
    const s = draft;
    const free = catalog.filter(c => !s?.items.some(i => i.name === c.name));
    return `<div class="window">${head('Magasins', 'Staff : le comptoir se place à l’endroit où vous êtes')}<div class="cols staff">
      <div class="body" data-keep="shops">
        <input class="f-new" placeholder="Nom du nouveau magasin" maxlength="48">
        <button class="btn main" data-act="create">Créer ici</button>
        ${shops.map(x => `<button class="shop${s && x.id === s.id ? ' on' : ''}" data-act="select" data-v="${x.id}"><b>${esc(x.label)}</b><span class="muted">${list(x.items).length} article(s)${x.enabled ? '' : ' · fermé'}</span></button>`).join('')}
      </div>
      <div class="body" data-keep="form">${!s ? '<p class="empty">Créez un magasin ou choisissez-en un à gauche.</p>' : `
        <div class="fields">
          <label>Nom<input class="f-label" maxlength="48" value="${esc(s.label)}"></label>
          <label>Métiers autorisés (vide : tous)<input class="f-jobs" placeholder="police, ambulance" value="${esc(s.jobs)}"></label>
          <label>Ventes versées au métier<input class="f-society" placeholder="vide : personne" value="${esc(s.society)}"></label>
        </div>
        <div class="row">
          <label class="check"><input type="checkbox" class="f-blip" ${s.blip ? 'checked' : ''}>Visible sur la carte</label>
          <label class="check"><input type="checkbox" class="f-enabled" ${s.enabled ? 'checked' : ''}>Ouvert</label>
          <span class="grow"></span>
          <button class="btn" data-act="move">Déplacer ici</button>
          <button class="btn danger" data-act="delete" data-sure="Supprimer ?">Supprimer</button>
        </div>
        <h2>Listes toutes prêtes</h2>
        <div class="row">${presets.map((p, i) => `<button class="btn" data-act="preset" data-v="${i}">+ ${esc(p.label)}</button>`).join('')}</div>
        <h2>Ajouter un article</h2>
        <div class="row">
          <select class="f-item grow">${free.map(c => `<option value="${esc(c.name)}">${esc(c.label)}</option>`).join('')}</select>
          <input class="f-price num" type="number" min="0" placeholder="Prix">
          <button class="btn" data-act="addItem" ${free.length ? '' : 'disabled'}>Ajouter</button>
        </div>
        <h2>En rayon (${s.items.length})</h2>
        ${s.items.map((i, n) => `<div class="line">${image(i.name)}<div class="grow"><b>${esc(label(i.name))}</b></div>
          <input class="num f-line" type="number" min="0" data-i="${n}" value="${i.price}"><span class="muted">€</span><button class="btn danger" data-act="removeItem" data-v="${n}">Retirer</button></div>`).join('')}
        <button class="btn main" data-act="save">Enregistrer</button>`}
      </div></div></div>`;
  },
};

// Le brouillon du staff : repris du serveur après chaque action.
function draftFrom(shop) {
  return shop ? {
    id: shop.id, label: shop.label, blip: !!shop.blip, enabled: !!shop.enabled, society: shop.society || '',
    jobs: list(shop.jobs).join(', '), items: list(shop.items).map(i => ({ name: i.name, price: i.price })),
  } : null;
}

function paint() {
  const scroll = {};
  root.querySelectorAll('[data-keep]').forEach(el => scroll[el.dataset.keep] = el.scrollTop);
  root.innerHTML = SCREENS[ui.type](ui);
  root.hidden = false;
  root.querySelectorAll('[data-keep]').forEach(el => el.scrollTop = scroll[el.dataset.keep] || 0);
}

function open(next) {
  ui = next;
  if (ui.type === 'admin') draft = draftFrom(list(ui.shops).find(s => s.id === ui.selected));
  paint();
}

// Actions ----------------------------------------------------------------------------------------

const ACTIONS = {
  close,
  add(name) { cart.set(name, Math.min(ui.max, (cart.get(name) || 0) + 1)); paint(); },
  less(name) { const n = cart.get(name) - 1; n > 0 ? cart.set(name, n) : cart.delete(name); paint(); },
  pay(account) { api('buy', { shop: ui.id, account, cart: [...cart].map(([name, qty]) => ({ name, qty })) }); },

  create() { api('admin', { op: 'create', label: root.querySelector('.f-new').value }); },
  select(id) { draft = draftFrom(list(ui.shops).find(s => s.id === Number(id))); paint(); },
  move() { api('admin', { op: 'move', id: draft.id }); },
  delete() { api('admin', { op: 'delete', id: draft.id }); },
  save() { api('admin', { op: 'save', ...draft }); },
  preset(i) {
    for (const [name, price] of list(list(ui.presets)[i].items)) {
      if (list(ui.catalog).some(c => c.name === name) && !draft.items.some(x => x.name === name)) draft.items.push({ name, price });
    }
    paint();
  },
  addItem() {
    const name = root.querySelector('.f-item').value;
    const price = Math.max(0, Math.round(Number(root.querySelector('.f-price').value) || 0));
    if (name) draft.items.push({ name, price });
    paint();
  },
  removeItem(n) { draft.items.splice(Number(n), 1); paint(); },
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

// Ce que le staff tape reste dans le brouillon, même quand l'écran se redessine.
root.addEventListener('input', e => {
  if (!draft) return;
  const c = e.target.classList;
  for (const key of ['label', 'jobs', 'society']) if (c.contains(`f-${key}`)) draft[key] = e.target.value;
  for (const key of ['blip', 'enabled']) if (c.contains(`f-${key}`)) draft[key] = e.target.checked;
  if (c.contains('f-line')) draft.items[Number(e.target.dataset.i)].price = Math.max(0, Math.round(Number(e.target.value) || 0));
});

addEventListener('keydown', e => { if (e.key === 'Escape' && ui) close(); });

addEventListener('message', e => {
  const m = e.data;
  if (m.type === 'hide') return hide();
  if (SCREENS[m.type]) { cart.clear(); open(m); }
});
