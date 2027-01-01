'use strict';

AA.TOOLS = [
  { id: 'noclip', label: 'Noclip', perm: 'self_noclip' },
  { id: 'godmode', label: 'Godmode', perm: 'self_godmode' },
  { id: 'invisible', label: 'Invisible', perm: 'self_invisible' },
  { id: 'tags', label: 'Noms et ID', perm: 'staff_player_tags' },
  { id: 'blips', label: 'Blips joueurs', perm: 'self_blips' },
  { id: 'coords', label: 'Coordonnées', perm: 'self_coords' },
  { id: 'nightvision', label: 'Vision nocturne', perm: 'self_vision' },
  { id: 'thermal', label: 'Vision thermique', perm: 'self_vision' },
  { id: 'superjump', label: 'Super saut', perm: 'self_powers' },
  { id: 'fastrun', label: 'Course rapide', perm: 'self_powers' },
  { id: 'stamina', label: 'Endurance infinie', perm: 'self_powers' },
];

AA.toolsHtml = (filter) => AA.TOOLS.filter((t) => AA.can(t.perm) && (!filter || filter.includes(t.id))).map((t) => `
  <div class="toggle ${AA.tools[t.id] ? 'on' : ''} ${AA.onDuty() ? '' : 'locked'}" data-tool="${t.id}"><span>${t.label}</span><span class="sw"></span></div>`).join('');

/** Clic sur un interrupteur d'outil (page Outils et menu rapide) */
AA.bindTools = (root) => {
  root.addEventListener('click', async (e) => {
    const el = e.target.closest('[data-tool]');
    if (!el) return;
    const tool = el.dataset.tool;
    const r = await AA.client('tool', { tool, enabled: !AA.tools[tool] });
    if (!r.ok) AA.toast(AA.err(r.error), 'error');
  });
};

AA.outfitEnabled = () => AA.can('staff_outfit') && (AA.config.staffOutfit || {}).enabled !== false;

/** Libellé des boutons « Tenue staff » selon ce que porte le personnage */
AA.refreshOutfitButtons = async () => {
  const btns = $$('[data-outfit-btn]');
  if (!btns.length) return;
  const r = await AA.client('outfitState');
  const wearing = r.ok && r.data.wearing;
  btns.forEach((b) => {
    b.textContent = wearing ? 'Retirer ma tenue staff' : 'Mettre ma tenue staff';
    b.classList.toggle('ok', !!wearing);
  });
  const txt = $('#toutfitTxt');
  if (txt) txt.textContent = wearing ? 'Tu portes ta tenue staff. La retirer remet tes vêtements d\'avant.' : 'La tenue de ton grade (homme / femme). Tes vêtements sont gardés et remis quand tu la retires.';
};

AA.toggleOutfit = async () => {
  const r = await AA.client('outfitToggle');
  if (!r.ok) AA.toast(AA.err(r.error), 'error');
  AA.refreshOutfitButtons();
};

AA.refreshToolToggles = () => {
  $$('[data-tool]').forEach((el) => el.classList.toggle('on', !!AA.tools[el.dataset.tool]));
};

