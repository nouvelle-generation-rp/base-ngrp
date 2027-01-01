'use strict';
// Tablette de service. Chaque écran est une fonction de VIEWS ; chaque bouton porte data-act, traité par ACTS.

const $ = (selector) => document.querySelector(selector);
const EMBED = new URLSearchParams(location.search).has('embed');   // affichée dans le téléphone
const post = (name, body = {}) => fetch(`https://${EMBED ? 'ngrp_neo' : GetParentResourceName()}/${name}`, {
  method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
}).then((r) => r.json()).catch(() => null);
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const arr = (v) => (Array.isArray(v) ? v : Object.values(v || {}));   // une table Lua vide arrive en objet
const money = (n) => `${Number(n || 0).toLocaleString('fr-FR')} €`;
const day = (ts, time = true) => (ts ? new Date(Number(ts) * 1000).toLocaleString('fr-FR', { day: '2-digit', month: '2-digit', year: 'numeric', ...(time ? { hour: '2-digit', minute: '2-digit' } : {}) }) : '');
const birth = (v) => { const m = /^(\d{4})-(\d\d)-(\d\d)/.exec(String(v ?? '')); if (m) return `${m[3]}/${m[2]}/${m[1]}`; const n = Number(v); return n > 1e11 || n < -1e11 ? day(n / 1000, false) : (v || 'inconnue'); };
const ago = (s) => { const m = Math.floor((Number(s) || 0) / 60); return m < 1 ? "à l'instant" : `il y a ${m} min`; };
const plural = (n, word) => `${n} ${word}${Math.abs(n) > 1 ? 's' : ''}`;
// Texte noir ou blanc, selon la couleur du service.
const ink = (hex) => { const [r, g, b] = [1, 3, 5].map((i) => (parseInt(String(hex).slice(i, i + 2), 16) / 255) ** 2.2); return 1.05 / (0.2126 * r + 0.7152 * g + 0.0722 * b + 0.05) >= 3 ? '#fff' : '#1b1500'; };
const can = (right) => !!(S.agent && S.agent.rights && S.agent.rights[right]);

const S = { agent: null, view: 'calls', calls: [], staff: [], call: null, people: { q: '', list: null, file: null }, car: { q: '', data: null }, fine: { target: null, id: null, filter: '', found: null }, room: 'ALL', offenses: [] };

const ICONS = {
  calls: '<path d="M6 17v-5a6 6 0 0 1 12 0v5M4 20h16v-3H4zM12 3V2M5 6 4 5M19 6l1-1"/>',
  people: '<circle cx="12" cy="8" r="4"/><path d="M4.500 20c1-4 4-6 7.500-6s6.500 2 7.500 6"/>',
  car: '<path d="M4 16v-4l2.200-5h11.600L20 12v4zM4 12h16M7 16v2.500M17 16v2.500"/>',
  fine: '<path d="M6 3h12v18l-3-2-3 2-3-2-3 2zM9 8h6M9 12h6"/>',
  chat: '<path d="M4 5h16v11H9l-5 4z"/>',
};
const TABS = [['calls', 'Appels'], ['people', 'Personnes', 'people'], ['car', 'Véhicules', 'vehicles'], ['fine', 'Verbaliser', 'fines'], ['chat', 'Messages']];

// Cadre -------------------------------------------------------------------------------------

function toast(text) {
  const box = $('#toast');
  box.textContent = text;
  box.classList.remove('hidden');
  clearTimeout(box.timer);
  box.timer = setTimeout(() => box.classList.add('hidden'), 3200);
}
const tell = (r) => { toast((r && r.message) || 'Action impossible.'); return !!(r && r.success); };

function rail() {
  const a = S.agent;
  const staff = arr(S.staff).filter(Boolean).map((s) => `<div>${esc(s.short)}<b>${Number(s.count) || 0}</b></div>`).join('');
  $('#rail').innerHTML = `<div class="svc"><b>${esc(a.serviceName)}</b><span>${esc(a.name)}</span><small>${esc(a.gradeLabel)}</small></div>
    <div class="tabs">${a.duty ? TABS.filter((t) => !t[2] || can(t[2])).map(([id, label]) => `<button type="button" data-act="tab" data-id="${id}" class="${S.view === id ? 'on' : ''}"><svg viewBox="0 0 24 24">${ICONS[id]}</svg>${label}${id === 'calls' && S.calls.length ? `<i>${S.calls.length}</i>` : ''}</button>`).join('') : ''}</div>
    <div class="staff">${a.duty && staff ? `En service${staff}` : ''}</div>
    <button type="button" class="duty ${a.duty ? 'on' : ''}" data-act="duty">${a.duty ? 'Terminer mon service' : 'Prendre mon service'}</button>`;
}

