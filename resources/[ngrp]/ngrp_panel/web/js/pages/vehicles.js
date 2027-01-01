'use strict';

/** Tableau de véhicules (garage d'un joueur ou recherche) */
AA.vehicleTable = (rows, opts = {}) => {
  if (!rows.length) return '<div class="empty">Aucun véhicule.</div>';
  const canEdit = AA.can('vehicle_edit');
  const canDel = AA.can('player_vehicles_delete');
  return `<table class="table"><thead><tr><th>Plaque</th><th>Véhicule</th>${opts.owner ? '<th>Propriétaire</th>' : ''}<th>Garage</th><th>État</th><th></th></tr></thead><tbody>
    ${rows.map((v) => {
      const label = AA.vehicleLabel(v);
      return `<tr>
      <td class="mono"><b>${AA.esc(v.plate)}</b></td>
      <td>${AA.esc(label)}${v.job ? ` <span class="badge">${AA.esc(v.job)}</span>` : ''}</td>
      ${opts.owner ? `<td>${AA.esc(v.ownerName || v.owner || '—')}</td>` : ''}
      <td>${AA.esc(v.garage)}</td>
      <td><span class="badge ${v.status === 'Garage' ? 'ok' : (v.status === 'Fourrière' ? 'warn' : 'accent')}">${AA.esc(v.status)}</span></td>
      <td><div class="row nowrap">
        ${canEdit && v.status !== 'Garage' ? `<button class="btn sm ghost" data-act="vehGarage" data-plate="${AA.esc(v.plate)}">Rentrer</button>` : ''}
        ${canEdit ? `<button class="btn sm ghost" data-act="vehPlate" data-plate="${AA.esc(v.plate)}">Plaque</button>` : ''}
        ${canEdit ? `<button class="btn sm ghost" data-act="vehOwner" data-plate="${AA.esc(v.plate)}">Donner à…</button>` : ''}
        ${canDel ? `<button class="btn sm bad-soft" data-act="vehDelete" data-plate="${AA.esc(v.plate)}" data-label="${AA.esc(label)}">Supprimer</button>` : ''}
      </div></td>
    </tr>`;
    }).join('')}</tbody></table>`;
};

AA.vehicleHandlers = (refresh) => ({
  vehGarage: (el) => AA.run('vehicles.edit', { plate: el.dataset.plate, field: 'garage' }, 'Véhicule rentré au garage.').then((r) => { if (r.ok) refresh(); }),
  vehPlate: async (el) => {
    const v = await AA.modal({ title: `Nouvelle plaque pour ${el.dataset.plate}`, fields: [{ name: 'value', label: 'Plaque (8 caractères max)', required: true, max: 8 }] });
    if (v) AA.run('vehicles.edit', { plate: el.dataset.plate, field: 'plate', value: v.value }, 'Plaque modifiée.').then((r) => { if (r.ok) refresh(); });
  },
  vehOwner: async (el) => {
    const v = await AA.modal({ title: `Nouveau propriétaire de ${el.dataset.plate}`, fields: [{ name: 'who', label: 'ID en ligne ou identifiant (char1:…)', required: true, max: 64 }] });
    if (!v) return;
    const id = /^\d+$/.test(v.who) ? Number(v.who) : null;
    AA.run('vehicles.edit', { plate: el.dataset.plate, field: 'owner', targetId: id, identifier: id ? null : v.who }, 'Véhicule transféré.').then((r) => { if (r.ok) refresh(); });
  },
  vehDelete: async (el) => {
    const ok = await AA.modal({ title: 'Supprimer ce véhicule', danger: true, warning: 'Suppression définitive en base (coffre et boîte à gants compris).', html: `<p><b>${AA.esc(el.dataset.label)}</b> · plaque <b>${AA.esc(el.dataset.plate)}</b></p>`, confirm: 'Supprimer' });
    if (ok) AA.run('vehicles.delete', { plate: el.dataset.plate }, 'Véhicule supprimé.').then((r) => { if (r.ok) refresh(); });
  },
});