(() => {
  async function places(box) {
    const r = await AA.rpc('places.list');
    if (AA.page !== 'tools') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    box.innerHTML = `<div class="actions">${r.data.map((p) => `
      <div class="row nowrap"><button class="btn ghost grow" data-act="place" data-x="${p.x}" data-y="${p.y}" data-z="${p.z}" data-w="${p.w}" data-label="${AA.esc(p.label)}" title="${p.by ? 'Ajouté par ' + AA.esc(p.by) : ''}">${AA.esc(p.label)}</button>
      ${!p.fixed && AA.can('teleports_manage') ? `<button class="icon-btn" data-act="placeDel" data-id="${p.id}" title="Supprimer">✕</button>` : ''}</div>`).join('')}</div>`;
  }

  AA.addPage({
    id: 'tools',
    label: 'Outils staff',
    icon: 'wand',
    perms: ['self_noclip', 'self_godmode', 'self_invisible', 'staff_player_tags', 'self_blips', 'self_vision', 'self_powers', 'self_heal', 'self_teleport', 'self_coords', 'staff_outfit'],
    async render(view) {
      view.innerHTML = `
        <div class="card"><h3>Outils <span class="sp"></span>${AA.onDuty() ? '' : '<span class="badge warn">Prends ton service pour les activer</span>'}</h3><div class="toggles" id="ttools">${AA.toolsHtml()}</div></div>
        <div class="grid g2" style="margin-top:.9rem">
          ${AA.can('self_heal') ? `<div class="card"><h3>Moi</h3><div class="actions">
            <button class="btn soft" data-act="self" data-t="heal">Me soigner</button>
            <button class="btn soft" data-act="self" data-t="revive">Me réanimer</button>
          </div></div>` : ''}
          ${AA.outfitEnabled() ? `<div class="card"><h3>Tenue staff</h3><p class="muted small" id="toutfitTxt" style="margin-bottom:.6rem">…</p>
            <div class="actions"><button class="btn" data-act="outfit" data-outfit-btn>Tenue staff</button></div></div>` : ''}
          ${AA.can('self_teleport') ? `<div class="card"><h3>Téléportation</h3>
            <div class="actions" style="margin-bottom:.6rem">
              <button class="btn" data-act="waypoint">Sur le marqueur</button>
              <button class="btn ghost" data-act="back">Position précédente</button>
            </div>
            <div class="row nowrap"><input type="text" id="tcoords" placeholder="x, y, z  (ou colle un vector3 / vector4)"/><button class="btn ghost" data-act="coords">Aller</button></div>
          </div>` : ''}
        </div>
        ${AA.can('self_teleport') ? `<div class="card"><h3>Lieux <span class="sp"></span>${AA.can('teleports_manage') ? '<button class="btn sm soft" data-act="placeAdd">Ajouter ma position</button>' : ''}</h3><div id="tplaces"><div class="loading">Chargement…</div></div></div>` : ''}`;

      AA.bindTools($('#ttools'));
      AA.refreshOutfitButtons();

      AA.bind(view, {
        self: (el) => AA.run('self.tool', { tool: el.dataset.t }, el.dataset.t === 'heal' ? 'Soigné.' : 'Réanimé.'),
        waypoint: () => AA.runClient('waypoint'),
        back: () => AA.run('self.teleport', { kind: 'back' }),
        outfit: () => AA.toggleOutfit(),
        coords: () => {
          const nums = ($('#tcoords').value.match(/-?\d+(\.\d+)?/g) || []).map(Number);
          if (nums.length < 2) return AA.toast('Coordonnées invalides.', 'error');
          AA.run('self.teleport', { x: nums[0], y: nums[1], z: nums.length > 2 ? nums[2] : null, w: nums[3] });
        },
        place: (el) => AA.run('self.teleport', { x: Number(el.dataset.x), y: Number(el.dataset.y), z: Number(el.dataset.z), w: Number(el.dataset.w), label: el.dataset.label }),
        placeAdd: async () => { const v = await AA.modal({ title: 'Nouveau lieu (ta position actuelle)', fields: [{ name: 'label', label: 'Nom du lieu', required: true, max: 64 }] }); if (v) AA.run('places.add', v, 'Lieu ajouté.').then(() => places($('#tplaces'))); },
        placeDel: async (el) => { if (await AA.confirm('Supprimer le lieu', 'Supprimer ce lieu ?')) AA.run('places.remove', { id: Number(el.dataset.id) }, 'Lieu supprimé.').then(() => places($('#tplaces'))); },
      });
      const box = $('#tplaces');
      if (box) places(box);
    },
    onTools() { AA.refreshToolToggles(); },
    onState() { AA.go('tools'); },
  });
})();
