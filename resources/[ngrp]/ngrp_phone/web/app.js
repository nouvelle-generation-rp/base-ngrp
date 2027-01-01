'use strict';

const $ = (s) => document.querySelector(s);
const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'ngrp_phone';
const post = (name, body = {}) => fetch(`https://${resource}/${name}`, {
  method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
}).then((r) => r.json()).catch(() => false);
const api = (name, data = {}) => post('api', { name, data });
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const money = (n) => `${Number(n || 0).toLocaleString('fr-FR')} €`;
const when = (ts) => (ts ? new Date(ts * 1000).toLocaleString('fr-FR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }) : '');
const NEO_URL = window.NEO_URL || 'https://cfx-nui-ngrp_neo/web/index.html?embed=1';

const store = {
  get: (k, d) => { try { return JSON.parse(localStorage.getItem(`ngrp.${k}`)) ?? d; } catch (e) { return d; } },
  set: (k, v) => localStorage.setItem(`ngrp.${k}`, JSON.stringify(v)),
};

const state = { open: false, boot: {}, time: '', photos: [], camera: false, app: 'lock', token: 0, call: null, note: null, thread: null };

// Icônes dessinées pour ce téléphone (traits sur une grille de 24).
const ICONS = {
  phone: '<path d="M6 3h3l1.6 4.6-2.1 1.6a12 12 0 0 0 6.3 6.3l1.6-2.1L21 15v3a3 3 0 0 1-3 3A15 15 0 0 1 3 6a3 3 0 0 1 3-3Z"/>',
  messages: '<path d="M4 5h16v11H10l-5 4v-4H4Z"/><path d="M8 9.5h8M8 12.5h5"/>',
  contacts: '<circle cx="12" cy="8" r="4"/><path d="M4 21c1-5 4-7 8-7s7 2 8 7"/>',
  bank: '<path d="M3 9l9-6 9 6M5 10v8M10 10v8M14 10v8M19 10v8M3 21h18"/>',
  garage: '<path d="M4 16v-4l2-5h12l2 5v4ZM4 12h16M7 16v3M17 16v3"/><circle cx="8" cy="14" r=".6"/><circle cx="16" cy="14" r=".6"/>',
  permis: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="8.5" cy="11" r="2"/><path d="M5.5 16c.5-2 5.5-2 6 0M14 10h4M14 14h4"/>',
  notes: '<path d="M6 3h9l4 4v14H6ZM9 10h7M9 14h7M9 18h4"/>',
  camera: '<path d="M3 8h4l2-3h6l2 3h4v11H3Z"/><circle cx="12" cy="13" r="3.5"/>',
  gallery: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="8.5" cy="9" r="1.5"/><path d="M4 18l5-5 4 4 3-3 4 4"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  neo: '<path d="M12 3l8 3v6c0 4.500-3.200 7.700-8 9-4.800-1.300-8-4.500-8-9V6Z"/><path d="M8.500 12l2.500 2.500 4.500-5"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2"/>',
};

const APPS = {
  phone: ['Téléphone', '#14b8a6'], messages: ['Messages', '#7b2ff7'], contacts: ['Contacts', '#c43dd1'], bank: ['Banque', '#ff2e88'],
  garage: ['Garage', '#ff7a3d'], permis: ['Permis', '#0e9fb8'], notes: ['Notes', '#f2a93b'], camera: ['Photo', '#4a2a8a'],
  gallery: ['Galerie', '#e0489e'], clock: ['Horloge', '#2b1650'], settings: ['Réglages', '#6f5a96'], neo: ['NEO', '#1f56c4'],
};
const DOCK = ['phone', 'messages', 'contacts', 'bank'];

function toast(text) {
  const box = $('#toast');
  box.textContent = text;
  box.classList.remove('hidden');
  clearTimeout(box.timer);
  box.timer = setTimeout(() => box.classList.add('hidden'), 2600);
}

function banner(title, text, seconds) {
  const box = $('#banner');
  box.innerHTML = `${esc(title)}<small>${esc(text)}</small>`;
  box.classList.remove('hidden');
  clearTimeout(box.timer);
  if (seconds) box.timer = setTimeout(() => box.classList.add('hidden'), seconds * 1000);
}

let ring;
function ringing(on) {
  clearInterval(ring);
  if (!on || store.get('silent', false)) return;
  const beep = () => {
    try {
      const audio = new AudioContext();
      [0, 0.25].forEach((at) => {
        const o = audio.createOscillator();
        const g = audio.createGain();
        o.frequency.value = 880; g.gain.value = 0.06;
        o.connect(g).connect(audio.destination);
        o.start(audio.currentTime + at); o.stop(audio.currentTime + at + 0.18);
      });
      setTimeout(() => audio.close(), 700);
    } catch (e) { /* pas de son */ }
  };
  beep();
  ring = setInterval(beep, 2000);
}

// Affichage ---------------------------------------------------------------------------------

function page(title, body, action) {
  $('#view').innerHTML = `<div class="page"><div class="head"><h1>${esc(title)}</h1>${action || ''}</div><div class="body">${body}</div></div>`;
}
const empty = (text) => `<div class="empty">${esc(text)}</div>`;
const avatar = (name) => `<span class="avatar">${esc(String(name || '?').trim().charAt(0).toUpperCase())}</span>`;
const on = (selector, fn, root = $('#view')) => root.querySelectorAll(selector).forEach((el) => el.addEventListener('click', () => fn(el)));

function icon(id) {
  const [, color] = APPS[id];
  return `<span class="icon" style="background:${color}"><svg viewBox="0 0 24 24">${ICONS[id]}</svg></span>`;
}

function tile(id) {
  const count = id === 'messages' && state.boot.unread ? `<span class="pill">${state.boot.unread}</span>` : '';
  return `<button class="app" data-app="${id}">${icon(id)}<span>${APPS[id][0]}</span>${count}</button>`;
}

function go(app, arg) {
  state.app = app;
  state.thread = null;
  const token = ++state.token;
  $('#screen').className = `screen wall-${store.get('wall', 0)}`;
  VIEWS[app](() => token === state.token, arg);
}

const VIEWS = {
  lock() {
    $('#view').innerHTML = `<div class="lock"><div class="big" data-clock>${esc(state.time)}</div><div class="sub">${esc(state.boot.name || '')}</div>${state.note ? `<div class="note"><b>${esc(state.note.name)}</b><br>${esc(state.note.body)}</div>` : ''}<div class="hint">Touchez pour ouvrir</div></div>`;
    on('.lock', () => go('home'));
  },

  home() {
    const list = Object.keys(APPS).filter((id) => !DOCK.includes(id) && (id !== 'neo' || state.boot.police) && ((id !== 'camera' && id !== 'gallery') || state.camera));
    $('#view').innerHTML = `<div class="grid">${list.map(tile).join('')}</div><div class="dock">${DOCK.map(tile).join('')}</div>`;
    on('[data-app]', (el) => (el.dataset.app === 'camera' ? post('camera') : go(el.dataset.app)));
  },

  async phone(alive, tab = 'keys') {
    const tabs = `<div class="tabs"><button data-tab="keys" class="${tab === 'keys' ? 'on' : ''}">Clavier</button><button data-tab="recents" class="${tab === 'recents' ? 'on' : ''}">Récents</button><button data-tab="sos" class="${tab === 'sos' ? 'on' : ''}">Urgences</button></div>`;
    let body = '';
    if (tab === 'keys') {
      body = `<div class="dialed" id="dialed"></div><div class="keys">${['1', '2', '3', '4', '5', '6', '7', '8', '9'].map((k) => `<button data-key="${k}">${k}</button>`).join('')}<button data-key="del">⌫</button><button data-key="0">0</button><button class="call" data-key="go">Appeler</button></div>`;
    } else if (tab === 'sos') {
      body = Object.entries(SOS).map(([n, label]) => `<button class="row" data-number="${n}">${avatar(label)}<span class="grow">${n}<small>${label}</small></span></button>`).join('');
    } else {
      const list = (await api('recents')) || [];
      if (!alive()) return;
      body = list.map((c) => `<button class="row" data-number="${esc(c.number)}">${avatar(c.name)}<span class="grow"><span class="${!c.out && !c.answered ? 'red' : ''}">${esc(c.name)}</span><small>${c.out ? 'Sortant' : 'Entrant'}${c.answered ? '' : ' · sans réponse'} · ${when(c.date)}</small></span></button>`).join('') || empty('Aucun appel');
    }
    page('Téléphone', body);
    $('.head').insertAdjacentHTML('afterend', tabs);
    on('[data-tab]', (el) => go('phone', el.dataset.tab));
    on('[data-number]', (el) => call(el.dataset.number));
    let number = '';
    on('[data-key]', (el) => {
      const k = el.dataset.key;
      if (k === 'go') return call(number);
      number = k === 'del' ? number.slice(0, -1) : (number + k).slice(0, 7);
      $('#dialed').textContent = number.length > 3 ? `${number.slice(0, 3)}-${number.slice(3)}` : number;
      return null;
    });
  },

  emergency(alive, number) {
    page(`Appel au ${number}`, `<div class="card"><span class="label">${SOS[number]}</span></div><textarea class="field" id="text" maxlength="300" placeholder="Que se passe-t-il ? Y a-t-il des blessés ?"></textarea><button class="btn red" data-send>Transmettre l'appel</button>`, '<button data-back>Retour</button>');
    on('[data-back]', () => go('phone', 'sos'));
    on('[data-send]', async () => {
      const text = $('#text').value.trim();
      if (text.length < 3) return toast('Expliquez la situation');
      const r = await post('emergency', { number, text });
      if (r && r.ok) return go('home');
      return toast((r && r.error) || 'Appel impossible');
    });
  },

  async messages(alive) {
    const list = (await api('messages.threads')) || [];
    if (!alive()) return;
    state.boot.unread = list.reduce((n, t) => n + t.unread, 0);
    page('Messages', list.map((t) => `<button class="row" data-number="${esc(t.number)}">${avatar(t.name)}<span class="grow">${esc(t.name)}${t.unread ? ` <b class="red">• ${t.unread}</b>` : ''}<small>${esc(t.body)}</small></span></button>`).join('') || empty('Aucun message'), '<button data-new>Nouveau</button>');
    on('[data-number]', (el) => go('thread', el.dataset.number));
    on('[data-new]', () => go('compose'));
  },

  compose() {
    page('Nouveau', `<input class="field" id="to" placeholder="Numéro (555-1234)"><input class="field" id="text" maxlength="500" placeholder="Message"><button class="btn" data-send>Envoyer</button>`, '<button data-back>Retour</button>');
    on('[data-back]', () => go('messages'));
    on('[data-send]', async () => {
      const number = $('#to').value;
      const r = await api('messages.send', { number, body: $('#text').value });
      if (r && r.ok) go('thread', number); else toast((r && r.error) || 'Envoi impossible');
    });
  },

  async thread(alive, number) {
    const t = await api('messages.thread', { number });
    if (!alive() || !t || !t.number) return;
    state.thread = t.number;
    page(t.name, `<div class="chat">${t.messages.map((m) => `<div class="bubble ${m.mine ? 'mine' : ''}">${esc(m.body)}</div>`).join('')}</div>`, '<button data-call>Appeler</button><button data-back>Retour</button>');
    $('.page').insertAdjacentHTML('beforeend', '<div class="composer"><input id="text" maxlength="500" placeholder="Message"><button data-send>➤</button></div>');
    const box = $('.body');
    box.scrollTop = box.scrollHeight;
    const send = async () => {
      const r = await api('messages.send', { number: t.number, body: $('#text').value });
      if (r && r.ok) go('thread', t.number); else toast((r && r.error) || 'Envoi impossible');
    };
    on('[data-send]', send);
    $('#text').addEventListener('keydown', (e) => { if (e.key === 'Enter') send(); });
    on('[data-back]', () => go('messages'));
    on('[data-call]', () => call(t.number));
  },

  async contacts(alive) {
    const list = (await api('contacts.list')) || [];
    if (!alive()) return;
    page('Contacts', `<div class="card"><span class="label">Mon numéro</span><div class="big">${esc(state.boot.number)}</div></div>${list.map((c) => `<button class="row" data-id="${c.id}">${avatar(c.name)}<span class="grow">${esc(c.name)}<small>${esc(c.number)}</small></span></button>`).join('') || empty('Aucun contact')}`, '<button data-new>Ajouter</button>');
    on('[data-new]', () => go('newContact'));
    on('[data-id]', (el) => go('contact', list.find((c) => String(c.id) === el.dataset.id)));
  },

  newContact() {
    page('Ajouter', '<input class="field" id="name" maxlength="40" placeholder="Nom"><input class="field" id="number" placeholder="555-1234"><button class="btn" data-save>Enregistrer</button>', '<button data-back>Retour</button>');
    on('[data-back]', () => go('contacts'));
    on('[data-save]', async () => {
      const r = await api('contacts.add', { name: $('#name').value, number: $('#number').value });
      if (r && r.ok) go('contacts'); else toast((r && r.error) || 'Impossible');
    });
  },

  contact(alive, c) {
    page(c.name, `<div class="card"><span class="label">Numéro</span><div class="big">${esc(c.number)}</div></div><button class="btn green" data-call>Appeler</button><button class="btn" data-msg>Message</button><button class="btn flat" data-pay>Faire un virement</button><button class="btn red" data-del>Supprimer</button>`, '<button data-back>Retour</button>');
    on('[data-back]', () => go('contacts'));
    on('[data-call]', () => call(c.number));
    on('[data-msg]', () => go('thread', c.number));
    on('[data-pay]', () => go('bank', c.number));
    on('[data-del]', async () => { await api('contacts.delete', { id: c.id }); go('contacts'); });
  },

  async bank(alive, to) {
    const b = await api('bank');
    if (!alive() || !b) return;
    const fines = b.fines ? `<div class="card"><span class="label">${b.fines} amende(s) impayée(s)</span><div class="big">${money(b.finesTotal)}</div></div><button class="btn flat" data-fines>Payer mes amendes</button>` : '';
    page('Banque', `<div class="card"><span class="label">Solde du compte</span><div class="big">${money(b.bank)}</div><span class="label">Espèces : ${money(b.cash)}</span></div>${fines}<input class="field" id="to" placeholder="Numéro du destinataire" value="${esc(to || '')}"><input class="field" id="amount" type="number" min="1" placeholder="Montant"><button class="btn" data-pay>Envoyer</button>`);
    on('[data-fines]', () => post('fines'));
    let sure = false;
    on('[data-pay]', async (el) => {
      if (!sure) { sure = true; el.textContent = `Confirmer ${money($('#amount').value)} ?`; return; }
      const r = await api('bank.transfer', { number: $('#to').value, amount: $('#amount').value });
      if (r && r.ok) { toast('Virement envoyé'); go('bank'); } else { sure = false; el.textContent = 'Envoyer'; toast((r && r.error) || 'Impossible'); }
    });
    ['#to', '#amount'].forEach((s) => $(s).addEventListener('input', () => { sure = false; $('[data-pay]').textContent = 'Envoyer'; }));
  },

  async garage(alive) {
    const list = (await api('garage')) || [];
    if (!alive()) return;
    page('Garage', list.map((v) => `<div class="row">${avatar(v.model)}<span class="grow">${esc(v.model)}<small>${esc(v.plate)} · ${v.impounded ? 'En fourrière' : (Number(v.stored) === 1 || v.stored === true ? 'Au garage' : 'Sorti')} · ${Number(v.insured) === 1 ? 'Assuré' : 'Non assuré'}</small></span></div>`).join('') || empty('Aucun véhicule'));
  },

  async permis(alive) {
    const d = await api('permis');
    if (!alive() || !d) return;
    page('Permis', `<div class="card"><span class="label">${d.hasLicense ? 'Permis de conduire' : 'Aucun permis'}</span><div class="big">${d.hasLicense ? `${d.points} / ${d.max}` : '—'}</div></div>${(d.history || []).map((h) => `<div class="row"><span class="grow">${esc(h.type)}${h.points ? ` (${h.points} pt)` : ''}<small>${esc(h.raison)} · ${when(h.date)}</small></span></div>`).join('')}`);
  },

  notes() {
    const list = store.get('notes', []);
    page('Notes', list.map((n, i) => `<button class="row" data-i="${i}"><span class="grow">${esc(n.split('\n')[0] || 'Sans titre')}<small>${esc(n.slice(0, 60))}</small></span></button>`).join('') || empty('Aucune note'), '<button data-new>Nouvelle</button>');
    on('[data-new]', () => go('note', -1));
    on('[data-i]', (el) => go('note', Number(el.dataset.i)));
  },

  note(alive, i) {
    const list = store.get('notes', []);
    page('Note', `<textarea class="field" id="text" maxlength="1000">${esc(i >= 0 ? list[i] : '')}</textarea><button class="btn" data-save>Enregistrer</button>${i >= 0 ? '<button class="btn red" data-del>Supprimer</button>' : ''}`, '<button data-back>Retour</button>');
    on('[data-back]', () => go('notes'));
    on('[data-save]', () => {
      const text = $('#text').value.trim();
      if (i >= 0) list.splice(i, 1);
      if (text) list.unshift(text);
      store.set('notes', list.slice(0, 30));
      go('notes');
    });
    on('[data-del]', () => { list.splice(i, 1); store.set('notes', list); go('notes'); });
  },

  gallery() {
    page('Galerie', `<div class="shots">${state.photos.map((p, i) => `<button data-i="${i}" style="background-image:url('${esc(p.image)}')"></button>`).join('')}</div>${state.photos.length ? '' : empty('Aucune photo')}<button class="btn" data-take>Prendre une photo</button>`);
    on('[data-take]', () => post('camera'));
    on('[data-i]', (el) => go('photo', state.photos[Number(el.dataset.i)]));
  },

  photo(alive, p) {
    page('Photo', `<img class="photo" src="${esc(p.image)}" alt=""><button class="btn red" data-del>Supprimer</button>`, '<button data-back>Retour</button>');
    on('[data-back]', () => go('gallery'));
    on('[data-del]', () => { post('photos', { remove: p.id }); state.photos = state.photos.filter((x) => x.id !== p.id); go('gallery'); });
  },

  clock(alive) {
    page('Horloge', `<div class="card"><span class="label">Heure en ville</span><div class="big" data-clock>${esc(state.time)}</div></div><div class="card"><span class="label">Chronomètre</span><div class="big" id="watch">00:00.0</div></div><button class="btn" data-start>Démarrer</button><button class="btn flat" data-reset>Remettre à zéro</button>`);
    let from = 0; let total = 0; let loop;
    const show = () => {
      if (!alive()) return clearInterval(loop);
      const t = total + (from ? Date.now() - from : 0);
      $('#watch').textContent = `${String(Math.floor(t / 60000)).padStart(2, '0')}:${String(Math.floor(t / 1000) % 60).padStart(2, '0')}.${Math.floor(t / 100) % 10}`;
      return null;
    };
    on('[data-start]', (el) => {
      if (from) { total += Date.now() - from; from = 0; clearInterval(loop); el.textContent = 'Démarrer'; } else { from = Date.now(); loop = setInterval(show, 100); el.textContent = 'Arrêter'; }
      show();
    });
    on('[data-reset]', () => { total = 0; if (from) from = Date.now(); show(); });
  },

  settings() {
    const wall = store.get('wall', 0);
    const silent = store.get('silent', false);
    page('Réglages', `<div class="card"><span class="label">Mon numéro</span><div class="big">${esc(state.boot.number)}</div></div><span class="empty">Fond d'écran</span><div class="walls">${[0, 1, 2, 3].map((i) => `<button class="wall-${i} ${i === wall ? 'on' : ''}" data-wall="${i}"></button>`).join('')}</div><button class="btn flat" data-silent>Sonnerie : ${silent ? 'coupée' : 'activée'}</button>`);
    on('[data-wall]', (el) => { store.set('wall', Number(el.dataset.wall)); go('settings'); });
    on('[data-silent]', () => { store.set('silent', !silent); go('settings'); });
  },

  neo() {
    $('#view').innerHTML = `<iframe class="neo" src="${NEO_URL}"></iframe>`;
  },
};

// Appels ------------------------------------------------------------------------------------

const SOS = { 15: 'SAMU', 17: 'Police secours', 18: 'Sapeurs-pompiers', 112: 'Urgences européennes', 114: 'Urgences par SMS' };

async function call(number) {
  if (SOS[number]) return go('emergency', number);
  const r = await api('call.start', { number });
  if (!r || !r.ok) toast((r && r.error) || 'Appel impossible');
}

function renderCall() {
  const box = $('#callview');
  const c = state.call;
  if (!c) return box.classList.add('hidden');
  const what = { ringing: 'Appel entrant', outgoing: 'Appel en cours…', active: 'En ligne' }[c.state];
  box.innerHTML = `${avatar(c.name)}<div class="who">${esc(c.name)}</div><div class="what">${esc(what)} · ${esc(c.number)}</div><div class="actions">${c.state === 'ringing' ? '<button class="btn green" data-answer>Décrocher</button>' : ''}<button class="btn red" data-hangup>Raccrocher</button></div>`;
  box.classList.remove('hidden');
  on('[data-answer]', () => api('call.answer'), box);
  on('[data-hangup]', () => api('call.end'), box);
  return null;
}

function callChanged(update) {
  if (update.state === 'ended') {
    state.call = null;
    ringing(false);
    $('#banner').classList.add('hidden');
    if (state.open) toast(update.reason || 'Appel terminé');
    return renderCall();
  }
  state.call = { ...state.call, ...update };
  ringing(state.call.state === 'ringing');
  if (!state.open && state.call.state === 'ringing') banner(`Appel de ${state.call.name}`, 'Sortez votre téléphone pour répondre');
  else $('#banner').classList.add('hidden');
  return renderCall();
}

// Messages du jeu ----------------------------------------------------------------------------

async function keepShot(shot) {
  const img = new Image();
  img.src = shot;
  await img.decode();
  const canvas = document.createElement('canvas');
  let width = Math.min(480, img.width);
  let image = '';
  for (let q = 0.8; width > 80; q -= 0.1) {
    canvas.width = width;
    canvas.height = Math.round((img.height / img.width) * width);
    canvas.getContext('2d').drawImage(img, 0, 0, canvas.width, canvas.height);
    image = canvas.toDataURL('image/jpeg', Math.max(0.4, q));
    if (image.length <= 47000) break;
    width -= 60;
  }
  post('photos', { keep: image });
}

window.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.phone === 'home' && state.open) return go('home');
  if (d.action === 'open') {
    state.open = true;
    state.boot = d.boot || {};
    state.time = d.time;
    state.photos = d.photos || [];
    state.camera = d.camera;
    $('#phone').classList.remove('hidden');
    $('#banner').classList.add('hidden');
    go(d.view || (state.call ? 'home' : 'lock'));
    renderCall();
  } else if (d.action === 'close') {
    state.open = false;
    state.token += 1;
    $('#phone').classList.add('hidden');
    $('#view').innerHTML = '';
  } else if (d.action === 'time') {
    state.time = d.time;
    $('#time').textContent = d.time;
    document.querySelectorAll('[data-clock]').forEach((el) => { el.textContent = d.time; });
  } else if (d.action === 'photos') {
    state.photos = d.photos || [];
    if (state.app === 'gallery') go('gallery');
  } else if (d.action === 'shot') {
    keepShot(d.image).catch(() => toast('Photo perdue'));
  } else if (d.action === 'call') {
    callChanged(d.call);
  } else if (d.action === 'message') {
    state.note = d.message;
    if (!state.open) { banner(d.message.name, d.message.body, 6); return null; }
    if (state.app === 'thread' && state.thread === d.message.number) go('thread', state.thread);
    else { state.boot.unread = (state.boot.unread || 0) + 1; toast(`${d.message.name} : ${d.message.body}`); if (state.app === 'messages' || state.app === 'home') go(state.app); }
  }
  if (d.time) $('#time').textContent = d.time;
  return null;
});

$('#homebar').addEventListener('click', () => go('home'));
document.addEventListener('keydown', (e) => {
  const typing = /INPUT|TEXTAREA/.test(e.target.tagName);
  if (e.key === 'Escape' || (e.key === 'ArrowUp' && !typing)) post('close');
});
