'use strict';

/** Menu rapide (/am) : outils, TP, véhicule, joueurs proches */
AA.Quick = (() => {
  const box = $('#quick');
  let timer = null;

  function nearHtml(list) {
    if (!list.length) return '<p class="muted small">Personne à moins de 50 m.</p>';
    return list.map((p) => `<div class="near-item">
      <div class="row"><b><span class="pid">${p.id}</span> ${AA.esc(p.name)}</b><span class="muted small">${p.dist} m</span></div>
      <div class="row" style="margin-top:.35rem">
        ${AA.can('player_info') ? `<button class="btn sm ghost" data-act="profile" data-id="${p.id}">Fiche</button>` : ''}
        ${AA.can('player_revive') ? `<button class="btn sm soft" data-act="revive" data-id="${p.id}">Réa</button>` : ''}
        ${AA.can('player_heal') ? `<button class="btn sm soft" data-act="heal" data-id="${p.id}">Soin</button>` : ''}
        ${AA.can('player_teleport_here') ? `<button class="btn sm ghost" data-act="bring" data-id="${p.id}">Amener</button>` : ''}
        ${AA.can('player_spectate') ? `<button class="btn sm ghost" data-act="spectate" data-id="${p.id}">Spec</button>` : ''}
        ${AA.can('player_freeze') ? `<button class="btn sm ghost" data-act="freeze" data-id="${p.id}">Geler</button>` : ''}
      </div></div>`).join('');
  }

  async function refreshNear() {
    const el = $('#qnear');
    if (!el) return;
    const r = await AA.client('nearby', { radius: 50 });
    if (r.ok && !box.classList.contains('hidden')) el.innerHTML = nearHtml(r.data);
  }

  function render() {
    const s = AA.state;
    box.innerHTML = `
      <div class="quick-head">
        <img src="${AA.esc(AA.config.logo || '')}" alt="" style="width:2rem;height:2rem;object-fit:contain" onerror="this.remove()"/>
        <b>Menu rapide</b>
        ${AA.can('duty_toggle') ? `<button class="btn sm ${s.duty ? 'ok' : 'ghost'}" data-act="duty">${s.duty ? 'En service' : 'Hors service'}</button>` : ''}
        <button class="icon-btn" data-act="close">✕</button>
      </div>
      <div class="quick-body">
        <div class="toggles" id="qtools">${AA.toolsHtml(['noclip', 'godmode', 'invisible', 'tags', 'blips', 'coords'])}</div>
        <div class="section-title">Actions</div>
        <div class="actions">
          ${AA.can('self_teleport') ? '<button class="btn" data-act="waypoint">TP marqueur</button><button class="btn ghost" data-act="back">Position préc.</button>' : ''}
          ${AA.can('self_heal') ? '<button class="btn soft" data-act="self" data-t="heal">Me soigner</button><button class="btn soft" data-act="self" data-t="revive">Me réanimer</button>' : ''}
          ${AA.can('server_announce') ? '<button class="btn ghost" data-act="announce">Annonce</button>' : ''}
          ${AA.outfitEnabled() ? '<button class="btn ghost" data-act="outfit" data-outfit-btn>Tenue staff</button>' : ''}
          <button class="btn ghost" data-act="panel">Ouvrir le panel</button>
        </div>
        ${AA.canAny(['vehicle_spawn', 'vehicle_repair', 'vehicle_delete']) ? `<div class="section-title">Véhicule</div>
          ${AA.can('vehicle_spawn') ? '<div class="row nowrap" style="margin-bottom:.45rem"><input type="text" id="qmodel" placeholder="Modèle (ex. xk…)" list="qmodels"/><datalist id="qmodels"></datalist><button class="btn" data-act="spawn">Sortir</button></div>' : ''}
          <div class="actions">
            ${AA.can('vehicle_repair') ? '<button class="btn soft" data-act="veh" data-a="repair">Réparer</button><button class="btn ghost" data-act="veh" data-a="flip">Retourner</button>' : ''}
            ${AA.can('vehicle_delete') ? '<button class="btn bad-soft" data-act="vdel">Supprimer</button>' : ''}
          </div>` : ''}
        <div class="section-title">Joueurs proches</div>
        <div class="near" id="qnear"><div class="loading">…</div></div>
      </div>`;
    AA.bindTools($('#qtools'));
    AA.refreshOutfitButtons();
    const model = $('#qmodel');
    if (model) {
      model.addEventListener('keydown', (e) => { if (e.key === 'Enter') $('[data-act="spawn"]', box).click(); });
      AA.loadVehicles().then((list) => {
        const dl = $('#qmodels');
        if (dl) dl.innerHTML = list.map((v) => `<option value="${AA.esc(v.name)}">${AA.esc(v.label)}</option>`).join('');
      });
    }
    refreshNear();
  }

  AA.bind(box, {
    close: () => AA.post('close'),
    duty: () => AA.run('duty.toggle'),
    waypoint: () => AA.runClient('waypoint'),
    back: () => AA.run('self.teleport', { kind: 'back' }),
    self: (el) => AA.run('self.tool', { tool: el.dataset.t }),
    announce: () => AA.announceFlow(),
    outfit: () => AA.toggleOutfit(),
    panel: () => AA.switchMode('panel'),
    spawn: () => { const m = $('#qmodel').value.trim(); if (m) AA.runClient('vehicleSpawn', { model: m, close: true }); },
    veh: (el) => AA.runClient('vehicleLocal', { action: el.dataset.a }, 'Fait.'),
    vdel: () => AA.runClient('vehicleDelete', {}, 'Véhicule supprimé.'),
    profile: (el) => AA.switchMode('panel', { page: 'players', params: { targetId: Number(el.dataset.id) } }),
    revive: (el) => AA.run('player.revive', { targetId: Number(el.dataset.id) }, 'Réanimé.'),
    heal: (el) => AA.run('player.heal', { targetId: Number(el.dataset.id) }, 'Soigné.'),
    bring: (el) => AA.run('player.bring', { targetId: Number(el.dataset.id) }, 'Amené.'),
    spectate: (el) => AA.runClient('spectate', { targetId: Number(el.dataset.id) }),
    freeze: (el) => AA.run('player.freeze', { targetId: Number(el.dataset.id), state: true }, 'Gelé (dégèle depuis sa fiche).'),
  });

  return {
    open() {
      box.classList.remove('hidden');
      render();
      clearInterval(timer);
      timer = setInterval(refreshNear, 3000);
    },
    close() {
      box.classList.add('hidden');
      clearInterval(timer);
      timer = null;
    },
    refresh() { if (!box.classList.contains('hidden')) render(); },
    isOpen: () => !box.classList.contains('hidden'),
  };
})();