function show(view) {
  if (view) S.view = view;
  rail();
  const off = !S.agent.duty;
  $('#title').textContent = off ? S.agent.serviceName : TABS.find((t) => t[0] === S.view)[1];
  if (off) {
    $('#body').innerHTML = `<div class="off"><h2>Vous êtes hors service</h2><p class="soft">Prenez votre service pour recevoir les appels et consulter les fichiers.</p><button type="button" class="btn main" data-act="duty">Prendre mon service</button></div>`;
    return;
  }
  VIEWS[S.view]();
}

function theme() {
  const light = localStorage.getItem('neo.theme') === 'light';
  $('#tablet').classList.toggle('light', light);
  $('#theme').textContent = light ? 'Mode sombre' : 'Mode clair';
}

async function start(profile) {
  S.agent = profile;
  $('#tablet').style.setProperty('--svc', profile.color);
  $('#tablet').style.setProperty('--rail', profile.rail);
  document.documentElement.style.setProperty('--svc', profile.color);
  document.documentElement.style.setProperty('--ink', ink(profile.color));
  const tab = TABS.find((t) => t[0] === S.view);
  if (tab[2] && !can(tab[2])) S.view = 'calls';
  theme();
  $('#tablet').classList.remove('hidden');
  show();
  if (profile.duty) await poll();
}

// L'écran ouvert se tient à jour ; fermé, il ne demande rien.
let drawn = '';
async function poll() {
  const answer = await post('getDispatch');
  if (!answer) return;
  S.calls = arr(answer.calls);
  S.staff = arr(answer.staff);
  const now = JSON.stringify([S.calls.map((c) => [c.id, c.count, c.mine, c.phone, arr(c.units), ago(c.age)]), S.staff]);
  if (now === drawn) return;
  drawn = now;
  rail();
  if (S.view === 'calls') VIEWS.calls();
}
setInterval(() => {
  if (!S.agent || !S.agent.duty || $('#tablet').classList.contains('hidden')) return;
  poll();
  if (S.view === 'chat') talk();
}, 4000);

// Écrans ------------------------------------------------------------------------------------

const num = (n) => (/^\d+$/.test(String(n)) ? `<span class="num n${esc(n)}">${esc(n)}</span>` : `<span class="num nSVC">${esc(n)}</span>`);
const fact = (label, value) => (value ? `<dt>${label}</dt><dd>${value}</dd>` : '');
const split = (first, side, open) => `<div class="split ${open ? 'open' : ''}"><div class="col first">${first}</div><div class="col side"><button type="button" class="btn back" data-act="back">Retour à la liste</button>${side}</div></div>`;
const none = (title, text) => `<div class="empty"><b>${title}</b>${text}</div>`;
// Garde la position des listes, et ce qui est déjà écrit dans l'avis, quand l'écran est redessiné.
function paint(html) {
  const before = [...document.querySelectorAll('#body .scroll')].map((el) => el.scrollTop);
  const typed = S.view === 'fine' ? ['note', 'amount', 'pts'].map((id) => [id, value(`#${id}`)]) : [];
  $('#body').innerHTML = html;
  typed.forEach(([id, text]) => { if (text && $(`#${id}`)) $(`#${id}`).value = text; });
  document.querySelectorAll('#body .scroll').forEach((el, i) => { el.scrollTop = before[i] || 0; });
}

