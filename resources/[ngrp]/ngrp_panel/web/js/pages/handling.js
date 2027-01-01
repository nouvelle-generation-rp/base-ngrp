'use strict';

// Éditeur Handling : détecte le véhicule occupé, barres réglables avec zone conseillée, essai en
// direct puis enregistrement pour tout le serveur. Owner et gérant staff uniquement
// (droit « vehicle_handling », revérifié par le serveur à chaque enregistrement).
(() => {
  const STEP = 5;
  let defs = null;      // { fields, categories, presets } : demandés au jeu une seule fois
  let info = null;      // defs + véhicule occupé
  let saved = {};       // [modèle] = valeurs enregistrées
  let edit = null;      // { model, label, values, base, manual }
  let mode = 'simple';  // 'simple' | 'full'
  let cat = 'engine';

  const val = (values, id) => (values[id] ?? 100);
  const fields = () => (info ? info.fields : []);
  const full = (values) => Object.fromEntries(fields().map((f) => [f.id, val(values || {}, f.id)]));
  const isDirty = () => !!edit && fields().some((f) => edit.values[f.id] !== edit.base[f.id]);
  const sitting = () => !!(info && info.vehicle && edit && info.vehicle.model === edit.model);

  // Vert = zone conseillée, orange = au-delà, rouge = loin de la zone
  function zone(f, v) {
    if (v >= f.lo && v <= f.hi) return 'ok';
    const gap = v < f.lo ? f.lo - v : v - f.hi;
    return gap > 40 ? 'bad' : 'warn';
  }

  function advice() {
    const v = edit.values;
    const tips = [];
    if (v.power >= 135 && v.brake < 115) tips.push(['warn', 'Beaucoup de puissance : monte aussi le freinage (environ 120 %).']);
    if (v.topSpeed >= 125 && v.grip < 105) tips.push(['warn', 'Vitesse élevée : ajoute de l\'adhérence (environ 110 %).']);
    if (v.power >= 170 || v.topSpeed >= 140) tips.push(['bad', 'Réglage extrême : véhicule difficile à tenir et avantage fort en RP.']);
    if (v.grip <= 80) tips.push(['warn', 'Adhérence faible : le véhicule va glisser (bien pour le drift seulement).']);
    if (v.antiroll < 80 && v.grip > 120) tips.push(['warn', 'Forte adhérence avec peu d\'anti-roulis : risque de tonneaux.']);
    if (v.suspension > 150) tips.push(['warn', 'Suspension très dure : le véhicule rebondit sur les bosses.']);
    if (v.collisionDmg === 0 || v.engineDmg === 0) tips.push(['bad', 'Dégâts à 0 % : véhicule quasi indestructible.']);
    if (!tips.length) tips.push(['ok', 'Réglage équilibré.']);
    return tips;
  }

  function rowHtml(f) {
    const v = edit.values[f.id];
    const pct = (x) => ((x - f.min) / (f.max - f.min)) * 100;
    return `<div class="hd-row" data-id="${f.id}">
      <div class="hd-name"><b>${AA.esc(f.label)}</b><small>${AA.esc(f.help)} Conseillé : ${f.lo}–${f.hi} %</small></div>
      <button class="btn ghost sm hd-step" data-act="step" data-id="${f.id}" data-d="-${STEP}" title="Baisser">−</button>
      <div class="hd-bar ${zone(f, v)}" style="--v:${pct(v)}%;--lo:${pct(f.lo)}%;--hi:${pct(f.hi)}%">
        <div class="hd-track"><i class="hd-zone"></i><i class="hd-fill"></i></div>
        <input type="range" min="${f.min}" max="${f.max}" step="1" value="${v}" data-id="${f.id}" aria-label="${AA.esc(f.label)}"/>
      </div>
      <button class="btn ghost sm hd-step" data-act="step" data-id="${f.id}" data-d="${STEP}" title="Monter">+</button>
      <b class="hd-val ${zone(f, v)}">${v} %</b>
      <button class="icon-btn hd-undo" data-act="undo" data-id="${f.id}" title="Revenir à 100 %" ${v === 100 ? 'disabled' : ''}>↺</button>
    </div>`;
  }

  /** Met à jour une ligne sans la reconstruire (le curseur reste attrapé) */
  function paintRow(id) {
    const f = fields().find((x) => x.id === id);
    const row = $(`.hd-row[data-id="${id}"]`);
    if (!f || !row) return;
    const v = edit.values[id];
    const z = zone(f, v);
    const bar = $('.hd-bar', row);
    bar.style.setProperty('--v', `${((v - f.min) / (f.max - f.min)) * 100}%`);
    bar.className = `hd-bar ${z}`;
    $('input', row).value = v;
    $('.hd-val', row).textContent = `${v} %`;
    $('.hd-val', row).className = `hd-val ${z}`;
    $('.hd-undo', row).disabled = v === 100;
  }

  function paintStatus() {
    const tips = $('#hdTips');
    if (tips) tips.innerHTML = advice().map(([type, text]) => `<div class="hd-tip ${type}">${AA.esc(text)}</div>`).join('');
    const state = $('#hdState');
    if (state) {
      state.innerHTML = isDirty()
        ? '<span class="badge warn">Non enregistré</span>'
        : (saved[edit.model] ? '<span class="badge accent">Réglage actif</span>' : '<span class="badge">D\'origine</span>');
    }
    const save = $('#hdSave');
    if (save) save.disabled = !isDirty();
    const cancel = $('#hdCancel');
    if (cancel) cancel.disabled = !isDirty();
  }

  function drawEditor() {
    const box = $('#hdEditor');
    if (!box || !info) return;
    if (!edit) {
      box.innerHTML = `<div class="card"><div class="empty">
        <p><b>Monte dans un véhicule</b> puis ouvre cette page : il est détecté automatiquement.</p>
        <p style="margin-top:.8rem"><button class="btn ghost" data-act="pick">Choisir un modèle sans monter dedans</button></p>
      </div></div>`;
      return;
    }
    const here = sitting();
    const recommended = here ? info.vehicle.recommended : null;
    const shown = fields().filter((f) => (mode === 'simple' ? f.simple : f.cat === cat));
    let hint = 'Aperçu désactivé : monte dans ce modèle pour essayer tes réglages en direct.';
    if (here) {
      hint = info.vehicle.driver ? 'Les barres agissent en direct sur ton véhicule. « Tester » ferme le panel pour rouler.' : 'Prends le volant pour sentir les réglages.';
    }
    if (!AA.onDuty()) hint = 'Prends ton service pour essayer et enregistrer.';

    box.innerHTML = `
      <div class="card">
        <h3>${AA.esc(edit.label)} <span class="mono muted">${AA.esc(edit.model)}</span> <span id="hdState"></span><span class="sp"></span>
          <button class="btn ghost sm" data-act="pick">Autre modèle</button></h3>
        <p class="muted small">${AA.esc(hint)}</p>
        <div class="section-title" style="margin-top:.7rem">Préréglages recommandés</div>
        <div class="chips">${info.presets.map((p) => `<button class="chip ${p.id === recommended ? 'hd-reco' : ''}" data-act="preset" data-id="${p.id}">${AA.esc(p.label)}${p.id === recommended ? ' ★ conseillé' : ''}</button>`).join('')}</div>
      </div>
      <div class="card">
        <h3><span class="seg view-seg"><button class="${mode === 'simple' ? 'on' : ''}" data-act="mode" data-v="simple">Simple</button><button class="${mode === 'full' ? 'on' : ''}" data-act="mode" data-v="full">Complet</button></span>
          <span class="sp"></span><span class="muted small">100 % = d'origine · zone verte = conseillée</span></h3>
        ${mode === 'full' ? `<div class="tabs">${info.categories.map((c) => `<button class="chip ${c.id === cat ? 'active' : ''}" data-act="cat" data-id="${c.id}">${AA.esc(c.label)}</button>`).join('')}</div>` : ''}
        <div class="hd-table">${shown.map(rowHtml).join('')}</div>
        <div class="section-title" style="margin-top:.9rem">Conseils</div>
        <div id="hdTips"></div>
        <div class="hd-actions">
          <button class="btn" id="hdSave" data-act="save">Enregistrer pour tous</button>
          ${here ? '<button class="btn soft" data-act="test">Tester en roulant</button>' : ''}
          <button class="btn ghost" id="hdCancel" data-act="cancel">Annuler les changements</button>
          <span class="sp"></span>
          ${saved[edit.model] ? '<button class="btn bad-soft" data-act="remove">Remettre d\'origine</button>' : ''}
        </div>
      </div>`;
    paintStatus();
  }

  function drawList() {
    const box = $('#hdList');
    if (!box) return;
    const models = Object.keys(saved).sort();
    const count = $('#hdCount');
    if (count) count.textContent = `${models.length} véhicule(s)`;
    if (!models.length) { box.innerHTML = '<div class="empty">Aucun véhicule modifié.</div>'; return; }
    box.innerHTML = `<table class="table"><thead><tr><th>Modèle</th><th>Réglages</th><th></th></tr></thead><tbody>
      ${models.map((m) => `<tr>
        <td class="mono"><b>${AA.esc(m)}</b></td>
        <td class="wrap">${fields().filter((f) => val(saved[m], f.id) !== 100).map((f) => `<span class="badge">${AA.esc(f.label)} ${AA.esc(saved[m][f.id])} %</span>`).join(' ')}</td>
        <td><button class="btn sm ghost" data-act="open" data-model="${AA.esc(m)}">Modifier</button></td>
      </tr>`).join('')}</tbody></table>`;
  }

  // Essai en direct : au plus un envoi toutes les 120 ms pendant qu'on glisse
  const preview = AA.debounce(() => {
    if (sitting() && isDirty() && AA.onDuty()) AA.client('handlingPreview', { model: edit.model, values: edit.values });
  }, 120);

  function changed() {
    if (isDirty()) preview();
    else AA.client('handlingReset');
    paintStatus();
  }

  function setValue(id, v) {
    const f = fields().find((x) => x.id === id);
    if (!f) return;
    edit.values[id] = Math.max(f.min, Math.min(f.max, Math.round(v)));
    paintRow(id);
    changed();
  }

  function startEdit(model, label, manual) {
    const base = full(saved[model]);
    edit = { model, label: label || model, base, values: { ...base }, manual: !!manual };
    drawEditor();
  }

  /** Suit le véhicule occupé : l'éditeur bascule tout seul quand on change de modèle */
  async function detect(force) {
    const r = await AA.client('handlingInfo', { defs: !defs });
    if (AA.page !== 'handling' || !$('#hdEditor')) return;
    if (!r.ok) { $('#hdEditor').innerHTML = `<div class="card"><div class="empty">${AA.esc(AA.err(r.error))}</div></div>`; return; }
    if (r.data.fields) defs = { fields: r.data.fields, categories: r.data.categories, presets: r.data.presets };
    if (!defs) return;
    const before = info && info.vehicle ? `${info.vehicle.model}:${info.vehicle.driver}` : '';
    info = { ...defs, vehicle: r.data.vehicle };
    const veh = info.vehicle && info.vehicle.model ? info.vehicle : null;
    const after = veh ? `${veh.model}:${veh.driver}` : '';
    if (veh && (!edit || (edit.model !== veh.model && (!edit.manual || before !== after)))) {
      if (edit && isDirty()) await AA.client('handlingReset');
      startEdit(veh.model, veh.label, false);
    } else if (force || before !== after) {
      if (edit && !veh && !edit.manual && !isDirty()) edit = null;
      drawEditor();
      if (edit && isDirty()) preview();
    }
  }

  async function loadSaved() {
    const r = await AA.rpc('handling.list');
    if (!r.ok) { AA.toast(AA.err(r.error), 'error'); return; }
    saved = Object.fromEntries((Array.isArray(r.data) ? r.data : []).map((h) => [h.model, h.values || {}]));
  }

  /** Après un enregistrement ou un retrait : l'éditeur repart des valeurs du serveur */
  async function refresh() {
    await loadSaved();
    await AA.client('handlingReset');
    if (edit) { edit.base = full(saved[edit.model]); edit.values = { ...edit.base }; }
    drawList();
    drawEditor();
  }

  async function pick() {
    await AA.loadVehicles();
    const v = await AA.modal({
      title: 'Choisir un modèle',
      fields: [{ name: 'model', label: 'Modèle (nom de spawn)', type: 'datalist', options: (AA.vehicles || []).map((x) => x.name), placeholder: 'tape pour chercher (ex. sultan)' }],
      confirm: 'Ouvrir',
    });
    if (!v) return;
    const model = v.model.toLowerCase();
    const known = (AA.vehicles || []).find((x) => x.name === model);
    if (!known) { AA.toast(AA.err('invalid_model'), 'error'); return; }
    await AA.client('handlingReset');
    startEdit(model, known.label, true);
  }

  AA.addPage({
    id: 'handling',
    label: 'Handling',
    icon: 'gauge',
    perms: ['vehicle_handling'],
    async render(view) {
      view.innerHTML = `
        <div id="hdEditor"><div class="loading">Détection du véhicule…</div></div>
        <div class="card">
          <h3>Véhicules modifiés <span class="sp"></span><span class="muted small" id="hdCount"></span></h3>
          <div id="hdList"><div class="loading">Chargement…</div></div>
        </div>`;

      view.addEventListener('input', (e) => {
        if (e.target.type === 'range' && edit) setValue(e.target.dataset.id, Number(e.target.value));
      });

      AA.bind(view, {
        step: (el) => setValue(el.dataset.id, edit.values[el.dataset.id] + Number(el.dataset.d)),
        undo: (el) => setValue(el.dataset.id, 100),
        preset: (el) => {
          const p = info.presets.find((x) => x.id === el.dataset.id);
          if (!p) return;
          edit.values = full(p.values);
          drawEditor();
          changed();
        },
        mode: (el) => { mode = el.dataset.v; drawEditor(); },
        cat: (el) => { cat = el.dataset.id; drawEditor(); },
        pick,
        open: async (el) => {
          await AA.loadVehicles();
          const known = (AA.vehicles || []).find((x) => x.name === el.dataset.model);
          await AA.client('handlingReset');
          startEdit(el.dataset.model, known && known.label, true);
          view.scrollTop = 0;
        },
        cancel: () => { edit.values = { ...edit.base }; drawEditor(); changed(); },
        test: async () => {
          if (isDirty()) {
            const r = await AA.runClient('handlingPreview', { model: edit.model, values: edit.values });
            if (!r.ok) return;
          }
          AA.toast('Roule pour tester, puis rouvre le panel pour enregistrer.', 'info', 7000);
          AA.post('close');
        },
        save: async () => {
          const r = await AA.run('handling.set', { model: edit.model, values: edit.values }, 'Réglage enregistré pour tout le serveur.');
          if (r.ok) refresh();
        },
        remove: async () => {
          if (!await AA.confirm('Remettre d\'origine', `Retirer le réglage de ${edit.model} pour tout le serveur ?`, true)) return;
          const r = await AA.run('handling.remove', { model: edit.model }, 'Réglage retiré.');
          if (r.ok) refresh();
        },
      });

      await loadSaved();
      // sans changement en attente, on repart des valeurs enregistrées
      if (edit && !isDirty()) edit = null;
      await detect(true);
      drawList();
      if (view.isConnected) AA.every(() => { if (!AA.modalOpen()) detect(false); }, 1000);
    },
    onState() { AA.go('handling'); },
  });
})();