/** Don d'un modèle au garage d'un joueur (catalogue, fiche joueur) */
AA.giveVehicleTo = async (model, target) => {
  await AA.loadVehicles();
  const fields = [];
  if (!target) fields.push({ name: 'who', label: 'ID en jeu ou identifiant (char1:…) du joueur', required: true, max: 64 });
  fields.push({ name: 'model', label: 'Modèle', type: 'datalist', options: (AA.vehicles || []).map((v) => v.name), value: model || '', placeholder: 'tape pour chercher (ex. xk)' });
  fields.push({ name: 'plate', label: 'Plaque (vide = automatique)', max: 8 });
  if (target) fields.push({ name: 'useCurrent', label: 'Donner plutôt le véhicule dans lequel je suis assis (avec son tuning)', type: 'checkbox' });
  const v = await AA.modal({
    title: target ? `Donner un véhicule · ${target.name}` : `Donner ${model || 'un véhicule'}`,
    html: '<p class="muted small" style="margin-bottom:.6rem">Le véhicule est ajouté au garage du joueur.</p>',
    fields,
    confirm: 'Donner',
  });
  if (!v) return null;
  if (!v.model && !v.useCurrent) { AA.toast(AA.err('invalid_model'), 'error'); return null; }
  let ref = target ? { targetId: target.targetId, identifier: target.identifier } : null;
  if (!ref) {
    const id = /^\d+$/.test(v.who) ? Number(v.who) : null;
    ref = { targetId: id, identifier: id ? null : v.who };
  }
  const r = await AA.runClient('vehicleGive', { ...ref, model: v.model, plate: v.plate, useCurrent: !!v.useCurrent });
  if (r.ok) AA.toast(`Véhicule donné (plaque ${r.data && r.data.plate}).`, 'success');
  return r;
};