function callFile(c) {
  if (!c) return `<div class="file">${none('Aucun appel sélectionné', 'Choisissez un appel dans la liste.')}</div>`;
  const units = arr(c.units);
  const step = { going: ['there', 'Je suis sur les lieux'], there: ['close', 'Intervention terminée'] }[c.mine] || ['going', "Prendre l'appel"];
  return `<div class="file scroll"><div class="head">${num(c.number)}<div><h2>${esc(c.title)}</h2><span class="soft">${c.urgent ? '<span class="flag">Urgent</span> · ' : ''}${ago(c.age)}${c.count > 1 ? ` · signalé ${Number(c.count)} fois` : ''}</span></div></div>
    ${c.info ? `<p class="say">${esc(c.info)}</p>` : ''}
    <dl class="facts">${fact('Lieu', esc(c.street))}${fact('Appelant', esc(c.name))}${fact('Téléphone', esc(c.phone))}${fact('Arme', esc(c.weapon))}${fact('Véhicule', esc([c.vehicle, c.color].filter(Boolean).join(', ')))}${fact('Plaque', esc(c.plate))}</dl>
    <h3>Unités engagées</h3><div class="units">${units.map((u) => `<span class="unit" style="--u:${esc(u.color)};--uink:${ink(u.color)}"><em>${esc(u.short)}</em>${esc(u.name)}<small>${u.there ? 'sur les lieux' : 'en route'}</small></span>`).join('') || '<span class="soft">Aucune pour le moment.</span>'}</div>
    <div class="acts"><button type="button" class="btn main" data-act="${step[0] === 'close' ? 'closeCall' : 'step'}" data-step="${step[0]}" data-id="${Number(c.id)}">${step[1]}</button>
    ${c.pos ? `<button type="button" class="btn" data-act="gps" data-id="${Number(c.id)}">Itinéraire</button>` : ''}
    ${c.plate && can('vehicles') ? `<button type="button" class="btn" data-act="plate" data-plate="${esc(c.plate)}">Contrôler la plaque</button>` : ''}
    ${c.mine ? `<button type="button" class="btn" data-act="step" data-step="leave" data-id="${Number(c.id)}">Me désengager</button>` : ''}
    ${c.mine !== 'there' ? `<button type="button" class="btn bad" data-act="closeCall" data-sure="Clore pour tous ?" data-id="${Number(c.id)}">Clore l'appel</button>` : ''}</div></div>`;
}

function personFile(f) {
  if (!f) return `<div class="file">${none('Aucune fiche ouverte', 'Cherchez une personne par son nom.')}</div>`;
  const c = f.citizen; const p = f.permisInfo; const max = p ? Number(p.maxPoints) || 12 : 12; const left = p ? Number(p.points) || 0 : 0;
  const wanted = Number(c.wanted) === 1;
  const kinds = { retrait: 'Retrait', ajout: 'Restitution', retrait_permis: 'Retrait du permis', invalidation: 'Permis invalidé' };
  const permis = p ? `<h3>Permis de conduire</h3>
    ${p.hasLicense ? `<b>${left} points sur ${max}</b><div class="points ${left <= 4 ? 'low' : ''}">${Array.from({ length: max }, (_, i) => `<i class="${i < left ? 'on' : ''}"></i>`).join('')}</div>` : '<p>Pas de permis en cours de validité.</p>'}
    ${p.activeBan ? `<p class="flag">Interdiction de le repasser ${p.activeBan.indefinite ? 'sans limite de durée' : `jusqu'au ${day(p.activeBan.until_ts)}`}. ${esc(p.activeBan.raison)}</p>` : ''}
    ${can('sanction') ? `<div class="stack" style="margin-top:.8rem">${p.hasLicense ? `<div class="line"><input class="short" id="pts" type="number" min="1" max="${max}" placeholder="Points"><input id="why" maxlength="200" placeholder="Motif"></div><div class="acts" style="margin-top:0"><button type="button" class="btn" data-act="points" data-type="retrait">Retirer les points</button><button type="button" class="btn" data-act="points" data-type="ajout">Restituer</button><button type="button" class="btn bad" data-act="revoke" data-sure="Retirer le permis ?">Retirer le permis</button></div>` : ''}${p.activeBan ? `<div><button type="button" class="btn" data-act="unban" data-id="${Number(p.activeBan.id)}">Lever l'interdiction</button></div>` : ''}</div>` : ''}
    ${arr(p.history).map((h) => `<div class="log"><div>${esc(kinds[h.type] || h.type)}${Number(h.points) ? ` de ${plural(Number(h.points), 'point')}` : ''} : ${esc(h.raison)}<br><span class="soft">${esc(h.agent_name)}, ${day(h.date)}${Number(h.revoked) === 1 ? ' · annulé' : ''}</span></div>${can('sanction') && Number(h.revoked) !== 1 && Number(h.points) ? `<button type="button" class="btn" data-act="undo" data-id="${Number(h.id)}" data-sure="Annuler ?">Annuler</button>` : ''}</div>`).join('')}` : '';
  const search = can('wanted') ? `<h3>Personne recherchée</h3>${wanted ? '<button type="button" class="btn" data-act="wanted" data-on="0">Retirer du fichier</button>' : '<div class="line"><input id="wantedWhy" maxlength="300" placeholder="Motif de la recherche"><button type="button" class="btn" data-act="wanted" data-on="1">Inscrire</button></div>'}` : '';
  const record = can('record') ? `<h3>Antécédents</h3><div class="stack"><textarea id="fact" maxlength="1000" placeholder="Faits constatés"></textarea><div><button type="button" class="btn" data-act="addRecord">Ajouter aux antécédents</button></div></div>${arr(f.casier).map((r) => `<div class="log"><div>${esc(r.reason)}<br><span class="soft">${esc(r.agent_name)}, ${day(r.created_at)}</span></div><button type="button" class="btn bad" data-act="delRecord" data-id="${Number(r.id)}" data-sure="Effacer ?">Effacer</button></div>`).join('') || '<p class="soft" style="margin-top:.6rem">Aucun antécédent.</p>'}`
    : '<h3>Antécédents</h3><p class="soft">Les antécédents et les personnes recherchées sont réservés à la police nationale et à la gendarmerie. Demandez-leur un contrôle par message.</p>';
  return `<div class="file scroll"><div class="head"><div><h2>${esc(c.firstname)} ${esc(c.lastname)}</h2><span class="soft">Date de naissance : ${esc(birth(c.dateofbirth))}</span></div>${can('fines') ? '<button type="button" class="btn main" data-act="fineHim">Verbaliser</button>' : ''}</div>
    ${wanted ? `<div class="banner"><b>Personne recherchée</b>${esc(c.wanted_reason)}</div>` : ''}${permis}${search}${record}</div>`;
}

