'use strict';
// Interface du garage NGRP : garage, fourrière, véhicules de service, mise en fourrière et gestion (staff).
const RESOURCE = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'ngrp_garage';
const $ = (s) => document.querySelector(s);
const list = (v) => (Array.isArray(v) ? v : Object.values(v || {}));   // une table Lua vide peut arriver en {}

const CAR = 'M4 16v-4l2.2-5.2h11.6L20 12v4ZM4.5 12h15M7 16v2.5M17 16v2.5M7.5 14h.1M16.5 14h.1';
const state = { mode: null, tabs: [], tab: 0, pick: 0, query: '', fee: 0, name: null, last: 0 };

function post(name, data = {}) {
  return fetch(`https://${RESOURCE}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data) }).catch(() => {});
}

// Petite fabrique d'éléments : le texte passe toujours par textContent.
function el(tag, props = {}, ...kids) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (key === 'class') node.className = value;
    else if (key === 'text') node.textContent = value;
    else if (key.startsWith('on')) node.addEventListener(key.slice(2), value);
    else if (value !== false && value != null) node.setAttribute(key, value === true ? '' : value);
  }
  for (const kid of kids) if (kid) node.append(kid);
  return node;
}

function icon() {
  const box = el('span', { class: 'badge' });
  box.innerHTML = `<svg viewBox="0 0 24 24"><path d="${CAR}"/></svg>`;
  return box;
}

const nameOf = (v) => v.customLabel || v.label || v.modelLabel || v.model || 'Véhicule';
const percent = (n) => Math.max(0, Math.min(100, Math.round(n)));
function fuelOf(v) {
  const level = Number(v.props?.fuelLevel);
  return Number.isFinite(level) && level > 0 ? percent(level) : 100;
}
function healthOf(v) {
  const d = v.props?._damage;
  return d ? percent(((d.bodyHealth ?? 1000) + (d.engineHealth ?? 1000)) / 20) : 100;
}

function tabsFor(mode, d) {
  if (mode === 'garage') {
    return [
      { id: 'personal', label: 'Mes véhicules', list: list(d.personal), action: 'retrieve', owner: true },
      { id: 'shared', label: 'Clés reçues', list: list(d.shared), action: 'retrieve' },
      { id: 'impounded', label: 'En fourrière', list: list(d.impounded), action: 'none' },
      { id: 'lost', label: 'Dehors', list: list(d.lost), action: 'recall', owner: true },
    ].filter((t, i) => i === 0 || t.list.length);
  }
  if (mode === 'impound') {
    const tabs = [{ id: 'mine', label: 'Mes véhicules', list: list(d.impounded), action: 'pay' }];
    if (list(d.agentList).length) tabs.push({ id: 'agent', label: 'Agent', list: list(d.agentList), action: 'release' });
    return tabs;
  }
  return [{ id: 'service', label: 'Service', action: 'service', list: list(d.catalog).map((c) => ({ ...c, plate: c.model })) }];
}

function status(tab, v) {
  if (tab.id === 'lost') return ['Dehors', true];
  if (tab.action === 'service') return v.locked ? ['Grade insuffisant', true] : ['Disponible', false];
  if (tab.id === 'shared') return ['Clé partagée', false];
  if (v.isImpounded) {
    if (tab.id === 'agent') return ['Saisi', true];
    if (v.canRetrieve) return ['Récupérable', false];
    if (v.jobOnly) return ['Agent requis', true];
    if (v.unlimited) return ['Sans limite', true];
    return [`Encore ${v.timeLeft} min`, true];
  }
  return ['Au garage', false];
}

const shown = () => {
  const q = state.query.trim().toLowerCase();
  const all = state.tabs[state.tab]?.list || [];
  return q ? all.filter((v) => `${nameOf(v)} ${v.plate} ${v.model}`.toLowerCase().includes(q)) : all;
};

function gauge(label, value) {
  const bar = el('span', { class: `segments${value < 30 ? ' low' : ''}` });
  for (let i = 0; i < 20; i++) bar.append(el('i', { class: i < Math.round(value / 5) ? 'full' : '' }));
  return el('div', { class: 'gauge' }, el('span', { text: label }), bar, el('b', { text: `${value}%` }));
}

function renderList() {
  const tab = state.tabs[state.tab];
  const vehicles = shown();
  state.pick = Math.max(0, Math.min(state.pick, vehicles.length - 1));
  const body = $('#body');
  body.replaceChildren(...vehicles.map((v, i) => {
    const [text, warn] = status(tab, v);
    const meta = el('div', { class: 'meta' });
    if (tab.action === 'service') meta.append(el('span', { text: v.minGrade > 0 ? `Grade ${v.minGrade}+` : 'Tous les grades' }));
    else meta.append(el('span', { class: 'plate', text: v.plate }), el('span', { text: tab.id === 'agent' ? v.ownerName : v.model }));
    return el('button', { class: `card${i === state.pick ? ' on' : ''}`, type: 'button', onclick: () => { state.pick = i; renderList(); } },
      icon(), el('div', {}, el('div', { class: 'name', text: nameOf(v) }), meta), el('span', { class: `chip${warn ? ' warn' : ''}`, text }));
  }));
  if (!vehicles.length) body.append(el('p', { class: 'empty', text: state.query ? 'Aucun résultat.' : 'Aucun véhicule ici.' }));
  body.querySelector('.card.on')?.scrollIntoView({ block: 'nearest' });
  renderDetail(tab, vehicles[state.pick]);
}

function renderDetail(tab, v) {
  const box = $('#detail');
  box.replaceChildren();
  if (!v) return;
  const head = el('div', { class: 'detail-head' }, el('div', { class: 'name', text: nameOf(v) }));
  if (tab.id === 'personal') head.append(el('button', { class: 'ghost', type: 'button', text: 'Renommer', onclick: () => rename(v) }));
  box.append(head);
  if (tab.action !== 'service') box.append(gauge('Essence', fuelOf(v)), gauge('État', healthOf(v)));

  let label = 'Sortir', blocked = false;
  if (tab.action === 'recall') label = state.fee > 0 ? `Rappeler (${state.fee} €)` : 'Rappeler';
  else if (tab.action === 'none') { label = 'Voir la fourrière'; blocked = true; }
  else if (tab.action === 'pay') { label = v.canRetrieve ? `Récupérer${v.cost > 0 ? ` (${v.cost} €)` : ''}` : 'Indisponible'; blocked = !v.canRetrieve; }
  else if (tab.action === 'release') label = 'Libérer';
  else if (tab.action === 'service' && v.locked) { label = 'Grade insuffisant'; blocked = true; }

  const actions = el('div', { class: 'actions' }, el('button', { class: 'go', type: 'button', text: label, disabled: blocked, onclick: primary }));
  if (tab.id === 'personal') actions.append(el('button', { class: 'ghost', type: 'button', text: 'Clés', onclick: () => post('requestPlayerList', { plate: v.plate }) }));
  box.append(actions);
}

function primary() {
  const tab = state.tabs[state.tab];
  const v = shown()[state.pick];
  if (!tab || !v || Date.now() - state.last < 700) return;   // pas de double envoi
  state.last = Date.now();
  if (tab.action === 'retrieve') post('retrieveVehicle', { plate: v.plate });
  else if (tab.action === 'recall') post('recallVehicle', { plate: v.plate });
  else if (tab.action === 'pay' && v.canRetrieve) post('retrieveImpounded', { plate: v.plate, asAgent: false });
  else if (tab.action === 'release') post('retrieveImpounded', { plate: v.plate, asAgent: true });
  else if (tab.action === 'service' && !v.locked) post('retrieveJobCatalogVehicle', { entryId: v.id });
}

function renderTabs() {
  $('#tabs').replaceChildren(...state.tabs.map((t, i) => el('button', {
    class: `tab${i === state.tab ? ' on' : ''}`, type: 'button', text: `${t.label} · ${t.list.length}`,
    onclick: () => { state.tab = i; state.pick = 0; renderTabs(); renderList(); },
  })));
}

function frame(title, subtitle, search) {
  $('#title').textContent = title;
  $('#subtitle').textContent = subtitle;
  $('#searchbar').classList.toggle('hidden', !search);
  $('#tabs').classList.toggle('hidden', !search);
  $('#panel').classList.remove('hidden');
}

function openList(mode, title, subtitle, data, keep) {
  state.tabs = tabsFor(mode, data);
  if (!keep) { state.tab = 0; state.pick = 0; state.query = ''; $('#search').value = ''; closeModal(); }
  state.mode = mode;
  if (state.tab >= state.tabs.length) state.tab = 0;
  frame(title, subtitle, true);
  renderTabs();
  renderList();
}

// Fenêtres --------------------------------------------------------------------------------------
function modal(title, ...content) {
  $('#modal-title').textContent = title;
  $('#modal-body').replaceChildren(...content.filter(Boolean));
  $('#modal').classList.remove('hidden');
}
function closeModal() { $('#modal').classList.add('hidden'); }

function rename(v) {
  const input = el('input', { type: 'text', maxlength: '64', value: nameOf(v), autocomplete: 'off', spellcheck: 'false' });
  const save = () => {
    const value = input.value.trim();
    v.customLabel = value && value !== v.model ? value : null;
    post('renameVehicle', { plate: v.plate, customLabel: v.customLabel || '' });
    closeModal();
    renderList();
  };
  input.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.stopPropagation(); save(); } });
  modal('Nom du véhicule', el('label', { class: 'field' }, el('span', { text: v.plate }), input), el('button', { class: 'go', type: 'button', text: 'Enregistrer', onclick: save }));
  input.focus();
  input.select();
}

function showKeys(d) {
  const holders = list(d.keyHolders).map((k) => el('div', { class: 'block line' }, el('span', { text: k.name }),
    el('button', { class: 'ghost danger', type: 'button', text: 'Retirer', onclick: () => post('revokeKeys', { plate: d.plate, sharedWith: k.sharedWith }) })));
  const near = list(d.players).map((p) => el('div', { class: 'block line' }, el('span', { text: p.name }),
    el('button', { class: 'ghost', type: 'button', text: 'Donner', onclick: () => post('giveKeys', { plate: d.plate, targetId: p.id }) })));
  const none = !holders.length && !near.length && el('p', { class: 'empty', text: 'Personne à côté de vous.' });
  modal(`Clés · ${d.plate}`, ...holders, ...near, none);
}

// Mise en fourrière -----------------------------------------------------------------------------
function openPound(d) {
  closeModal();
  state.mode = 'pound';
  frame('Fourrière', `${d.model || 'Véhicule'} · ${d.plate}`, false);
  const out = el('b', { text: '2 h' });
  const hours = el('input', { type: 'range', min: '1', max: '72', value: '2', oninput: (e) => { out.textContent = `${e.target.value} h`; } });
  const cost = el('input', { type: 'number', min: '0', value: d.defaultCost ?? 3000 });
  const forever = el('input', { type: 'checkbox', onchange: () => { hours.disabled = forever.checked; out.textContent = forever.checked ? 'Illimitée' : `${hours.value} h`; } });
  const agent = el('input', { type: 'checkbox' });
  $('#body').replaceChildren(el('div', { class: 'block' },
    el('label', { class: 'field' }, el('span', {}, 'Durée ', out), hours),
    el('label', { class: 'check' }, forever, el('span', { text: 'Durée illimitée' })),
    el('label', { class: 'field' }, el('span', { text: 'Montant (€)' }), cost),
    el('label', { class: 'check' }, agent, el('span', { text: 'Sortie par un agent uniquement' }))));
  $('#detail').replaceChildren(el('button', { class: 'go', type: 'button', text: 'Mettre en fourrière', onclick: () => post('policeImpound', {
    plate: d.plate, netId: d.netId, duration: parseInt(hours.value, 10) || 2, cost: parseInt(cost.value, 10) || 0, jobOnly: agent.checked, unlimited: forever.checked,
  }) }));
}

// Gestion (staff) -------------------------------------------------------------------------------
function sure(button, run) {   // un second clic confirme
  if (button.classList.contains('sure')) return run();
  button.classList.add('sure');
  button.textContent = 'Confirmer ?';
  setTimeout(() => { button.classList.remove('sure'); button.textContent = 'Supprimer'; }, 3000);
}

function adminCard(g) {
  const kind = g.type === 'public' ? 'Public' : g.type === 'impound' ? 'Fourrière' : `Métier : ${g.job}`;
  const card = el('div', { class: 'block' },
    el('div', { class: 'line' }, el('div', { class: 'name', text: `${g.id}. ${g.name}` }), el('span', { class: `chip${g.spawns ? '' : ' warn'}`, text: g.spawns ? `${g.spawns} place(s)` : 'Sans sortie' })),
    el('small', { text: kind }),
    el('div', { class: 'actions' },
      el('button', { class: 'go', type: 'button', text: 'Sortie ici', onclick: () => post('admin', { op: 'spawn', id: g.id }) }),
      el('button', { class: 'ghost danger', type: 'button', text: 'Supprimer', onclick: (e) => sure(e.target, () => post('admin', { op: 'delete', id: g.id })) })));
  if (g.type === 'job') {
    for (const v of list(g.vehicles)) {
      card.append(el('div', { class: 'line' }, el('span', { text: `${v.label} (${v.model}) · grade ${v.grade}+` }),
        el('button', { class: 'ghost danger', type: 'button', text: 'Retirer', onclick: () => post('admin', { op: 'removeVehicle', id: g.id, model: v.model }) })));
    }
    const model = el('input', { type: 'text', placeholder: 'Modèle (ex. police)', maxlength: '64' });
    const label = el('input', { type: 'text', placeholder: 'Nom affiché', maxlength: '64' });
    const grade = el('input', { type: 'number', placeholder: 'Grade', min: '0', value: '0' });
    card.append(el('div', { class: 'field' }, model), el('div', { class: 'pair' }, el('div', { class: 'field' }, label), el('div', { class: 'field' }, grade)),
      el('button', { class: 'ghost', type: 'button', text: 'Ajouter ce véhicule', onclick: () => model.value.trim() && post('admin', { op: 'addVehicle', id: g.id, model: model.value.trim(), label: label.value.trim(), grade: parseInt(grade.value, 10) || 0 }) }));
  }
  return card;
}

function openAdmin(d) {
  state.mode = 'admin';
  frame('Gestion', 'Créez les garages là où vous vous tenez', false);
  const kind = el('select', {}, el('option', { value: 'public', text: 'Garage public' }), el('option', { value: 'fourriere', text: 'Fourrière' }), el('option', { value: 'job', text: 'Garage de métier' }));
  const job = el('input', { type: 'text', placeholder: 'Métier : police, gendarmerie, pm…', maxlength: '32' });
  const jobField = el('div', { class: 'field hidden' }, job);
  const name = el('input', { type: 'text', placeholder: 'Nom du garage', maxlength: '60' });
  kind.addEventListener('change', () => jobField.classList.toggle('hidden', kind.value !== 'job'));
  const create = el('div', { class: 'block' }, el('h2', { text: 'Nouveau' }), el('div', { class: 'field' }, kind), jobField, el('div', { class: 'field' }, name),
    el('button', { class: 'go', type: 'button', text: 'Créer ici', onclick: () => {
      const type = kind.value === 'job' ? job.value.trim().toLowerCase() : kind.value;
      if (type && name.value.trim()) post('admin', { op: 'create', kind: type, name: name.value.trim() });
    } }));
  const body = $('#body');
  const scroll = body.scrollTop;
  body.replaceChildren(create, ...list(d.garages).map(adminCard));
  body.scrollTop = scroll;
  $('#detail').replaceChildren();
}

function hide() {
  state.mode = null;
  closeModal();
  $('#panel').classList.add('hidden');
}
function close() { hide(); post('close'); }

window.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.type === 'openGarage') { state.fee = d.recallFee || 0; openList('garage', d.label || 'Garage', 'Garage personnel', d); }
  else if (d.type === 'refreshGarage') { if (state.mode === 'garage') openList('garage', $('#title').textContent, 'Garage personnel', d, true); }
  else if (d.type === 'openImpound') openList('impound', 'Fourrière', 'Véhicules saisis', d);
  else if (d.type === 'openJobGarage') openList('job', d.label || 'Service', 'Véhicules de service', d);
  else if (d.type === 'openPoliceImpound') openPound(d);
  else if (d.type === 'openAdmin') openAdmin(d);
  else if (d.type === 'playerList') showKeys(d);
  else if (d.type === 'hide') hide();
});

$('#close').addEventListener('click', close);
$('#modal-close').addEventListener('click', closeModal);
$('#search').addEventListener('input', (e) => { state.query = e.target.value; state.pick = 0; renderList(); });

document.addEventListener('keydown', (e) => {
  if (!state.mode) return;
  if (e.key === 'Escape') return $('#modal').classList.contains('hidden') ? close() : closeModal();
  if (!$('#modal').classList.contains('hidden') || !['garage', 'impound', 'job'].includes(state.mode)) return;
  if (e.key === 'ArrowDown') { e.preventDefault(); state.pick++; renderList(); }
  else if (e.key === 'ArrowUp') { e.preventDefault(); state.pick--; renderList(); }
  else if (e.key === 'Enter') { e.preventDefault(); primary(); }
});