(() => {
  let lastQuery = '';
  let catQuery = '';
  let catClass = '';

  /** Recherche dans les véhicules des joueurs : plaque, propriétaire, ou nom du véhicule (« xk ») */
  async function search(box, query) {
    lastQuery = query;
    if (query.length < 2) { box.innerHTML = '<div class="empty">Tape au moins 2 caractères : plaque, nom du propriétaire ou nom du véhicule.</div>'; return; }
    box.innerHTML = '<div class="loading">Recherche…</div>';
    await AA.loadVehicles();
    const found = AA.searchVehicles(query, '', 120).items;
    const models = [];
    for (const v of found) {
      models.push(v.name, String(v.hash));
      if (v.hash > 2147483647) models.push(String(v.hash - 4294967296));
    }
    const r = await AA.rpc('vehicles.search', { query, models });
    if (AA.page !== 'vehicles' || lastQuery !== query) return;
    box.innerHTML = r.ok
      ? `${found.length ? `<p class="muted small" style="margin-bottom:.5rem">Modèles pris en compte : ${AA.esc(found.slice(0, 12).map((v) => v.name).join(', '))}${found.length > 12 ? '…' : ''}</p>` : ''}${AA.vehicleTable(r.data, { owner: true })}`
      : `<div class="empty">${AA.esc(AA.err(r.error))}</div>`;
  }

  function catalogueHtml() {
    const { total, items } = AA.searchVehicles(catQuery, catClass, 60);
    const count = $('#vcount');
    if (count) count.textContent = `${total} véhicule(s)${total > items.length ? ` · ${items.length} affichés` : ''}`;
    if (!items.length) return '<div class="empty">Aucun véhicule ne correspond.</div>';
    return items.map((v) => `
      <div class="veh-card">
        <div class="img"><span>${AA.esc(v.name.slice(0, 3))}</span><img loading="lazy" src="${AA.esc(AA.vehicleImage(v.name))}" alt="" onerror="this.remove()"/></div>
        <div class="body">
          <div class="lbl" title="${AA.esc(v.label)}">${AA.esc(v.label)}</div>
          <div class="sub mono">${AA.esc(v.name)}</div>
          <div class="sub">${AA.esc(v.make ? v.make + ' · ' : '')}${AA.esc(v.classLabel)}</div>
          <div class="row nowrap">
            ${AA.can('vehicle_spawn') ? `<button class="btn sm" data-act="spawnModel" data-model="${AA.esc(v.name)}">Sortir</button>` : ''}
            ${AA.can('vehicle_give') ? `<button class="btn sm ghost" data-act="giveModel" data-model="${AA.esc(v.name)}">Donner</button>` : ''}
          </div>
        </div>
      </div>`).join('');
  }

  AA.addPage({
    id: 'vehicles',
    label: 'Véhicules',
    icon: 'car',
    perms: ['vehicle_spawn', 'vehicle_repair', 'vehicle_delete', 'vehicle_db', 'world_cleanup', 'vehicle_tune', 'vehicle_give'],
    async render(view) {
      const recent = AA.storage.get('recentVehicles', []);
      const classes = [];
      view.innerHTML = `
        ${AA.canAny(['vehicle_spawn', 'vehicle_give']) ? `<div class="card">
          <h3>Catalogue des véhicules <span class="sp"></span><span class="muted small" id="vcount">Chargement…</span></h3>
          <div class="row nowrap">
            <input type="search" id="vcat" placeholder="Rechercher par nom, modèle ou marque (ex. xk, sultan, police) — Entrée pour sortir le premier" value="${AA.esc(catQuery)}"/>
            <select id="vclass" style="max-width:13rem"><option value="">Toutes les catégories</option></select>
          </div>
          ${recent.length ? `<div class="chips">${recent.map((m) => `<button class="chip" data-act="spawnModel" data-model="${AA.esc(m)}">${AA.esc(m)}</button>`).join('')}</div>` : ''}
          <label class="check" style="margin-top:.6rem"><input type="checkbox" id="vclose" ${AA.storage.get('spawnClose', true) ? 'checked' : ''}/> Fermer le panel après la sortie</label>
          <div class="veh-grid" id="vgrid"><div class="loading">Chargement…</div></div>
        </div>` : ''}
        <div class="grid g2">
          <div class="card">
            <h3>Mon véhicule (ou le plus proche)</h3>
            <div class="actions">
              ${AA.can('vehicle_repair') ? '<button class="btn soft" data-act="local" data-a="repair">Réparer</button><button class="btn ghost" data-act="local" data-a="clean">Nettoyer</button><button class="btn ghost" data-act="local" data-a="flip">Retourner</button><button class="btn ghost" data-act="local" data-a="unlock">Déverrouiller</button>' : ''}
              ${AA.can('vehicle_tune') ? '<button class="btn ghost" data-act="local" data-a="fuel">Plein d\'essence</button><button class="btn ghost" data-act="local" data-a="tune">Performances max</button><button class="btn ghost" data-act="plate">Changer la plaque</button>' : ''}
              ${AA.can('vehicle_delete') ? '<button class="btn bad-soft" data-act="delete">Supprimer</button>' : ''}
              ${AA.can('vehicle_destroy') ? '<button class="btn bad-soft" data-act="local" data-a="destroy">Casser</button>' : ''}
            </div>
          </div>
          ${AA.can('world_cleanup') ? `<div class="card">
            <h3>Nettoyage de la map</h3>
            <p class="muted small" style="margin-bottom:.6rem">Supprime tous les véhicules sans joueur dedans. Une annonce prévient les joueurs avant.</p>
            <div class="row"><select id="vdelay" style="max-width:14rem"><option value="30">Dans 30 secondes</option><option value="60">Dans 1 minute</option><option value="120">Dans 2 minutes</option><option value="0">Tout de suite</option></select>
            <button class="btn warn" data-act="cleanup">Lancer le nettoyage</button></div>
          </div>` : ''}
        </div>
        ${AA.can('vehicle_db') ? `<div class="card">
          <h3>Véhicules des joueurs</h3>
          <input type="search" id="vsearch" placeholder="Plaque, nom du propriétaire, identifiant ou nom du véhicule (ex. xk)…"/>
          <div id="vresults" style="margin-top:.7rem"><div class="empty">Tape au moins 2 caractères : plaque, nom du propriétaire ou nom du véhicule.</div></div>
        </div>` : ''}`;

      const spawn = async (model) => {
        model = (model || '').trim().toLowerCase();
        if (!model) return;
        const close = $('#vclose') ? $('#vclose').checked : false;
        AA.storage.set('spawnClose', close);
        const r = await AA.runClient('vehicleSpawn', { model, close });
        if (r.ok) {
          AA.storage.set('recentVehicles', [model, ...recent.filter((m) => m !== model)].slice(0, 8));
          if (!close) AA.toast(`${model} sorti.`, 'success');
        }
      };

      const grid = $('#vgrid');
      if (grid) {
        await AA.loadVehicles();
        if (AA.page !== 'vehicles') return;
        const seen = new Map();
        for (const v of AA.vehicles) if (!seen.has(v.class)) seen.set(v.class, v.classLabel);
        [...seen.entries()].sort((a, b) => a[1].localeCompare(b[1])).forEach(([c, l]) => classes.push(`<option value="${c}" ${String(c) === String(catClass) ? 'selected' : ''}>${AA.esc(l)}</option>`));
        $('#vclass').insertAdjacentHTML('beforeend', classes.join(''));
        grid.innerHTML = catalogueHtml();
        const input = $('#vcat');
        input.addEventListener('input', AA.debounce(() => { catQuery = input.value.trim(); grid.innerHTML = catalogueHtml(); }, 200));
        input.addEventListener('keydown', (e) => {
          if (e.key !== 'Enter') return;
          const q = input.value.trim().toLowerCase();
          const exact = AA.vehicles.find((v) => v.name === q);
          const first = exact || AA.searchVehicles(q, catClass, 1).items[0];
          if (first && AA.can('vehicle_spawn')) spawn(first.name);
        });
        $('#vclass').onchange = (e) => { catClass = e.target.value; grid.innerHTML = catalogueHtml(); };
        setTimeout(() => input.focus(), 50);
      }

      const vsearch = $('#vsearch');
      const refresh = () => vsearch && search($('#vresults'), vsearch.value.trim());
      // un peu plus que le délai minimum du serveur (400 ms), pour ne pas recevoir « Doucement… »
      if (vsearch) vsearch.addEventListener('input', AA.debounce(refresh, 450));

      AA.bind(view, {
        spawnModel: (el) => spawn(el.dataset.model),
        giveModel: (el) => AA.giveVehicleTo(el.dataset.model, null),
        local: (el) => AA.runClient('vehicleLocal', { action: el.dataset.a }, 'Fait.'),
        plate: async () => { const v = await AA.modal({ title: 'Plaque du véhicule', fields: [{ name: 'value', label: 'Plaque (8 caractères max, non enregistrée en garage)', required: true, max: 8 }] }); if (v) AA.runClient('vehicleLocal', { action: 'plate', value: v.value }, 'Plaque changée.'); },
        delete: () => AA.runClient('vehicleDelete', {}, 'Véhicule supprimé.'),
        cleanup: async () => { const delay = Number($('#vdelay').value); if (await AA.confirm('Nettoyage', 'Supprimer tous les véhicules inoccupés de la map ?', true)) AA.run('world.cleanup', { delay }, delay ? 'Annonce envoyée, nettoyage programmé.' : 'Nettoyage lancé.'); },
        ...AA.vehicleHandlers(refresh),
      });
    },
  });
})();