function carFile(d) {
  if (!d) return `<div class="file">${none('Aucun véhicule contrôlé', 'Entrez une plaque, ou approchez-vous à moins de 5 mètres pour la lire.')}</div>`;
  if (!d.success) return `<div class="file">${none('Contrôle impossible', esc(d.message))}</div>`;
  const o = d.owner || {}; const name = `${o.firstname || ''} ${o.lastname || ''}`.trim();
  if (d.not_registered) return `<div class="file"><span class="plate"><span>${esc(d.plate)}</span></span><div class="banner"><b>Plaque inconnue du fichier</b>Véhicule non immatriculé, volé ou fausse plaque.</div></div>`;
  const stolen = d.stolen && d.stolen !== 'Non';
  return `<div class="file scroll"><span class="plate"><span>${esc(d.plate)}</span></span>${stolen ? '<div class="banner"><b>Véhicule signalé volé</b></div>' : ''}
    <dl class="facts">${fact('Titulaire', esc(name || 'Inconnu'))}${fact('Modèle', esc(d.vehicle))}${fact('Assurance', d.assurance_valid ? `Valable jusqu'au ${esc(d.assurance)}` : '<span class="flag">Non assuré</span>')}${fact('Vol', stolen ? '<span class="flag">Signalé</span>' : 'Aucun signalement')}</dl>
    ${o.identifier && can('people') ? `<div class="acts"><button type="button" class="btn main" data-act="person" data-id="${esc(o.identifier)}">Fiche du titulaire</button></div>` : ''}</div>`;
}

const personRow = (c, act, on) => `<button type="button" class="item ${on ? 'on' : ''}" data-act="${act}" data-id="${esc(c.identifier)}" data-name="${esc(`${c.firstname || ''} ${c.lastname || ''}`.trim())}"><div><b>${esc(c.firstname)} ${esc(c.lastname)}</b><small>${esc(birth(c.dateofbirth))}${Number(c.wanted) === 1 ? ' · <span class="flag">Recherché</span>' : ''}</small></div></button>`;

function offenseList() {
  const words = S.fine.filter.toLowerCase(); let group = ''; let html = '';
  S.offenses.forEach((o) => {
    if ((o.crime && !can('crimes')) || (words && !`${o.label} ${o.group}`.toLowerCase().includes(words))) return;
    if (o.group !== group) { group = o.group; html += `<div class="group">${esc(group)}</div>`; }
    html += `<button type="button" class="item ${S.fine.id === o.id ? 'on' : ''}" data-act="offense" data-id="${esc(o.id)}"><div><b>${esc(o.label)}</b><small>${o.crime ? 'Délit' : `Contravention de ${o.class}e classe`}</small></div><span class="sum">${money(o.amount)}<small>${Number(o.points) ? plural(-o.points, 'point') : 'sans point'}</small></span></button>`;
  });
  if (can('crimes')) html += `<div class="group">Autre</div><button type="button" class="item ${S.fine.id === 'autre' ? 'on' : ''}" data-act="offense" data-id="autre"><div><b>Infraction hors barème</b><small>Montant et points libres</small></div></button>`;
  return html;
}

function fineFile() {
  const f = S.fine; const o = S.offenses.find((x) => x.id === f.id); const other = f.id === 'autre';
  if (!o && !other) return `<div class="file">${none('Choisissez une infraction', 'Le montant et les points viennent du barème.')}</div>`;
  return `<div class="file scroll"><h2>${other ? 'Infraction hors barème' : esc(o.label)}</h2><span class="soft">${other ? 'Montant libre' : (o.crime ? 'Délit, amende forfaitaire délictuelle' : `Contravention de ${o.class}e classe`)}${o && Number(o.points) ? ` · ${plural(Number(o.points), 'point')} en moins au paiement` : ''}${o && o.retention ? ' · rétention du permis' : ''}</span>
    ${other ? '<div class="line" style="margin-top:1rem"><input id="amount" type="number" min="1" placeholder="Montant en €"><input id="pts" type="number" min="0" max="12" placeholder="Points retirés"></div>' : `<div class="rates"><div>${o.low ? money(o.low) : 'Sans'}<small>${o.low ? '<br>minorée' : '<br>minoration'}</small></div><div class="now"><b>${money(o.amount)}</b><small>forfaitaire</small></div><div>${money(o.high)}<small><br>majorée</small></div></div>`}
    <h3>Contrevenant</h3>${f.target ? `<div class="log"><div><b>${esc(f.target.name)}</b></div><button type="button" class="btn" data-act="untarget">Changer</button></div>` : `<div class="line"><input id="who" maxlength="60" placeholder="Prénom ou nom" data-enter="findTarget"><button type="button" class="btn" data-act="findTarget">Chercher</button></div><div class="list" style="margin-top:.5rem">${f.found ? (f.found.map((c) => personRow(c, 'target')).join('') || '<p class="soft">Personne à ce nom.</p>') : ''}</div>`}
    <h3>Précisions</h3><textarea id="note" maxlength="250" placeholder="${other ? "Nature de l'infraction (obligatoire)" : 'Lieu, vitesse relevée… (facultatif)'}"></textarea>
    <div class="acts"><button type="button" class="btn main" data-act="sendFine">Envoyer l'avis</button></div></div>`;
}

