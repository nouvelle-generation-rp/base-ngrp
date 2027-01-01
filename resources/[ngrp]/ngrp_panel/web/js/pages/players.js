'use strict';

(() => {
  let list = [];
  let filter = 'all';
  let query = '';
  let selected = null;     // { targetId, identifier }
  let info = null;
  let tab = 'fiche';
  let itemsCache = null;
  let jobsCache = null;

  const refOf = (p) => ({ targetId: p.online ? p.id : null, identifier: p.identifier });
  const same = (a, b) => a && b && ((a.targetId && a.targetId === b.targetId) || (!a.targetId && !b.targetId && a.identifier === b.identifier) || (a.identifier && a.identifier === b.identifier));

  function listHtml() {
    const items = list.filter((p) => {
      if (filter === 'staff') return p.staff;
      if (filter === 'duty') return p.staff && p.duty;
      if (filter === 'offline') return !p.online;
      return true;
    });
    if (!items.length) return `<div class="empty">${query.length >= 2 ? 'Aucun résultat.' : 'Personne.'}</div>`;
    return items.map((p) => `
      <button class="list-item ${same(selected, refOf(p)) ? 'active' : ''}" data-ident="${AA.esc(p.identifier)}" data-id="${p.online ? p.id : ''}">
        <span class="pid ${p.online ? '' : 'off'}">${p.online ? p.id : '—'}</span>
        <span class="main-text"><div class="name">${AA.esc(p.name)}</div>
          <div class="sub">${p.online ? AA.esc(p.fivem || '') + ' · ' : 'Hors ligne · '}${AA.esc(p.job || '—')}${p.grade ? ' · ' + AA.esc(p.grade) : ''}</div></span>
        ${p.staff ? AA.groupBadge(p.group) : ''}
        ${p.staff && p.duty ? '<span class="dot on" title="En service"></span>' : ''}
      </button>`).join('');
  }

  async function loadList() {
    const r = await AA.rpc('players.list', { query });
    if (AA.page !== 'players') return;
    if (!r.ok) { AA.toast(AA.err(r.error), 'error'); return; }
    list = r.data.players || [];
    const box = $('#plist');
    if (box) box.innerHTML = listHtml();
    const count = $('#pcount');
    if (count) count.textContent = `${r.data.online} / ${r.data.max} en ligne`;
  }

  // Fiche ----------------------------------------------------------------------
  function bars(i) {
    if (i.health === undefined) return '';
    const hp = Math.max(0, Math.min(100, Math.round(((i.health - 100) / Math.max(1, (i.maxHealth || 200) - 100)) * 100)));
    return `<div class="bars" title="Santé ${hp} % · Gilet ${i.armor || 0}"><div class="meter"><i style="width:${hp}%"></i></div><div class="meter armor"><i style="width:${Math.min(100, i.armor || 0)}%"></i></div></div>`;
  }

  function flagsHtml(i) {
    const flags = AA.config.flags || [];
    if (!flags.length) return '';
    return flags.map((f) => {
      const on = (i.flags || []).includes(f.id);
      if (!AA.can('flags_edit')) return on ? `<span class="flag" style="background:${AA.esc(f.color)}">${AA.esc(f.label)}</span>` : '';
      return `<button class="chip ${on ? 'active' : ''}" style="${on ? `background:${AA.esc(f.color)};border-color:${AA.esc(f.color)}` : ''}" data-act="flag" data-flag="${AA.esc(f.id)}" data-on="${on ? 1 : 0}">${AA.esc(f.label)}</button>`;
    }).join('');
  }

  function group(title, buttons) {
    const html = buttons.filter(Boolean).join('');
    return html ? `<div class="section-title">${title}</div><div class="actions">${html}</div>` : '';
  }

  function btn(act, label, perm, opts = {}) {
    if (perm && !AA.can(perm)) return '';
    if (opts.online && !info.online) return '';
    if (opts.hostile && !info.canTarget) return '';
    return `<button class="btn ${opts.cls || 'ghost'}" data-act="${act}">${label}</button>`;
  }

  function ficheHtml(i) {
    const acc = (i.accounts || []).map((a) => `<dt>${AA.esc(a.label)}</dt><dd>${AA.money(a.money)}</dd>`).join('');
    const ids = (i.identifiers || []).map((id) => `<div class="mono">${AA.esc(id)}</div>`).join('');
    return `
      <div class="grid g2">
        <div class="card">
          <h3>Informations</h3>
          <dl class="kv">
            <dt>Identifiant</dt><dd class="mono">${AA.esc(i.identifier)}</dd>
            <dt>Métier</dt><dd>${AA.esc(i.job || '—')}${i.gradeLabel ? ' · ' + AA.esc(i.gradeLabel) : (i.grade !== undefined ? ' · grade ' + AA.esc(i.grade) : '')}</dd>
            ${i.dateofbirth ? `<dt>Naissance</dt><dd>${AA.esc(i.dateofbirth)}</dd>` : ''}
            ${i.sex ? `<dt>Sexe · taille</dt><dd>${i.sex === 'm' || i.sex === 'M' ? 'Homme' : 'Femme'}${i.height ? ' · ' + AA.esc(i.height) + ' cm' : ''}</dd>` : ''}
            ${i.phone ? `<dt>Téléphone</dt><dd>${AA.esc(i.phone)}</dd>` : ''}
            ${i.online ? `<dt>Ping · bucket</dt><dd>${AA.esc(i.ping)} ms · ${AA.esc(i.bucket)}</dd>` : ''}
            ${i.vehicle ? `<dt>Véhicule</dt><dd>${AA.esc(i.vehicle.plate)}</dd>` : ''}
            ${i.coords ? `<dt>Position</dt><dd class="mono"><a data-act="copyPos" style="cursor:pointer" title="Copier">${i.coords.x.toFixed(1)}, ${i.coords.y.toFixed(1)}, ${i.coords.z.toFixed(1)}</a></dd>` : ''}
            ${i.playtime !== undefined ? `<dt>Temps de jeu</dt><dd>${AA.dur(i.playtime)} · ${AA.esc(i.connections || 0)} connexion(s)</dd>` : ''}
            ${i.firstSeen ? `<dt>Première venue</dt><dd>${AA.date(i.firstSeen)}</dd>` : ''}
            ${!i.online && i.lastSeen ? `<dt>Dernière venue</dt><dd>${typeof i.lastSeen === 'number' ? AA.date(i.lastSeen) : AA.esc(i.lastSeen)}</dd>` : ''}
            <dt>Sanctions</dt><dd>${i.warns} avertissement(s) · ${i.notes} note(s)</dd>
            ${i.ban ? `<dt>Ban</dt><dd><span class="badge bad">Banni ${i.ban.permanent ? 'définitivement' : "jusqu'au " + AA.date(i.ban.expires)}</span> ${AA.esc(i.ban.reason)}</dd>` : ''}
            ${i.jail ? `<dt>Prison</dt><dd><span class="badge warn">${AA.dur(i.jail.remaining)} restantes</span> ${AA.esc(i.jail.reason || '')}</dd>` : ''}
            ${i.ip ? `<dt>IP</dt><dd class="mono">${AA.esc(i.ip)}</dd>` : ''}
          </dl>
          ${ids ? `<div class="section-title">Identifiants</div>${ids}` : ''}
        </div>
        <div class="card">
          <h3>Comptes</h3>
          ${acc ? `<dl class="kv">${acc}</dl>` : '<p class="muted">—</p>'}
          ${(AA.config.flags || []).length ? `<div class="section-title">Étiquettes</div><div class="row">${flagsHtml(i) || '<span class="muted small">Aucune</span>'}</div>` : ''}
        </div>
      </div>
      <div class="card">
        ${!i.canTarget ? '<p class="muted small" style="margin-bottom:.4rem">Rang égal ou supérieur au tien : les actions sur ce joueur sont limitées.</p>' : ''}
        ${group('Téléportation', [
          btn('goto', 'Aller sur lui', 'player_teleport_to', { online: true }),
          btn('bring', 'L\'amener ici', 'player_teleport_here', { online: true, hostile: true }),
          btn('back', 'Le renvoyer', 'player_teleport_here', { online: true, hostile: true }),
          btn('spectate', 'Spectate', 'player_spectate', { online: true }),
        ])}
        ${group('Santé', [
          btn('revive', 'Réanimer', 'player_revive', { online: true, cls: 'soft' }),
          btn('heal', 'Soigner', 'player_heal', { online: true, cls: 'soft' }),
          btn('armor', 'Gilet 100', 'player_armor', { online: true }),
          btn('feed', 'Nourrir', 'player_feed', { online: true }),
          btn(i.frozen ? 'unfreeze' : 'freeze', i.frozen ? 'Dégeler' : 'Geler', 'player_freeze', { online: true, hostile: true }),
          btn('kill', 'Tuer', 'player_kill', { online: true, hostile: true, cls: 'bad-soft' }),
        ])}
        ${group('Joueur', [
          btn('message', 'Message privé', 'player_message', { online: true }),
          btn('clothing', 'Menu vêtements', 'player_clothing', { online: true }),
          btn('ped', 'Changer le ped', 'player_ped_reset', { online: true, hostile: true }),
          btn('unarm', 'Désarmer', 'player_unarm', { online: true, hostile: true }),
          btn('screenshot', 'Capture d\'écran', 'player_screenshot', { online: true, hostile: true }),
          btn('bucket', 'Routing bucket', 'player_routing_bucket', { online: true, hostile: true }),
          btn('troll', 'Troll…', 'player_troll', { online: true, hostile: true }),
          btn('repairVeh', 'Réparer son véhicule', 'vehicle_repair', { online: true }),
        ])}
        ${group('Personnage', [
          btn('money', 'Argent', AA.canAny(['money_give', 'money_remove', 'money_set']) ? null : 'money_give'),
          btn('job', 'Métier', 'job_set', { hostile: true }),
          btn('group', 'Grade staff', 'group_set', { hostile: true }),
          btn('identity', 'Identité', 'player_identity', { hostile: true }),
          btn('giveVeh', 'Donner un véhicule', 'vehicle_give'),
        ])}
        ${group('Modération', [
          btn('warn', 'Avertir', 'player_warn', { hostile: true, cls: 'warn' }),
          btn('kick', 'Expulser', 'player_kick', { online: true, hostile: true, cls: 'warn' }),
          i.ban ? btn('unban', 'Débannir', 'player_unban', { cls: 'ok' }) : btn('ban', 'Bannir', 'player_ban', { hostile: true, cls: 'bad' }),
          i.ban ? btn('delban', 'Supprimer le ban', 'ban_delete', { cls: 'bad' }) : '',
          i.jail ? btn('unjail', 'Sortir de prison', 'player_unjail', { cls: 'ok' }) : (AA.config.jailEnabled ? btn('jail', 'Prison', 'player_jail', { hostile: true, cls: 'bad-soft' }) : ''),
          btn('wipe', 'Wipe', 'player_wipe', { hostile: true, cls: 'bad' }),
        ])}
      </div>`;
  }

  async function renderTab() {
    const box = $('#ptab');
    if (!box || !info) return;
    if (tab === 'fiche') { box.innerHTML = ficheHtml(info); return; }
    box.innerHTML = '<div class="loading">Chargement…</div>';
    if (tab === 'inv') return renderInventory(box);
    if (tab === 'veh') return renderVehicles(box);
    if (tab === 'sanctions') return renderSanctions(box);
    if (tab === 'notes') return renderNotes(box);
  }

  async function renderInventory(box) {
    const r = await AA.rpc('inventory.get', selected);
    if (tab !== 'inv') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    const d = r.data;
    const img = (name) => (AA.config.itemImage || '').replace('%s', encodeURIComponent(name));
    box.innerHTML = `
      <div class="card">
        <h3>Inventaire ${d.online ? '' : '<span class="badge">hors ligne · lecture seule</span>'}<span class="sp"></span>
          ${d.weight !== undefined ? `<span class="muted small">${(d.weight / 1000).toFixed(1)} / ${(d.maxWeight / 1000).toFixed(1)} kg</span>` : ''}</h3>
        <div class="row" style="margin-bottom:.7rem">
          ${d.online && AA.can('inventory_give') ? '<button class="btn sm" data-act="invGive">Donner un objet</button>' : ''}
          ${d.online && AA.can('inventory_open') && info.canTarget ? '<button class="btn sm ghost" data-act="invOpen">Ouvrir en direct</button>' : ''}
          ${d.online && AA.can('inventory_clear') && info.canTarget ? '<button class="btn sm bad-soft" data-act="invClear">Vider</button>' : ''}
          <button class="btn sm ghost" data-act="invRefresh">↻</button>
        </div>
        ${d.items.length ? `<p class="muted small" style="margin-bottom:.5rem">Clique sur un objet pour voir ses détails, modifier sa quantité ou le retirer.</p><div class="inv">${d.items.map((it, idx) => `
          <div class="inv-item click" data-act="invItem" data-idx="${idx}" title="${AA.esc(it.name)}${it.metadata && it.metadata.serial ? ' · n° ' + AA.esc(it.metadata.serial) : ''}">
            <span class="qty">x${AA.esc(it.count)}</span>
            <img src="${AA.esc(img(it.name))}" alt="" onerror="this.style.visibility='hidden'"/>
            <div class="lbl">${AA.esc(it.label)}</div>
          </div>`).join('')}</div>` : '<div class="empty">Inventaire vide.</div>'}
      </div>`;
    box.dataset.items = JSON.stringify(d.items);
    box.dataset.online = d.online ? '1' : '0';
  }

  const META_LABELS = {
    serial: 'Numéro de série', ammo: 'Munitions', durability: 'Durabilité', registered: 'Enregistrée au nom de', components: 'Accessoires',
    label: 'Nom', description: 'Description', type: 'Type', weight: 'Poids', plate: 'Plaque', imageurl: 'Image',
  };

  function metaRows(meta) {
    if (!meta || typeof meta !== 'object') return '';
    return Object.entries(meta).map(([k, v]) => {
      let value = v;
      if (Array.isArray(v)) value = v.length ? v.join(', ') : '—';
      else if (v && typeof v === 'object') value = JSON.stringify(v);
      if (k === 'durability' && typeof v === 'number') value = `${Math.round(v)} %`;
      return `<dt>${AA.esc(META_LABELS[k] || k)}</dt><dd>${AA.esc(value)}</dd>`;
    }).join('');
  }

  /** Fiche d'un objet de l'inventaire : infos + modifier la quantité / retirer */
  async function itemSheet(it) {
    const online = $('#ptab').dataset.online === '1';
    const canRemove = online && AA.can('player_inventory_remove') && info.canTarget;
    const canGive = online && AA.can('inventory_give');
    const img = (AA.config.itemImage || '').replace('%s', encodeURIComponent(it.name));
    const isWeapon = /^WEAPON_/i.test(it.name);
    const html = `<div class="row nowrap" style="align-items:flex-start;gap:1rem">
        <img src="${AA.esc(img)}" alt="" style="width:4.5rem;height:4.5rem;object-fit:contain" onerror="this.style.visibility='hidden'"/>
        <dl class="kv" style="flex:1"><dt>Objet</dt><dd>${AA.esc(it.label)} <span class="mono muted">${AA.esc(it.name)}</span></dd>
          <dt>Quantité</dt><dd>${AA.esc(it.count)}</dd><dt>Emplacement</dt><dd>${AA.esc(it.slot)}</dd>
          ${it.weight ? `<dt>Poids</dt><dd>${(it.weight / 1000).toFixed(2)} kg</dd>` : ''}
          ${metaRows(it.metadata)}</dl></div>
      ${!online ? '<p class="muted small" style="margin-top:.6rem">Joueur hors ligne : lecture seule.</p>' : ''}
      ${online && (canRemove || canGive) ? `<label class="field" style="margin-top:.8rem">Nouvelle quantité${isWeapon ? ' (arme : chaque unité est une arme distincte)' : ''}
        <input type="number" id="itemCount" min="0" value="${AA.esc(it.count)}"/></label>` : ''}`;
    const foot = online && (canRemove || canGive);
    const v = await AA.modal({ title: it.label, html, confirm: foot ? 'Appliquer la quantité' : false, wide: false });
    if (!v || !foot) return;
    const count = Number($('#itemCount') ? $('#itemCount').value : it.count);
    if (!Number.isFinite(count) || count < 0) return AA.toast(AA.err('invalid'), 'error');
    if (count === it.count) return;
    if (count < it.count && !(await AA.confirm('Modifier la quantité', `${it.label} : ${it.count} → ${count} (${it.count - count} retiré(s)) ?`, true))) return;
    const r = await AA.rpc('inventory.setCount', { ...selected, name: it.name, slot: it.slot, count });
    if (!r.ok) return AA.toast(AA.err(r.error), 'error');
    AA.notify({ type: 'success', title: 'Inventaire modifié', message: info.name, fields: [{ label: 'Objet', value: it.label }, { label: 'Quantité', value: `${it.count} → ${count}` }] });
    renderTab();
  }

  async function renderVehicles(box) {
    await AA.loadVehicles();
    const r = await AA.rpc('vehicles.ofPlayer', selected);
    if (tab !== 'veh') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    box.innerHTML = AA.vehicleTable(r.data, { owner: false });
  }

  async function renderSanctions(box) {
    const r = await AA.rpc('sanctions.history', selected);
    if (tab !== 'sanctions') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    const labels = { warn: ['Avertissement', 'warn'], ban: ['Ban', 'bad'], kick: ['Expulsion', 'warn'], jail: ['Prison', 'warn'], unjail: ['Sortie de prison', 'ok'] };
    box.innerHTML = r.data.length ? `<div class="timeline">${r.data.map((s) => {
      const [label, cls] = labels[s.kind] || [s.kind, ''];
      let extra = '';
      if (s.kind === 'ban') extra = `<span class="badge ${s.active && s.status === 'actif' ? 'bad' : ''}">${AA.esc(s.status)}</span> ${s.permanent ? 'définitif' : (s.expires ? "jusqu'au " + AA.date(s.expires) : '')}`;
      if (s.kind === 'jail' && s.minutes) extra = `${AA.esc(s.minutes)} min`;
      const actions = [];
      if (s.kind === 'warn' && AA.can('warn_remove')) actions.push(`<button class="btn sm ghost" data-act="warnRemove" data-id="${s.id}">Retirer</button>`);
      if (s.kind === 'ban' && s.active && s.status === 'actif' && AA.can('player_unban')) actions.push(`<button class="btn sm ok" data-act="unbanId" data-id="${s.id}">Débannir</button>`);
      if (s.kind === 'ban' && AA.can('ban_delete')) actions.push(`<button class="btn sm bad" data-act="delbanId" data-id="${s.id}">Supprimer</button>`);
      return `<div class="tl"><div><span class="badge ${cls}">${label}</span></div>
        <div class="body"><p>${AA.esc(s.reason || '—')}</p><div class="muted small">${AA.date(s.ts)} · par ${AA.esc(s.staff || '—')} ${extra}</div></div>
        <div class="row">${actions.join('')}</div></div>`;
    }).join('')}</div>` : '<div class="empty">Aucune sanction.</div>';
  }

  async function renderNotes(box) {
    const r = await AA.rpc('notes.list', selected);
    if (tab !== 'notes') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    box.innerHTML = `
      ${AA.can('notes_add') ? `<div class="card"><div class="composer" style="margin:0"><input type="text" id="noteInput" maxlength="1000" placeholder="Nouvelle note (visible par le staff uniquement)"/><button class="btn" data-act="noteAdd">Ajouter</button></div></div>` : ''}
      <div class="timeline" style="margin-top:.8rem">${r.data.length ? r.data.map((n) => `
        <div class="tl"><div class="body"><p>${AA.esc(n.note)}</p><div class="muted small">${AA.date(n.ts)} · ${AA.esc(n.staff_name || '—')}</div></div>
        ${AA.can('notes_delete') ? `<button class="btn sm ghost" data-act="noteDel" data-id="${n.id}">Supprimer</button>` : ''}</div>`).join('') : '<div class="empty">Aucune note.</div>'}</div>`;
    const input = $('#noteInput');
    if (input) input.addEventListener('keydown', (e) => { if (e.key === 'Enter') $('[data-act="noteAdd"]').click(); });
  }

  async function select(ref) {
    selected = ref;
    const box = $('#pdetail');
    if (!box) return;
    $$('#plist .list-item').forEach((el) => el.classList.toggle('active', (ref.targetId && String(ref.targetId) === el.dataset.id) || el.dataset.ident === ref.identifier));
    box.innerHTML = '<div class="loading">Chargement…</div>';
    const r = await AA.rpc('players.info', ref);
    if (AA.page !== 'players' || selected !== ref) return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    info = r.data;
    selected = { targetId: info.online ? info.id : null, identifier: info.identifier };
    const tabs = [['fiche', 'Fiche'], ['inv', 'Inventaire', 'player_inventory_view'], ['veh', 'Véhicules', 'player_vehicles_view'], ['sanctions', 'Sanctions', 'player_warn_history'], ['notes', `Notes${info.notes ? ' (' + info.notes + ')' : ''}`, 'notes_view']]
      .filter((t) => !t[2] || AA.can(t[2]));
    if (!tabs.some((t) => t[0] === tab)) tab = 'fiche';
    box.innerHTML = `
      <div class="phead">
        <div>
          <h2>${AA.esc(info.name)}</h2>
          <div class="row">
            ${info.online ? `<span class="pid">${info.id}</span><span class="badge on">En ligne</span>` : '<span class="badge off">Hors ligne</span>'}
            ${AA.groupBadge(info.group)}
            ${info.duty ? '<span class="badge ok">En service</span>' : ''}
            ${info.dead ? '<span class="badge bad">À terre</span>' : ''}
            ${info.frozen ? '<span class="badge accent">Gelé</span>' : ''}
            ${info.online ? `<span class="muted small">${AA.esc(info.fivem || '')} · connecté depuis ${AA.dur(info.session)}</span>` : ''}
          </div>
          ${bars(info)}
        </div>
        <button class="icon-btn" data-act="refresh" title="Actualiser">↻</button>
      </div>
      <div class="tabs">${tabs.map((t) => `<button class="tab ${t[0] === tab ? 'active' : ''}" data-tab="${t[0]}">${t[1]}</button>`).join('')}</div>
      <div id="ptab"></div>`;
    $$('.tab', box).forEach((t) => { t.onclick = () => { tab = t.dataset.tab; $$('.tab', box).forEach((x) => x.classList.toggle('active', x === t)); renderTab(); }; });
    renderTab();
  }

  const reload = () => select({ ...selected });

  // Actions ---------------------------------------------------------------------
  const act = (name, extra, okMsg, refresh = true) => AA.run(name, { ...selected, ...(extra || {}) }, okMsg).then((r) => { if (r.ok && refresh) setTimeout(reload, 400); return r; });

  async function moneyFlow() {
    const modes = [];
    if (AA.can('money_give')) modes.push({ value: 'give', label: 'Donner' });
    if (AA.can('money_remove') && info.canTarget) modes.push({ value: 'remove', label: 'Retirer' });
    if (AA.can('money_set') && info.canTarget) modes.push({ value: 'set', label: 'Fixer le solde à' });
    if (!modes.length) return AA.toast(AA.err('no_permission'), 'error');
    const v = await AA.modal({
      title: `Argent · ${info.name}`,
      fields: [
        { name: 'mode', label: 'Action', type: 'select', options: modes },
        { name: 'account', label: 'Compte', type: 'select', options: (AA.config.accounts || []).map((a) => ({ value: a.name, label: a.label })) },
        { name: 'amount', label: `Montant (max ${AA.short(AA.config.moneyMax)})`, type: 'number', min: 0, required: true },
      ],
    });
    if (v) act('money.change', v, 'Compte mis à jour.');
  }

  async function jobFlow() {
    if (!jobsCache) {
      const r = await AA.rpc('jobs.list');
      if (!r.ok) return AA.toast(AA.err(r.error), 'error');
      jobsCache = r.data;
    }
    const opts = jobsCache.map((j) => ({ value: j.name, label: j.label }));
    const html = '<label class="field">Grade<select id="f_grade_sel"></select></label>';
    const promise = AA.modal({ title: `Métier · ${info.name}`, fields: [{ name: 'job', label: 'Métier', type: 'select', options: opts, value: info.jobName }], html: '' });
    const body = $('#modalBody');
    body.insertAdjacentHTML('beforeend', html);
    const jobSel = $('#f_job');
    const gradeSel = $('#f_grade_sel');
    const fillGrades = () => {
      const j = jobsCache.find((x) => x.name === jobSel.value);
      gradeSel.innerHTML = (j ? j.grades : []).map((g) => `<option value="${g.grade}" ${jobSel.value === info.jobName && Number(g.grade) === Number(info.grade) ? 'selected' : ''}>${AA.esc(g.label)} (${g.grade})</option>`).join('');
    };
    jobSel.onchange = fillGrades;
    fillGrades();
    const okBtn = $('#modalFoot .btn:last-child');
    let grade = null;
    okBtn.addEventListener('click', () => { grade = gradeSel.value; }, { capture: true });
    const v = await promise;
    if (v) act('job.set', { job: v.job, grade: Number(grade) }, 'Métier modifié.');
  }

  async function banFlow() {
    const presets = AA.config.banPresets || [];
    const v = await AA.modal({
      title: `Bannir ${info.name}`,
      danger: true,
      warning: info.online ? 'Le joueur sera expulsé immédiatement.' : 'Joueur hors ligne : le ban s\'appliquera à sa prochaine connexion.',
      fields: [
        { name: 'reason', label: 'Raison', type: 'datalist', options: AA.config.banReasons || [], required: true, max: 500 },
        { name: 'preset', label: 'Durée', type: 'select', value: '86400', options: [...presets.map((p) => ({ value: String(p.seconds), label: p.label })), { value: 'custom', label: 'Autre durée…' }] },
        { name: 'custom', label: 'Autre durée (ex. 2h, 3j, 1j12h)', placeholder: 'si « Autre durée »' },
      ],
      confirm: 'Bannir',
    });
    if (!v) return;
    const payload = { reason: v.reason };
    if (v.preset === 'custom') payload.duration = v.custom; else payload.seconds = Number(v.preset);
    const preset = presets.find((p) => String(p.seconds) === v.preset);
    const r = await act('ban.add', payload);
    if (r.ok) AA.notify({ type: 'sanction', title: 'Ban appliqué', message: info.name, fields: [{ label: 'Durée', value: preset ? preset.label : v.custom }, { label: 'Motif', value: v.reason }, { label: 'Ban n°', value: r.data && r.data.id }] });
  }

  async function wipeFlow() {
    AA.wipeFlow({ ...selected }, info.name, info.online).then((ok) => { if (ok) { selected = null; info = null; loadList(); $('#pdetail').innerHTML = '<div class="empty">Personnage wipe.</div>'; } });
  }

  const handlers = {
    refresh: reload,
    goto: () => act('player.goto', null, null, false),
    bring: () => act('player.bring', null, 'Joueur amené.', false),
    back: () => act('player.back', null, 'Joueur renvoyé.', false),
    spectate: () => AA.runClient('spectate', { targetId: selected.targetId }),
    revive: () => act('player.revive', null, 'Joueur réanimé.'),
    heal: () => act('player.heal', null, 'Joueur soigné.'),
    armor: () => act('player.armor', { value: 100 }, 'Gilet donné.'),
    feed: () => act('player.feed', null, 'Faim et soif remplies.', false),
    freeze: () => act('player.freeze', { state: true }, 'Joueur gelé.'),
    unfreeze: () => act('player.freeze', { state: false }, 'Joueur dégelé.'),
    kill: async () => { if (await AA.confirm('Tuer', `Tuer ${info.name} ?`, true)) act('player.kill', null, 'Fait.'); },
    message: async () => { const v = await AA.modal({ title: `Message à ${info.name}`, fields: [{ name: 'message', label: 'Message', type: 'textarea', required: true, max: 500 }], confirm: 'Envoyer' }); if (v) act('player.message', v, 'Message envoyé.', false); },
    clothing: () => act('player.clothing', null, 'Menu vêtements ouvert chez le joueur.', false),
    ped: async () => {
      const v = await AA.modal({ title: 'Changer le ped', fields: [
        { name: 'gender', label: 'Ped', type: 'select', options: [{ value: 'male', label: 'Freemode homme (réinitialise le ped bugué)' }, { value: 'female', label: 'Freemode femme' }, { value: 'custom', label: 'Autre modèle (temporaire)' }] },
        { name: 'model', label: 'Modèle (si « autre »)', placeholder: 'a_m_y_business_01' },
      ] });
      if (v) act('player.ped', v.gender === 'custom' ? { model: v.model } : { gender: v.gender }, 'Ped appliqué.', false);
    },
    unarm: () => act('player.unarm', null, 'Joueur désarmé.', false),
    screenshot: () => act('player.screenshot', null, 'Capture demandée…', false),
    bucket: async () => { const v = await AA.modal({ title: 'Routing bucket', fields: [{ name: 'bucket', label: 'Bucket (0 = monde normal)', type: 'number', value: info.bucket || 0, min: 0 }] }); if (v) act('player.bucket', v, 'Bucket changé.'); },
    troll: async () => {
      const v = await AA.modal({ title: 'Troll', fields: [{ name: 'kind', label: 'Action', type: 'select', options: [{ value: 'slap', label: 'Gifle' }, { value: 'ragdoll', label: 'Ragdoll' }, { value: 'fire', label: 'Mettre le feu' }, { value: 'explode', label: 'Explosion' }] }] });
      if (v) act('player.troll', v, 'Fait.', false);
    },
    repairVeh: () => act('vehicle.repairTarget', null, 'Véhicule réparé.', false),
    money: moneyFlow,
    job: jobFlow,
    group: async () => {
      const opts = [{ value: 'user', label: 'Aucun (pas staff)' }, ...(AA.config.groups || []).filter((g) => !g.fixed && (AA.state.owner || g.level < AA.state.level)).map((g) => ({ value: g.name, label: `${g.label} (niveau ${g.level})` }))];
      const v = await AA.modal({ title: `Grade staff de ${info.name}`, html: '<p class="muted small" style="margin-bottom:.5rem">Le grade suit le joueur sur tous ses personnages.</p>', fields: [{ name: 'group', label: 'Grade', type: 'select', options: opts, value: info.group === 'owner' ? 'user' : info.group }] });
      if (v) act('group.set', v, 'Groupe modifié.');
    },
    identity: async () => {
      const v = await AA.modal({ title: 'Identité', fields: [
        { name: 'firstname', label: 'Prénom', value: info.firstname || '', required: true, max: 16 },
        { name: 'lastname', label: 'Nom', value: info.lastname || '', required: true, max: 16 },
        { name: 'dateofbirth', label: 'Date de naissance', value: info.dateofbirth || '', max: 10 },
      ] });
      if (v) act('player.identity', v, 'Identité modifiée.').then(() => loadList());
    },
    giveVeh: () => AA.giveVehicleTo('', { ...selected, name: info.name }),
    warn: async () => { const v = await AA.modal({ title: `Avertir ${info.name}`, fields: [{ name: 'reason', label: 'Raison', type: 'datalist', options: AA.config.banReasons || [], required: true, max: 500 }], confirm: 'Avertir' }); if (v) act('warn.add', v).then((r) => { if (r.ok) AA.notify({ type: 'sanction', title: 'Avertissement envoyé', message: info.name, fields: [{ label: 'Motif', value: v.reason }, { label: 'Avertissements', value: `${r.data.count}${r.data.banned ? ' · ban automatique appliqué' : ''}` }] }); }); },
    kick: async () => { const v = await AA.modal({ title: `Expulser ${info.name}`, fields: [{ name: 'reason', label: 'Motif (obligatoire)', type: 'datalist', options: AA.config.banReasons || [], required: true, max: 256 }], confirm: 'Expulser', danger: true }); if (v) act('kick', v).then((r) => { if (r.ok) AA.notify({ type: 'sanction', title: 'Joueur expulsé', message: info.name, fields: [{ label: 'Motif', value: v.reason || 'Expulsé par le staff' }] }); }); },
    ban: banFlow,
    unban: async () => { if (await AA.confirm('Débannir', `Lever le ban n°${info.ban.id} de ${info.name} ?`)) AA.run('ban.remove', { banId: info.ban.id }, 'Ban levé.').then(reload); },
    unbanId: async (el) => { if (await AA.confirm('Débannir', `Lever le ban n°${el.dataset.id} ?`)) AA.run('ban.remove', { banId: Number(el.dataset.id) }, 'Ban levé.').then(reload); },
    delban: async () => { if (await AA.confirm('Supprimer le ban', `Effacer définitivement le ban n°${info.ban.id} de ${info.name} ? Il disparaît de l'historique.`, true)) AA.run('ban.delete', { banId: info.ban.id }, 'Ban supprimé.').then(reload); },
    delbanId: async (el) => { if (await AA.confirm('Supprimer le ban', `Effacer définitivement le ban n°${el.dataset.id} ? Il disparaît de l'historique.`, true)) AA.run('ban.delete', { banId: Number(el.dataset.id) }, 'Ban supprimé.').then(() => renderTab()); },
    jail: async () => {
      const v = await AA.modal({ title: `Prison · ${info.name}`, fields: [
        { name: 'minutes', label: `Durée en minutes (max ${AA.config.jailMax})`, type: 'number', value: 30, min: 1, required: true },
        { name: 'reason', label: 'Raison', type: 'datalist', options: AA.config.banReasons || [], required: true, max: 300 },
      ], confirm: 'Mettre en prison' });
      if (v) act('jail.add', v).then((r) => { if (r.ok) AA.notify({ type: 'sanction', title: 'Joueur en prison', message: info.name, fields: [{ label: 'Durée', value: `${v.minutes} min` }, { label: 'Motif', value: v.reason }] }); });
    },
    unjail: () => act('jail.remove', null, 'Joueur sorti de prison.'),
    wipe: wipeFlow,
    flag: (el) => AA.run('flags.set', { ...selected, flag: el.dataset.flag, enabled: el.dataset.on !== '1' }).then((r) => { if (r.ok) { info.flags = r.data; renderTab(); } }),
    copyPos: () => { const c = info.coords; AA.client('copy', { text: `vector4(${c.x.toFixed(2)}, ${c.y.toFixed(2)}, ${c.z.toFixed(2)}, ${(c.w || 0).toFixed(2)})` }); AA.toast('Position copiée.', 'success'); },
    invRefresh: () => renderTab(),
    invOpen: () => act('inventory.open', null, null, false).then((r) => { if (r.ok) AA.post('close'); }),
    invClear: async () => { if (await AA.confirm('Vider l\'inventaire', `Supprimer TOUT l'inventaire de ${info.name} ?`, true)) act('inventory.clear', null, 'Inventaire vidé.', false).then(() => renderTab()); },
    invItem: (el) => {
      const items = JSON.parse($('#ptab').dataset.items || '[]');
      const it = items[Number(el.dataset.idx)];
      if (it) itemSheet(it);
    },
    invRemove: async (el) => {
      const items = JSON.parse($('#ptab').dataset.items || '[]');
      const it = items[Number(el.dataset.idx)];
      if (!it) return;
      const v = await AA.modal({ title: `Retirer · ${it.label}`, fields: [{ name: 'count', label: `Quantité (max ${it.count})`, type: 'number', value: it.count, min: 1, max: it.count, required: true }], confirm: 'Retirer', danger: true });
      if (v) act('inventory.remove', { name: it.name, count: v.count, slot: it.slot }, 'Objet retiré.', false).then(() => renderTab());
    },
    invGive: async () => {
      if (!itemsCache) {
        const r = await AA.rpc('inventory.items');
        if (!r.ok) return AA.toast(AA.err(r.error), 'error');
        itemsCache = r.data;
      }
      if (!itemsCache.length) return AA.toast('Aucun objet chargé depuis ox_inventory.', 'error');
      const v = await AA.modal({ title: `Donner un objet · ${info.name}`, wide: true, fields: [
        { name: 'name', label: 'Objet', type: 'pick', required: true, placeholder: 'Nom ou code, ex. pain, eau, weapon_pistol', options: itemsCache.map((i) => ({ value: i.name, label: i.label || i.name })) },
        { name: 'count', label: 'Quantité', type: 'number', value: 1, min: 1, required: true },
      ], confirm: 'Donner' });
      if (!v) return;
      act('inventory.give', { name: v.name, count: v.count }, 'Objet donné.', false).then(() => renderTab());
    },
    warnRemove: async (el) => { if (await AA.confirm('Retirer l\'avertissement', 'Supprimer cet avertissement ?')) AA.run('warn.remove', { id: Number(el.dataset.id) }, 'Avertissement retiré.').then(() => renderTab()); },
    noteAdd: async () => { const input = $('#noteInput'); const note = input && input.value.trim(); if (!note) return; const r = await AA.run('notes.add', { ...selected, note }, 'Note ajoutée.'); if (r.ok) renderTab(); },
    noteDel: async (el) => { if (await AA.confirm('Supprimer la note', 'Supprimer cette note ?')) AA.run('notes.remove', { id: Number(el.dataset.id) }, 'Note supprimée.').then(() => renderTab()); },
  };

  AA.addPage({
    id: 'players',
    label: 'Joueurs',
    icon: 'users',
    perms: ['player_list'],
    fill: true,
    async render(view, params) {
      view.innerHTML = `
        <div class="split">
          <div class="card">
            <div class="row nowrap"><input type="search" id="psearch" placeholder="ID, nom, identifiant, métier… (2 lettres : hors ligne aussi)" value="${AA.esc(query)}"/></div>
            <div class="chips">
              ${[['all', 'Tous'], ['staff', 'Staff'], ['duty', 'En service'], ['offline', 'Hors ligne']].map(([k, l]) => `<button class="chip ${filter === k ? 'active' : ''}" data-filter="${k}">${l}</button>`).join('')}
              <span class="muted small grow" id="pcount" style="text-align:right"></span>
            </div>
            <div class="list" id="plist"><div class="loading">Chargement…</div></div>
          </div>
          <div class="card detail" id="pdetail"><div class="empty">Choisis un joueur dans la liste.</div></div>
        </div>`;
      const search = $('#psearch');
      search.addEventListener('input', AA.debounce(() => { query = search.value.trim(); loadList(); }, 300));
      $$('[data-filter]', view).forEach((c) => { c.onclick = () => { filter = c.dataset.filter; $$('[data-filter]', view).forEach((x) => x.classList.toggle('active', x === c)); $('#plist').innerHTML = listHtml(); }; });
      $('#plist').addEventListener('click', (e) => {
        const item = e.target.closest('.list-item');
        if (!item) return;
        tab = 'fiche';
        select({ targetId: item.dataset.id ? Number(item.dataset.id) : null, identifier: item.dataset.ident });
      });
      AA.bind($('#pdetail'), handlers);
      AA.bind($('#pdetail'), AA.vehicleHandlers(() => renderTab()));
      await loadList();
      if (params.targetId || params.identifier) {
        tab = params.tab || 'fiche';
        select({ targetId: params.targetId || null, identifier: params.identifier || null });
      } else if (selected) {
        select({ ...selected });
      }
      if (view.isConnected) AA.every(() => { if (!query) loadList(); }, 10000);
    },
  });
})();
