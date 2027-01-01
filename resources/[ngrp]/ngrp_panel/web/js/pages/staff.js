'use strict';

(() => {
  let tab = null;
  let chat = [];
  let selectedGrade = null;
  let permFilter = '';
  let gdView = 'perms';
  let outfitCache = {};

  function chatLine(m) {
    return `<div class="msg ${m.id === AA.myId ? 'me' : ''}"><div class="who"><span style="color:${AA.esc(m.color)}">${AA.esc(m.group)}</span> · ${AA.esc(m.name)} · ${AA.time(m.ts)}</div><p>${AA.esc(m.message)}</p></div>`;
  }

  const gradeOptions = (withUser) => [
    ...(withUser ? [{ value: 'user', label: 'Aucun (retirer du staff)' }] : []),
    ...(AA.config.groups || []).filter((g) => !g.fixed && (AA.state.owner || g.level < AA.state.level)).map((g) => ({ value: g.name, label: `${g.label} (niveau ${g.level})` })),
  ];

  // En ligne -----------------------------------------------------------------------
  async function renderOnline(box) {
    const r = await AA.rpc('staff.online');
    if (tab !== 'online') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    box.innerHTML = r.data.length ? `<div class="card"><table class="table"><thead><tr><th>ID</th><th>Nom</th><th>Grade</th><th>Service</th><th></th></tr></thead><tbody>${r.data.map((s) => `
      <tr><td><span class="pid">${s.id}</span></td><td><b>${AA.esc(s.name)}</b><div class="muted small">${AA.esc(s.fivem || '')}</div></td><td>${AA.groupBadge(s.group)}</td>
      <td>${s.duty ? `<span class="badge ok">En service · ${AA.dur(s.dutyFor)}</span>` : '<span class="badge">Hors service</span>'}</td>
      <td>${AA.can('player_teleport_to') && s.id !== AA.myId ? `<button class="btn sm ghost" data-act="goto" data-id="${s.id}">Aller sur lui</button>` : ''}</td></tr>`).join('')}</tbody></table></div>` : '<div class="empty">Personne.</div>';
  }

  // Équipe -------------------------------------------------------------------------
  async function renderTeam(box) {
    const r = await AA.rpc('staff.all');
    if (tab !== 'team') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    const canSet = AA.can('group_set');
    box.innerHTML = `<div class="card">
      <h3>Membres du staff <span class="sp"></span>${canSet ? '<button class="btn sm" data-act="memberAdd">Ajouter un membre</button>' : ''}</h3>
      <p class="muted small" style="margin-bottom:.6rem">Le grade est attaché au joueur (sa license) : il le garde sur tous ses personnages.</p>
      ${r.data.length ? `<table class="table"><thead><tr><th>Nom</th><th>Grade</th><th>Service 7 j</th><th>Service 30 j</th><th>Vu</th><th></th></tr></thead><tbody>${r.data.map((s) => `
        <tr><td><b>${AA.esc(s.name)}</b> ${s.online ? `<span class="pid">${s.id}</span>` : ''}${s.duty ? ' <span class="dot on" title="En service"></span>' : ''}
          <div class="mono muted">${AA.esc(s.license)}</div>${s.origin === 'esx' ? `<div class="muted small">via le groupe ESX${s.handlingClosed ? ' · Handling fermé : « Changer » puis « Valider » pour l\'ouvrir' : ''}</div>` : ''}</td>
        <td><span class="badge" style="background:${AA.esc(s.color)}22;color:${AA.esc(s.color)}">${AA.esc(s.gradeLabel)}</span></td>
        <td>${AA.dur(s.week)}</td><td>${AA.dur(s.month)}</td>
        <td>${s.online ? '<span class="badge on">En ligne</span>' : AA.date(s.lastSeen)}</td>
        <td>${canSet ? `<div class="row nowrap"><button class="btn sm ghost" data-act="memberGrade" data-license="${AA.esc(s.license)}" data-name="${AA.esc(s.name)}" data-grade="${AA.esc(s.grade)}" data-ident="${AA.esc(s.identifier || '')}">Changer</button>
          <button class="btn sm bad-soft" data-act="memberRemove" data-license="${AA.esc(s.license)}" data-name="${AA.esc(s.name)}" data-ident="${AA.esc(s.identifier || '')}">Retirer</button></div>` : ''}</td></tr>`).join('')}</tbody></table>` : '<div class="empty">Aucun membre pour l\'instant.</div>'}
    </div>`;
  }

  // Grades -------------------------------------------------------------------------
  let gradeList = [];
  const collapsedCats = new Set();

  function outfitChips(o) {
    if (!o || (!o.m && !o.f)) return '';
    return `<span class="ochips" title="Tenue staff définie">${o.m ? '<span class="ochip">H</span>' : ''}${o.f ? '<span class="ochip">F</span>' : ''}</span>`;
  }

  function gradeListHtml() {
    return gradeList.map((g) => `
      <button class="grade-item ${g.name === selectedGrade ? 'active' : ''}" data-grade="${AA.esc(g.name)}">
        <span class="sw-color" style="background:${AA.esc(g.color)}"></span>
        <span class="main-text"><div class="name" style="font-weight:700">${AA.esc(g.label)}</div><div class="muted small">${g.fixed ? 'tous les droits' : `${g.members} membre${g.members > 1 ? 's' : ''}`}${outfitChips(g.outfit)}</div></span>
        <span class="pill" title="${g.fixed ? 'Au-dessus de tous les grades' : 'Niveau hiérarchique'}">${g.fixed ? '★' : g.level}</span>
      </button>`).join('') || '<div class="empty">Aucun grade.</div>';
  }

  async function renderGrades(box) {
    const r = await AA.rpc('groups.list');
    if (tab !== 'grades') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    gradeList = r.data;
    if (!gradeList.some((g) => g.name === selectedGrade)) selectedGrade = gradeList[0] ? gradeList[0].name : null;
    const owner = (AA.config.groups || []).find((g) => g.fixed);
    box.innerHTML = `<div class="grades">
      <div class="card">
        <h3>Grades <span class="sp"></span>${AA.can('staff_manage') ? '<button class="btn sm" data-act="gradeCreate">+ Créer</button>' : ''}</h3>
        <div class="list" id="glist">${gradeListHtml()}</div>
        <p class="muted small" style="margin-top:.6rem">Le chiffre = niveau hiérarchique : on n'agit que sur les niveaux plus bas. ${AA.esc(owner ? owner.label : 'Owner')} : au-dessus de tout, tous les droits.</p>
      </div>
      <div class="card detail" id="gdetail"><div class="empty">Choisis un grade.</div></div>
    </div>`;
    $('#glist').addEventListener('click', (e) => {
      const it = e.target.closest('[data-grade]');
      if (!it || it.dataset.grade === selectedGrade) return;
      selectedGrade = it.dataset.grade;
      $$('#glist .grade-item').forEach((x) => x.classList.toggle('active', x === it));
      renderGradeDetail();
    });
    if (selectedGrade) renderGradeDetail();
  }

  function pillClass(on, total) {
    if (on === total) return 'pill full';
    if (on === 0) return 'pill none';
    return 'pill';
  }

  /** Recompte (catégories + total) après un changement fait sur place */
  function refreshCounts() {
    const box = $('#gdetail');
    if (!box) return;
    let on = 0;
    let total = 0;
    $$('.perm-cat', box).forEach((cat) => {
      const sw = $$('.switch', cat);
      const n = sw.filter((s) => s.classList.contains('on')).length;
      const pill = $('.perm-cat-head .pill', cat);
      pill.textContent = `${n}/${sw.length}`;
      pill.className = pillClass(n, sw.length);
    });
    $$('.switch', box).forEach((s) => { total += 1; if (s.classList.contains('on')) on += 1; });
    const all = Number(box.dataset.total) || total;
    if (!permFilter) box.dataset.on = on;
    const shown = permFilter ? Number(box.dataset.on) : on;
    const p = $('.gd-progress', box);
    if (p) {
      $('b', p).textContent = shown;
      $('.meter i', p).style.width = `${Math.round((shown / all) * 100)}%`;
    }
  }

  // Tenue staff du grade ---------------------------------------------------------------
  const SEX_LABEL = { m: 'homme', f: 'femme' };
  const SLOTS = [
    { kind: 'c', id: 11, label: 'Haut (veste)' },
    { kind: 'c', id: 8, label: 'Sous-haut (t-shirt)' },
    { kind: 'c', id: 3, label: 'Bras / gants' },
    { kind: 'c', id: 4, label: 'Pantalon' },
    { kind: 'c', id: 6, label: 'Chaussures' },
    { kind: 'c', id: 9, label: 'Gilet' },
    { kind: 'c', id: 10, label: 'Badge / logo' },
    { kind: 'c', id: 7, label: 'Accessoire (cou)' },
    { kind: 'c', id: 5, label: 'Sac' },
    { kind: 'c', id: 1, label: 'Masque' },
    { kind: 'p', id: 0, label: 'Chapeau / casque' },
    { kind: 'p', id: 1, label: 'Lunettes' },
    { kind: 'p', id: 2, label: 'Oreilles' },
    { kind: 'p', id: 6, label: 'Montre' },
    { kind: 'p', id: 7, label: 'Bracelet' },
  ];
  const canPerms = () => AA.can('staff_manage');

  function viewSwitch(g) {
    if (!g || g.fixed || !canPerms()) return '';
    return `<div class="seg view-seg"><button class="${gdView === 'perms' ? 'on' : ''}" data-act="gdView" data-v="perms">Permissions</button><button class="${gdView === 'outfit' ? 'on' : ''}" data-act="gdView" data-v="outfit">Tenue staff</button></div>`;
  }

  function renderGradeDetail(keepScroll) {
    const g = gradeList.find((x) => x.name === selectedGrade);
    if (g && (g.fixed || !canPerms() || gdView === 'outfit')) return renderOutfit(keepScroll);
    return renderPerms(keepScroll);
  }

  function pieceList(data) {
    const rows = [];
    SLOTS.forEach((s) => {
      const x = (s.kind === 'p' ? data.props : data.components).find((p) => p.id === s.id);
      if (x) rows.push(`<dt>${AA.esc(s.label)}</dt><dd>${x.d < 0 ? 'retiré' : `${x.d} <span class="muted">· texture ${x.t}</span>`}</dd>`);
    });
    return `<dl class="oc-pieces">${rows.join('')}</dl>`;
  }

  function outfitCard(sex, o, canEdit, mySex) {
    const n = o ? o.data.components.length + o.data.props.length : 0;
    const same = mySex === sex;
    const why = !mySex ? 'Ton personnage n\'est pas un personnage homme / femme standard.' : `Ton personnage est ${mySex === 'f' ? 'une femme' : 'un homme'} : copie et essai seulement sur la tenue ${SEX_LABEL[mySex]}.`;
    const lock = same ? '' : `disabled title="${AA.esc(why)}"`;
    return `<div class="outfit-card ${o ? 'set' : ''}">
      <div class="oc-head"><b>Tenue ${SEX_LABEL[sex]}</b>${o ? `<span class="badge ok">${n} pièce${n > 1 ? 's' : ''}</span>` : '<span class="badge">Aucune</span>'}</div>
      ${o ? `<div class="muted small">Modifiée${o.by ? ` par ${AA.esc(o.by)}` : ''}${o.at ? ` · ${AA.date(o.at)}` : ''}</div>${pieceList(o.data)}`
        : `<p class="muted small oc-empty">Pas de tenue : les membres ${sex === 'f' ? 'femmes' : 'hommes'} de ce grade gardent leurs vêtements.</p>`}
      <div class="actions">
        ${canEdit ? `<button class="btn sm" data-act="ofCopy" data-sex="${sex}" ${lock}>Copier ma tenue actuelle</button>
          <button class="btn sm ghost" data-act="ofEdit" data-sex="${sex}">${o ? 'Modifier pièce par pièce' : 'Créer pièce par pièce'}</button>` : ''}
        ${o ? `<button class="btn sm soft" data-act="ofTry" data-sex="${sex}" ${lock}>Essayer sur moi</button>` : ''}
        ${o && canEdit ? `<button class="btn sm bad-soft" data-act="ofDelete" data-sex="${sex}">Supprimer</button>` : ''}
      </div>
    </div>`;
  }

  async function renderOutfit(keepScroll) {
    const box = $('#gdetail');
    if (!box || !selectedGrade) return;
    const name = selectedGrade;
    const scroll = keepScroll ? box.scrollTop : 0;
    if (!keepScroll) box.innerHTML = '<div class="loading">Chargement…</div>';
    const [r, me] = await Promise.all([AA.rpc('outfit.get', { group: name }), AA.client('outfitState')]);
    if (tab !== 'grades' || selectedGrade !== name) return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    const d = r.data;
    const info = gradeList.find((g) => g.name === name) || {};
    const mySex = me && me.ok ? me.data.sex : null;
    const wearing = me && me.ok && me.data.wearing;
    const so = AA.config.staffOutfit || {};
    outfitCache = { m: d.m, f: d.f, label: d.label };
    box.innerHTML = `
      <div class="gd-head">
        <div class="gd-title">
          <span class="gd-dot" style="background:${AA.esc(info.color || '#64748b')}"></span>
          <div><h2>${AA.esc(d.label)}</h2><div class="muted small">${info.fixed ? 'rang owner · tous les droits' : `niveau ${info.level} · ${info.members || 0} membre${info.members > 1 ? 's' : ''}`} · <span class="mono">${AA.esc(name)}</span></div></div>
        </div>
        ${viewSwitch(info)}
        ${d.canEdit ? '' : '<span class="badge warn">Lecture seule</span>'}
      </div>
      ${so.enabled === false ? '<div class="danger-box">Les tenues staff sont désactivées dans config.lua (Config.StaffOutfit.enabled).</div>' : ''}
      <p class="muted small outfit-help">Habille ton personnage (magasin de vêtements…), puis <b>Copier ma tenue actuelle</b> : décoche les pièces à ne pas imposer et enregistre.
        Les membres de ce grade la mettent depuis le menu rapide, l'onglet Outils staff${so.command ? ` ou <b>/${AA.esc(so.command)}</b>` : ''}${so.autoOnDuty ? ', et automatiquement à la prise de service' : ''} ; leurs vêtements sont remis quand ils la retirent.
        ${info.fixed ? 'Sans tenue owner, l\'owner porte celle du plus haut grade qui en a une.' : ''}</p>
      <div class="outfit-grid">${['m', 'f'].map((s) => outfitCard(s, d[s], d.canEdit, mySex)).join('')}</div>
      ${wearing ? '<div class="outfit-wearing"><span>Tu portes une tenue staff (ou une tenue d\'essai).</span><button class="btn sm ghost" data-act="ofRemove">Retirer et remettre mes vêtements</button></div>' : ''}`;
    if (keepScroll) box.scrollTop = scroll;
  }

  /** Lignes cochées de l'éditeur → { components, props } */
  function collectOutfit(root) {
    const out = { components: [], props: [] };
    $$('[data-slot]', root).forEach((row) => {
      if (!$('.of-on', row).checked) return;
      const d = Math.trunc(Number($('.of-d', row).value));
      const t = Math.trunc(Number($('.of-t', row).value));
      const entry = { id: Number(row.dataset.id), d: Number.isFinite(d) ? d : 0, t: Number.isFinite(t) && t > 0 ? t : 0 };
      const p = Number(row.dataset.p || 0);
      if (p) entry.p = p;
      (row.dataset.kind === 'p' ? out.props : out.components).push(entry);
    });
    return out;
  }

  async function textureMax(row) {
    const r = await AA.client('outfitTextures', { kind: row.dataset.kind === 'p' ? 'prop' : 'component', id: Number(row.dataset.id), d: Number($('.of-d', row).value) });
    const el = $('.of-tmax', row);
    if (el) el.textContent = r.ok && r.data > 0 ? `/ ${r.data - 1}` : '';
  }

  /** Éditeur pièce par pièce (aussi après « Copier ma tenue actuelle ») → true si enregistrée */
  async function outfitEditor(sex, data, mode) {
    const lim = await AA.client('outfitLimits', { outfit: data });
    const limits = lim.ok && lim.data.sex === sex ? lim.data : null;
    const find = (s) => (s.kind === 'p' ? data.props : data.components).find((x) => x.id === s.id);
    const rows = SLOTS.map((s) => {
      const x = find(s);
      const max = limits ? (s.kind === 'p' ? limits.props : limits.components)[s.id] : 0;
      const tmax = limits && x ? limits.textures[`${s.kind}${s.id}`] : 0;
      return `<tr data-slot data-kind="${s.kind}" data-id="${s.id}" data-p="${x && x.p ? x.p : 0}" class="${x ? '' : 'off'}">
        <td><label class="check"><input type="checkbox" class="of-on" ${x ? 'checked' : ''}/> ${AA.esc(s.label)}</label></td>
        <td><div class="row nowrap"><input type="number" class="of-d" value="${x ? x.d : (s.kind === 'p' ? -1 : 0)}" min="${s.kind === 'p' ? -1 : 0}"/><span class="muted small">${max ? `/ ${max - 1}` : ''}</span></div></td>
        <td><div class="row nowrap"><input type="number" class="of-t" value="${x ? x.t : 0}" min="0"/><span class="muted small of-tmax">${tmax ? `/ ${tmax - 1}` : ''}</span></div></td>
      </tr>`;
    }).join('');
    const html = `<p class="muted small" style="margin-bottom:.6rem">Coche les pièces que la tenue impose ; les autres restent celles du membre. Pour un accessoire (chapeau, lunettes…), modèle -1 = le retirer.
        ${limits ? 'Les maximums affichés sont ceux de ton personnage.' : 'Ton personnage n\'est pas du même sexe que cette tenue : pas de maximum ni d\'essai possible.'}</p>
      <table class="table of-table"><thead><tr><th>Pièce</th><th>Modèle</th><th>Texture</th></tr></thead><tbody>${rows}</tbody></table>
      ${limits ? '<div class="row" style="margin-top:.7rem"><label class="check"><input type="checkbox" id="ofLive"/> Aperçu en direct sur moi</label><span class="grow"></span><button type="button" class="btn sm soft" id="ofTryBtn">Essayer sur moi</button></div>' : ''}`;
    const pending = AA.modal({ title: `Tenue ${SEX_LABEL[sex]} · ${outfitCache.label || selectedGrade}`, html, confirm: 'Enregistrer la tenue', wide: true });
    const body = $('#modalBody');
    const tryNow = AA.debounce(() => AA.client('outfitTry', { outfit: collectOutfit(body), sex }), 200);
    body.oninput = (e) => {
      const row = e.target.closest('[data-slot]');
      if (row) {
        row.classList.toggle('off', !$('.of-on', row).checked);
        if (limits && e.target.classList.contains('of-d')) textureMax(row);
      }
      const live = $('#ofLive');
      if (live && live.checked) tryNow();
    };
    const tryBtn = $('#ofTryBtn');
    if (tryBtn) tryBtn.onclick = () => AA.runClient('outfitTry', { outfit: collectOutfit(body), sex }, 'Tenue d\'essai mise : « Retirer » remet tes vêtements.');
    const ok = await pending;
    body.oninput = null;
    if (!ok) return false;
    const outfit = collectOutfit(body);
    if (!outfit.components.length && !outfit.props.length) { AA.toast(AA.err('invalid_outfit'), 'error'); return false; }
    const r = await AA.run('outfit.save', { group: selectedGrade, sex, outfit, mode }, `Tenue ${SEX_LABEL[sex]} enregistrée.`);
    if (r.ok) setOutfitFlag(sex, true);
    return r.ok;
  }

  function setOutfitFlag(sex, on) {
    const g = gradeList.find((x) => x.name === selectedGrade);
    if (!g) return;
    g.outfit = { ...(g.outfit || {}), [sex]: on };
    const list = $('#glist');
    if (list) list.innerHTML = gradeListHtml();
  }

  async function renderPerms(keepScroll) {
    const box = $('#gdetail');
    if (!box || !selectedGrade) return;
    const name = selectedGrade;
    const scroll = keepScroll ? box.scrollTop : 0;
    if (!keepScroll) box.innerHTML = '<div class="loading">Chargement…</div>';
    const r = await AA.rpc('perms.get', { group: name });
    if (tab !== 'grades' || selectedGrade !== name) return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    const { group, canEdit, categories, actions } = r.data;
    const info = gradeList.find((g) => g.name === name) || {};
    const q = permFilter.toLowerCase();
    const allowed = actions.filter((a) => a.allowed).length;
    const pct = Math.round((allowed / actions.length) * 100);

    const catsHtml = categories.map((c) => {
      const rows = actions.filter((a) => a.cat === c.id && (!q || a.label.toLowerCase().includes(q) || a.id.includes(q)));
      if (!rows.length) return '';
      const n = rows.filter((a) => a.allowed).length;
      const ids = rows.map((a) => a.id).join(',');
      const collapsed = !q && collapsedCats.has(c.id);
      return `<div class="perm-cat ${collapsed ? 'collapsed' : ''}" data-cat="${AA.esc(c.id)}">
        <div class="perm-cat-head" data-act="catToggle" data-cat="${AA.esc(c.id)}">
          <span class="chev">▾</span><b>${AA.esc(c.label)}</b><span class="${pillClass(n, rows.length)}">${n}/${rows.length}</span><span class="grow"></span>
          ${canEdit ? `<span class="seg"><button data-act="permMany" data-ids="${ids}" data-v="1" title="Tout autoriser dans cette catégorie">Tout</button><button data-act="permMany" data-ids="${ids}" data-v="0" title="Tout refuser dans cette catégorie">Aucun</button><button data-act="permMany" data-ids="${ids}" data-v="reset" title="Revenir aux permissions de départ du grade">Défaut</button></span>` : ''}
        </div>
        <div class="perm-grid">${rows.map((a) => `
          <div class="perm-row ${a.custom ? 'custom' : ''}" title="${a.custom ? 'Réglé à la main pour ce grade' : 'Valeur de départ du grade'}">
            <button class="switch ${a.allowed ? 'on' : ''}" data-act="perm" data-id="${AA.esc(a.id)}" data-on="${a.allowed ? 1 : 0}" data-grantable="${a.grantable ? 1 : 0}" ${!canEdit || a.locked || (!a.allowed && !a.grantable) ? 'disabled' : ''} ${a.locked ? 'title="Réservé à l\'owner et au gérant staff (config.lua)"' : (!a.grantable && !a.allowed ? 'title="Tu ne peux pas donner une permission que tu n\'as pas"' : '')}></button>
            <span class="lbl">${AA.esc(a.label)}<small>${AA.esc(a.id)}</small></span>
            ${a.custom && canEdit ? `<button class="reset" data-act="permReset" data-id="${AA.esc(a.id)}" title="Revenir à la valeur de départ">↺</button>` : ''}
          </div>`).join('')}
        </div>
      </div>`;
    }).join('');

    box.innerHTML = `
      <div class="gd-head">
        <div class="gd-title">
          <span class="gd-dot" style="background:${AA.esc(group.color)}"></span>
          <div><h2>${AA.esc(group.label)}</h2><div class="muted small">niveau ${group.level} · ${info.members || 0} membre${info.members > 1 ? 's' : ''} · <span class="mono">${AA.esc(group.name)}</span></div></div>
        </div>
        <div class="gd-progress"><b>${allowed}</b> / ${actions.length} permissions<div class="meter"><i style="width:${pct}%"></i></div></div>
        ${viewSwitch(info)}
        ${canEdit ? '<div class="row nowrap"><button class="btn sm ghost" data-act="gradeEdit">Modifier</button><button class="btn sm bad-soft" data-act="gradeDelete">Supprimer</button></div>' : '<span class="badge warn">Lecture seule : grade égal ou supérieur au tien</span>'}
      </div>
      <div class="gd-tools">
        <input type="search" id="pfilter" placeholder="Rechercher une permission…" value="${AA.esc(permFilter)}"/>
        <button class="btn sm ghost" data-act="catAll">${collapsedCats.size ? 'Tout déplier' : 'Tout replier'}</button>
        <span class="muted small grow" style="text-align:right"><span class="legend-dot"></span> réglé à la main · effet immédiat sur les joueurs connectés</span>
      </div>
      ${catsHtml || '<div class="empty">Aucune permission ne correspond.</div>'}`;
    box.dataset.label = group.label;
    box.dataset.color = group.color;
    box.dataset.level = group.level;
    box.dataset.total = actions.length;
    box.dataset.on = allowed;
    box.dataset.cats = categories.map((c) => c.id).join(',');
    if (keepScroll) box.scrollTop = scroll;

    const filter = $('#pfilter');
    filter.addEventListener('input', AA.debounce(() => {
      permFilter = filter.value.trim();
      renderGradeDetail(true).then(() => {
        const f = $('#pfilter');
        if (f) { f.focus(); f.setSelectionRange(f.value.length, f.value.length); }
      });
    }, 250));
  }

  async function gradeForm(existing) {
    const fields = [
      { name: 'label', label: 'Nom du grade', value: existing ? existing.label : '', required: true, max: 32 },
      { name: 'color', label: 'Couleur', type: 'color', value: existing ? existing.color : '#3b82f6' },
      { name: 'level', label: `Niveau hiérarchique (1 à ${AA.state.owner ? 99 : Math.min(99, AA.state.level - 1)}) — plus haut = plus de pouvoir`, type: 'number', value: existing ? existing.level : 10, min: 1, max: 99, required: true },
    ];
    if (!existing) {
      fields.push({ name: 'copyFrom', label: 'Partir des permissions de', type: 'select', value: '', options: [{ value: '', label: 'Aucune (tout décoché)' }, ...(AA.config.groups || []).filter((g) => !g.fixed && (AA.state.owner || g.level < AA.state.level)).map((g) => ({ value: g.name, label: g.label }))] });
    }
    return AA.modal({
      title: existing ? `Modifier « ${existing.label} »` : 'Créer un grade',
      html: '<p class="muted small" style="margin-bottom:.6rem">Un membre ne peut agir (sanctions, TP, argent…) que sur les joueurs de niveau strictement inférieur. Exemple : Support 10, Modérateur 20, Admin 30.</p>',
      fields,
      confirm: existing ? 'Enregistrer' : 'Créer',
    });
  }

  function draw() {
    const box = $('#stbody');
    if (!box) return;
    box.innerHTML = '<div class="loading">Chargement…</div>';
    const fns = { online: renderOnline, team: renderTeam, grades: renderGrades, chat: renderChat };
    fns[tab](box);
  }

  async function renderChat(box) {
    const r = await AA.rpc('staffchat.history');
    if (tab !== 'chat') return;
    chat = r.ok ? r.data : [];
    box.innerHTML = `<div class="card" style="height:100%;display:flex;flex-direction:column">
      <div class="chat" id="schat">${chat.length ? chat.map(chatLine).join('') : '<div class="empty">Aucun message depuis le dernier redémarrage.</div>'}</div>
      <div class="composer"><input type="text" id="schatinput" maxlength="300" placeholder="Message au staff…"/><button class="btn" data-act="chatSend">Envoyer</button></div></div>`;
    const list = $('#schat');
    list.scrollTop = list.scrollHeight;
    $('#schatinput').addEventListener('keydown', (e) => { if (e.key === 'Enter') $('[data-act="chatSend"]').click(); });
    $('#schatinput').focus();
  }

  /** Réinitialisation / changement groupé : on recharge la liste sans perdre la position */
  const setPermMany = async (body) => {
    const r = await AA.rpc('perms.set', { group: selectedGrade, ...body });
    if (!r.ok) { AA.toast(AA.err(r.error), 'error'); return; }
    if (r.data && r.data.refused) AA.toast(`${r.data.refused} permission(s) que tu n'as pas toi-même n'ont pas été données.`, 'warning');
    renderGradeDetail(true);
  };

  AA.addPage({
    id: 'staff',
    label: 'Staff',
    icon: 'shield',
    perms: ['staff_view', 'staff_manage', 'staff_chat', 'group_set', 'staff_outfit_manage'],
    fill: true,
    async render(view, params) {
      const tabs = [];
      if (AA.can('staff_view')) tabs.push(['online', 'En ligne']);
      if (AA.can('staff_chat')) tabs.push(['chat', 'Chat staff']);
      if (AA.can('staff_manage')) tabs.push(['team', 'Équipe']);
      if (AA.can('staff_manage')) tabs.push(['grades', 'Grades et permissions']);
      else if (AA.can('staff_outfit_manage')) tabs.push(['grades', 'Tenues staff']);
      if (params.tab) tab = params.tab;
      if (!tabs.some((t) => t[0] === tab)) tab = tabs[0][0];
      view.innerHTML = `<div class="tabs">${tabs.map(([k, l]) => `<button class="tab ${tab === k ? 'active' : ''}" data-tab="${k}">${l}</button>`).join('')}</div>
        <div id="stbody" style="flex:1;min-height:0;overflow:auto"></div>`;
      $$('[data-tab]', view).forEach((t) => { t.onclick = () => { tab = t.dataset.tab; $$('[data-tab]', view).forEach((x) => x.classList.toggle('active', x === t)); draw(); }; });
      AA.bind(view, {
        goto: (el) => AA.run('player.goto', { targetId: Number(el.dataset.id) }),
        memberAdd: async () => {
          const v = await AA.modal({ title: 'Ajouter un membre du staff', fields: [
            { name: 'who', label: 'ID en jeu, ou identifiant (char1:…) d\'un joueur hors ligne', required: true, max: 64 },
            { name: 'group', label: 'Grade', type: 'select', options: gradeOptions(false) },
          ], confirm: 'Ajouter' });
          if (!v) return;
          const id = /^\d+$/.test(v.who) ? Number(v.who) : null;
          AA.run('group.set', { targetId: id, identifier: id ? null : v.who, group: v.group }, 'Membre ajouté.').then((r) => { if (r.ok) draw(); });
        },
        memberGrade: async (el) => {
          const v = await AA.modal({ title: `Grade de ${el.dataset.name}`, fields: [{ name: 'group', label: 'Grade', type: 'select', options: gradeOptions(false), value: el.dataset.grade }] });
          if (v) AA.run('staff.setMember', { license: el.dataset.license, group: v.group, name: el.dataset.name, identifier: el.dataset.ident }, 'Grade modifié.').then((r) => { if (r.ok) draw(); });
        },
        memberRemove: async (el) => {
          if (!(await AA.confirm('Retirer du staff', `Retirer ${el.dataset.name} du staff ?`, true))) return;
          AA.run('staff.setMember', { license: el.dataset.license, group: 'user', name: el.dataset.name, identifier: el.dataset.ident }, 'Retiré du staff.').then((r) => { if (r.ok) draw(); });
        },
        gradeCreate: async () => {
          const v = await gradeForm(null);
          if (!v) return;
          const r = await AA.run('groups.save', v, 'Grade créé.');
          if (r.ok) { selectedGrade = r.data.name; draw(); }
        },
        gradeEdit: async () => {
          const box = $('#gdetail');
          const v = await gradeForm({ label: box.dataset.label, color: box.dataset.color, level: Number(box.dataset.level) });
          if (!v) return;
          const r = await AA.run('groups.save', { ...v, name: selectedGrade }, 'Grade modifié.');
          if (r.ok) draw();
        },
        gradeDelete: async () => {
          const label = $('#gdetail').dataset.label;
          const ok = await AA.modal({ title: `Supprimer « ${label} »`, danger: true, warning: 'Les membres de ce grade perdent leur rang staff.', html: '<p>Le grade et ses permissions seront supprimés.</p>', confirm: 'Supprimer' });
          if (!ok) return;
          const r = await AA.run('groups.delete', { name: selectedGrade }, 'Grade supprimé.');
          if (r.ok) { selectedGrade = null; draw(); }
        },
        perm: async (el) => {
          const next = el.dataset.on !== '1';
          el.disabled = true;
          const r = await AA.rpc('perms.set', { group: selectedGrade, action: el.dataset.id, allowed: next });
          el.disabled = false;
          if (!r.ok) { AA.toast(AA.err(r.error), 'error'); return; }
          if (!next && el.dataset.grantable !== '1') el.disabled = true;
          // mise à jour sur place : pas de rechargement, la page ne remonte pas
          el.dataset.on = next ? '1' : '0';
          el.classList.toggle('on', next);
          const row = el.closest('.perm-row');
          row.classList.add('custom');
          row.title = 'Réglé à la main pour ce grade';
          if (!$('.reset', row)) row.insertAdjacentHTML('beforeend', `<button class="reset" data-act="permReset" data-id="${AA.esc(el.dataset.id)}" title="Revenir à la valeur de départ">↺</button>`);
          refreshCounts();
        },
        permReset: (el) => setPermMany({ action: el.dataset.id, reset: true }),
        permMany: (el) => {
          const ids = el.dataset.ids.split(',');
          if (el.dataset.v === 'reset') setPermMany({ actions: ids, reset: true });
          else setPermMany({ actions: ids, allowed: el.dataset.v === '1' });
        },
        catToggle: (el) => {
          const cat = el.dataset.cat;
          const box = el.closest('.perm-cat');
          const collapsed = !box.classList.contains('collapsed');
          box.classList.toggle('collapsed', collapsed);
          if (collapsed) collapsedCats.add(cat); else collapsedCats.delete(cat);
          const all = $('[data-act="catAll"]');
          if (all) all.textContent = collapsedCats.size ? 'Tout déplier' : 'Tout replier';
        },
        catAll: (el) => {
          const box = $('#gdetail');
          const expand = collapsedCats.size > 0;
          collapsedCats.clear();
          if (!expand) (box.dataset.cats || '').split(',').filter(Boolean).forEach((c) => collapsedCats.add(c));
          $$('.perm-cat', box).forEach((c) => c.classList.toggle('collapsed', !expand));
          el.textContent = expand ? 'Tout replier' : 'Tout déplier';
        },
        gdView: (el) => {
          if (gdView === el.dataset.v) return;
          gdView = el.dataset.v;
          renderGradeDetail();
        },
        ofCopy: async (el) => {
          const sex = el.dataset.sex;
          const r = await AA.client('outfitCapture');
          if (!r.ok) return AA.toast(AA.err(r.error), 'error');
          if (r.data.sex !== sex) return AA.toast(AA.err('outfit_sex'), 'error');
          if (await outfitEditor(sex, r.data.outfit, 'copy')) renderGradeDetail(true);
        },
        ofEdit: async (el) => {
          const sex = el.dataset.sex;
          const current = outfitCache[sex] ? outfitCache[sex].data : { components: [], props: [] };
          if (await outfitEditor(sex, current, 'edit')) renderGradeDetail(true);
        },
        ofTry: (el) => {
          const sex = el.dataset.sex;
          if (!outfitCache[sex]) return;
          AA.runClient('outfitTry', { outfit: outfitCache[sex].data, sex }, 'Tenue d\'essai mise : « Retirer » remet tes vêtements.').then((r) => { if (r.ok) renderGradeDetail(true); });
        },
        ofRemove: () => AA.runClient('outfitRemove').then((r) => { if (r.ok) renderGradeDetail(true); }),
        ofDelete: async (el) => {
          const sex = el.dataset.sex;
          if (!(await AA.confirm('Supprimer la tenue', `Supprimer la tenue ${SEX_LABEL[sex]} du grade « ${outfitCache.label || selectedGrade} » ?`, true))) return;
          const r = await AA.run('outfit.delete', { group: selectedGrade, sex }, 'Tenue supprimée.');
          if (r.ok) { setOutfitFlag(sex, false); renderGradeDetail(true); }
        },
        chatSend: async () => {
          const input = $('#schatinput');
          const message = input.value.trim();
          if (!message) return;
          input.value = '';
          const r = await AA.rpc('staffchat.send', { message });
          if (!r.ok) AA.toast(AA.err(r.error), 'error');
        },
      });
      draw();
    },
    onStaffChat(entry) {
      if (tab !== 'chat') return;
      const list = $('#schat');
      if (!list) return;
      if (!chat.length) list.innerHTML = '';
      chat.push(entry);
      list.insertAdjacentHTML('beforeend', chatLine(entry));
      list.scrollTop = list.scrollHeight;
    },
  });
})();