const VIEWS = {
  calls() {
    if (S.call && !S.calls.some((c) => c.id === S.call)) S.call = null;
    const list = S.calls.map((c) => `<button type="button" class="item ${S.call === c.id ? 'on' : ''}" data-act="call" data-id="${Number(c.id)}">${num(c.number)}<div><b>${esc(c.title)}</b><small>${c.urgent ? '<span class="flag">Urgent</span> · ' : ''}${ago(c.age)}${arr(c.units).length ? ` · ${plural(arr(c.units).length, 'unité')}` : ''}</small>${c.street ? `<small>${esc(c.street)}</small>` : ''}</div></button>`).join('');
    paint(split(`<div class="scroll"><div class="list">${list || none('Aucun appel en cours', 'Les nouveaux appels arrivent ici.')}</div></div><button type="button" class="btn bad wide" data-act="backup" data-sure="Confirmer la demande">Demander un renfort</button>`, callFile(S.calls.find((c) => c.id === S.call)), S.call));
  },
  people() {
    const p = S.people;
    paint(split(`<div class="line"><input id="q" maxlength="60" placeholder="Prénom ou nom" value="${esc(p.q)}" data-enter="findPerson"><button type="button" class="btn main" data-act="findPerson">Chercher</button></div><div class="scroll"><div class="list">${p.list ? (p.list.map((c) => personRow(c, 'person', p.file && p.file.citizen.identifier === c.identifier)).join('') || none('Personne à ce nom', "Vérifiez l'orthographe.")) : ''}</div></div>`, personFile(p.file), p.file));
  },
  car() {
    paint(split(`<div class="line"><input id="q" maxlength="8" placeholder="Plaque" value="${esc(S.car.q)}" data-enter="findCar"><button type="button" class="btn main" data-act="findCar">Contrôler</button></div><button type="button" class="btn wide" data-act="scan">Lire la plaque la plus proche</button>`, carFile(S.car.data), S.car.data));
  },
  async fine() {
    if (!S.offenses.length) S.offenses = arr(await post('offenses'));
    if (S.view !== 'fine') return;
    paint(split(`<input id="filter" placeholder="Chercher une infraction" value="${esc(S.fine.filter)}"><div class="scroll" id="offenses">${offenseList()}</div>`, fineFile(), S.fine.id));
  },
  chat() {
    const rooms = [['ALL', 'Tous les services'], [S.agent.channel, S.agent.serviceName]];
    $('#body').innerHTML = `<div class="chat"><div class="rooms">${rooms.map(([id, label]) => `<button type="button" class="${S.room === id ? 'on' : ''}" data-act="room" data-id="${esc(id)}">${esc(label)}</button>`).join('')}</div><div class="scroll talk" id="talk"></div><div class="line"><input id="say" maxlength="500" placeholder="Message" data-enter="say"><button type="button" class="btn main" data-act="say">Envoyer</button></div></div>`;
    talked = '';
    talk();
  },
};

let talked = '';
async function talk() {
  const list = arr(await post('getChatMessages', { channel: S.room })).reverse();
  const box = $('#talk');
  if (!box) return;
  const html = list.map((m) => { const me = m.sender_identifier === S.agent.identifier; return `<p class="${me ? 'me' : ''}"><small>${me ? 'Vous' : esc(m.sender_name)}${m.date ? `, ${new Date(m.date * 1000).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' })}` : ''}</small>${esc(m.message)}</p>`; }).join('') || none('Aucun message', 'Écrivez le premier.');
  if (html === talked) return;
  talked = html;
  box.innerHTML = html;
  box.scrollTop = box.scrollHeight;
}

// Actions -----------------------------------------------------------------------------------

const value = (selector) => ($(selector) ? $(selector).value.trim() : '');
const who = () => S.people.file.citizen.identifier;
async function openPerson(id) {
  const file = await post('getCitizen', { identifier: id });
  if (!file || !file.citizen) return toast('Fiche introuvable.');
  S.people.file = file;
  return show('people');
}
// Fait la demande, dit le résultat, relit la fiche.
async function onPerson(name, body) { if (tell(await post(name, body))) await openPerson(who()); }

const ACTS = {
  close: () => post('close'),
  theme() { localStorage.setItem('neo.theme', $('#tablet').classList.contains('light') ? 'dark' : 'light'); theme(); },
  async duty() {
    const on = !S.agent.duty;
    if (!tell(await post('setDuty', { on }))) return;
    S.agent.duty = on; S.calls = []; S.staff = []; drawn = '';
    show('calls');
    if (on) poll();
  },
  tab: (d) => show(d.id),
  back() { if (S.view === 'calls') S.call = null; if (S.view === 'people') S.people.file = null; if (S.view === 'car') S.car.data = null; if (S.view === 'fine') S.fine.id = null; show(); },

  call(d) { S.call = Number(d.id); VIEWS.calls(); },
  async step(d) { tell(await post('dispatchRespond', { id: Number(d.id), step: d.step })); poll(); },
  async closeCall(d) { tell(await post('dispatchClose', { id: Number(d.id) })); poll(); },
  async gps(d) { const c = S.calls.find((x) => x.id === Number(d.id)); if (c) tell(await post('waypoint', { x: c.pos.x, y: c.pos.y })); },
  async backup() { tell(await post('backup')); poll(); },
  async plate(d) { S.car = { q: d.plate, data: await post('searchVehicle', { plate: d.plate }) }; show('car'); },

  async findPerson() { S.people.q = value('#q'); if (S.people.q.length < 2) return toast('Entrez au moins deux lettres.'); S.people.list = arr(await post('searchCitizen', { query: S.people.q })); S.people.file = null; return VIEWS.people(); },
  person: (d) => openPerson(d.id),
  points(d) { const points = Number(value('#pts')); const raison = value('#why'); if (!points || !raison) return toast('Indiquez les points et le motif.'); return onPerson('permisModifyPoints', { identifier: who(), type: d.type, points, raison }); },
  async revoke() { const r = await post('permisRevokeLicense', { identifier: who(), raison: value('#why') }); toast(r && r.success ? 'Permis retiré.' : 'Action impossible.'); openPerson(who()); },
  async undo(d) { const r = await post('permisRevokeHistory', { id: Number(d.id) }); toast(r && r.success ? 'Mesure annulée.' : (r && r.message) || 'Action impossible.'); openPerson(who()); },
  async unban(d) { const r = await post('permisRevokeBan', { id: Number(d.id) }); toast(r && r.success ? 'Interdiction levée.' : 'Action impossible.'); openPerson(who()); },
  async wanted(d) { const on = d.on === '1'; if (on && !value('#wantedWhy')) return toast('Indiquez le motif.'); const r = await post('setCitizenWanted', { identifier: who(), wanted: on, reason: value('#wantedWhy') }); toast(r && r.success ? (on ? 'Inscription enregistrée.' : 'Personne retirée du fichier.') : 'Action impossible.'); return openPerson(who()); },
  addRecord() { return onPerson('addCitizenCasier', { identifier: who(), reason: value('#fact') }); },
  delRecord(d) { return onPerson('deleteCitizenCasier', { id: Number(d.id) }); },
  fineHim() { const c = S.people.file.citizen; S.fine = { ...S.fine, id: null, target: { id: c.identifier, name: `${c.firstname || ''} ${c.lastname || ''}`.trim() }, found: null }; show('fine'); },

  async findCar() { S.car.q = value('#q').toUpperCase(); if (!S.car.q) return toast('Entrez une plaque.'); S.car.data = await post('searchVehicle', { plate: S.car.q }); return VIEWS.car(); },
  async scan() { const d = await post('scanVehicle'); if (!d || !d.success) return tell(d); S.car = { q: d.plate, data: d }; return VIEWS.car(); },

  offense(d) { S.fine.id = d.id; VIEWS.fine(); },
  async findTarget() { const q = value('#who'); if (q.length < 2) return toast('Entrez au moins deux lettres.'); S.fine.found = arr(await post('searchCitizen', { query: q })); return VIEWS.fine(); },
  target(d) { S.fine.target = { id: d.id, name: d.name }; S.fine.found = null; VIEWS.fine(); },
  untarget() { S.fine.target = null; VIEWS.fine(); },
  async sendFine() {
    const f = S.fine;
    if (!f.target) return toast('Choisissez le contrevenant.');
    if (!tell(await post('createFine', { target_identifier: f.target.id, offense: f.id, note: value('#note'), amount: value('#amount'), points: value('#pts') }))) return null;
    S.fine = { target: null, id: null, filter: '', found: null };
    return VIEWS.fine();
  },

  room(d) { S.room = d.id; VIEWS.chat(); },
  async say() { const message = value('#say'); if (!message) return; $('#say').value = ''; await post('sendChatMessage', { channel: S.room, message }); talk(); },

  payTicket: () => ticketAnswer('fineTicketPay'),
  keepTicket: () => ticketAnswer('fineTicketLater'),
  closeTicket: () => closeTicket(),
  choose: (d) => closeDialog(d.id === undefined ? null : (/^\d+$/.test(d.id) ? Number(d.id) : d.id)),
};

document.addEventListener('click', (event) => {
  const button = event.target.closest('[data-act]');
  if (!button) return;
  if (button.dataset.sure && !button.classList.contains('sure')) {   // deux clics pour ce qui ne se rattrape pas
    const label = button.textContent;
    button.textContent = button.dataset.sure;
    button.classList.add('sure');
    setTimeout(() => { button.textContent = label; button.classList.remove('sure'); }, 3000);
    return;
  }
  ACTS[button.dataset.act](button.dataset);
});
document.addEventListener('input', (event) => {
  if (event.target.id !== 'filter') return;
  S.fine.filter = event.target.value;
  $('#offenses').innerHTML = offenseList();
});
document.addEventListener('keydown', (event) => {
  if (event.key === 'Enter' && event.target.dataset && event.target.dataset.enter) { ACTS[event.target.dataset.enter]({}); return; }
  if (event.key !== 'Escape') return;
  if (closeDialog(null) || closeTicket()) return;
  if (EMBED) window.parent.postMessage({ phone: 'home' }, '*'); else post('close');
});

// Alertes, avis, petites fenêtres -----------------------------------------------------------

function beep(urgent) {
  try {
    const audio = new AudioContext();
    (urgent ? [0, 0.16, 0.32] : [0, 0.16]).forEach((at, i) => {
      const o = audio.createOscillator(); const g = audio.createGain();
      o.frequency.value = i % 2 ? 660 : 880; g.gain.value = 0.05;
      o.connect(g).connect(audio.destination);
      o.start(audio.currentTime + at); o.stop(audio.currentTime + at + 0.12);
    });
    setTimeout(() => audio.close(), 900);
  } catch (e) { /* pas de son */ }
}

function alertCard({ call, seconds, key }) {
  const card = document.createElement('article');
  card.className = `alert ${call.urgent ? 'urgent' : ''}`;
  card.dataset.id = call.id;
  const car = [call.vehicle, call.color, call.plate].filter(Boolean).join(', ');
  card.innerHTML = `<div class="top">${num(call.number)}<div><b>${esc(call.title)}</b>${call.street ? `<small>${esc(call.street)}</small>` : ''}${call.name ? `<small>${esc(call.name)}</small>` : ''}${call.info ? `<p>${esc(call.info)}</p>` : ''}${car ? `<p>${esc(car)}</p>` : ''}</div></div><div class="go"><kbd>${esc(key)}</kbd>Prendre l'appel</div>`;
  $('#alerts').prepend(card);
  while ($('#alerts').children.length > 3) $('#alerts').lastElementChild.remove();
  setTimeout(() => card.remove(), seconds * 1000);
  beep(call.urgent);
}

let ticket = null;
function openTicket(d) {
  ticket = d;
  $('#ticket').innerHTML = `<div class="sheet"><h2>Avis de contravention</h2><span class="soft">${esc(d.service || 'Service verbalisateur')}, le ${day(d.date)}</span>
    <dl class="facts">${fact('Infraction', esc(d.reason))}${fact('Contrevenant', esc(d.target_name))}${fact('Agent', esc(d.issuer_name))}${fact('Points', Number(d.points_removed) ? `${plural(Number(d.points_removed), 'point')} en moins au paiement` : 'Aucun retrait')}${d.license_revoke ? fact('Permis', '<span class="flag">Rétention du permis</span>') : ''}${d.minor_until ? fact('Minorée', `${money(d.amount_low)} jusqu'au ${day(d.minor_until)}`) : ''}${fact('Forfaitaire', `${money(d.amount)} jusqu'au ${day(d.due_at)}`)}${d.amount_high ? fact('Majorée', `${money(d.amount_high)} ensuite`) : ''}</dl>
    <div class="acts"><button type="button" class="btn main" data-act="payTicket">Payer ${money(d.today ?? d.amount)}</button><button type="button" class="btn" data-act="keepTicket">Payer plus tard</button></div></div>`;
  $('#ticket').classList.remove('hidden');
}
function closeTicket() {
  if (!ticket) return false;
  ticket = null;
  $('#ticket').classList.add('hidden');
  post('fineTicketClose');
  return true;
}
async function ticketAnswer(name) {
  if (!ticket) return;
  const id = ticket.fine_id;
  ticket = null;
  $('#ticket').classList.add('hidden');
  await post(name, { fine_id: id });
}

function openDialog(d) {
  $('#dialog').innerHTML = `<div class="sheet"><h2>${esc(d.title)}</h2>${arr(d.lines).map((l) => `<div class="log"><div>${esc(l.text)}</div>${l.button ? `<button type="button" class="btn main" data-act="choose" data-id="${esc(l.id)}">${esc(l.button)}</button>` : ''}</div>`).join('')}<div class="acts"><button type="button" class="btn" data-act="choose">Fermer</button></div></div>`;
  $('#dialog').classList.remove('hidden');
}
function closeDialog(id) {
  if ($('#dialog').classList.contains('hidden')) return false;
  $('#dialog').classList.add('hidden');
  post('dialog', { id });
  return true;
}

window.addEventListener('message', (event) => {
  const d = event.data || {};
  if (d.action === 'open' && d.player) { drawn = ''; start(d.player); }
  else if (d.action === 'close') $('#tablet').classList.add('hidden');
  else if (d.action === 'status') $('#clock').textContent = d.time || '';
  else if (d.action === 'alert' && d.call) { if ($('#tablet').classList.contains('hidden')) alertCard(d); else { beep(d.call.urgent); poll(); } }   // tablette ouverte : l'appel arrive dans la liste
  else if (d.action === 'taken') {
    const card = document.querySelector(`.alert[data-id="${Number(d.id)}"]`);
    if (card) { card.classList.add('done'); card.querySelector('.go').textContent = 'Vous êtes en route'; }
  } else if (d.action === 'openFineTicket') openTicket(d.data || {});
  else if (d.action === 'dialog') openDialog(d);
});

if (EMBED) {
  post('embedded').then((profile) => {
    if (profile) return start(profile);
    $('#tablet').classList.remove('hidden');
    $('#body').innerHTML = none('Accès refusé', 'Réservé aux services de secours et de sécurité.');
    return null;
  });
}
post('ready');