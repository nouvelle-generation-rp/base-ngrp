'use strict';

AA.addPage({
  id: 'dev',
  label: 'Développeur',
  icon: 'code',
  perms: ['dev_tools'],
  async render(view) {
    const ctx = await AA.rpc('dev.context');
    const c = ctx.ok ? ctx.data : {};
    view.innerHTML = `
      <div class="grid g2">
        <div class="card"><h3>Ma position <span class="sp"></span><span class="muted small">mise à jour chaque seconde</span></h3>
          <div id="dcoords" class="mono" style="font-size:1rem;line-height:1.7"></div>
          <div class="actions" style="margin-top:.7rem" id="dcopy"></div>
        </div>
        <div class="card"><h3>Infos</h3>
          <dl class="kv">
            <dt>ID serveur</dt><dd>${AA.esc(c.id ?? '—')}</dd>
            <dt>Rang</dt><dd>${AA.esc(c.group ?? '—')}</dd>
            <dt>Routing bucket</dt><dd>${AA.esc(c.bucket ?? '—')}</dd>
            <dt>Identifiant</dt><dd class="mono">${AA.esc(c.identifier ?? '—')}</dd>
            <dt>License</dt><dd class="mono">${AA.esc(c.license ?? '—')}</dd>
          </dl>
          <div id="dveh" style="margin-top:.7rem"></div>
        </div>
      </div>`;
    const formats = {
      'vector3': (s) => `vector3(${s.x.toFixed(2)}, ${s.y.toFixed(2)}, ${s.z.toFixed(2)})`,
      'vector4': (s) => `vector4(${s.x.toFixed(2)}, ${s.y.toFixed(2)}, ${s.z.toFixed(2)}, ${s.h.toFixed(2)})`,
      'vec3': (s) => `vec3(${s.x.toFixed(2)}, ${s.y.toFixed(2)}, ${s.z.toFixed(2)})`,
      'vec4': (s) => `vec4(${s.x.toFixed(2)}, ${s.y.toFixed(2)}, ${s.z.toFixed(2)}, ${s.h.toFixed(2)})`,
      '{ x, y, z }': (s) => `{ x = ${s.x.toFixed(2)}, y = ${s.y.toFixed(2)}, z = ${s.z.toFixed(2)} }`,
      'JSON': (s) => JSON.stringify({ x: +s.x.toFixed(2), y: +s.y.toFixed(2), z: +s.z.toFixed(2), w: +s.h.toFixed(2) }),
      'Heading': (s) => s.h.toFixed(2),
    };
    let snap = null;
    $('#dcopy').innerHTML = Object.keys(formats).map((k) => `<button class="btn sm ghost" data-fmt="${AA.esc(k)}">${AA.esc(k)}</button>`).join('');
    $('#dcopy').addEventListener('click', (e) => {
      const b = e.target.closest('[data-fmt]');
      if (!b || !snap) return;
      AA.client('copy', { text: formats[b.dataset.fmt](snap) });
      AA.toast('Copié.', 'success');
    });
    const refresh = async () => {
      const r = await AA.client('snapshot');
      if (AA.page !== 'dev' || !r.ok) return;
      snap = r.data;
      $('#dcoords').innerHTML = `${AA.esc(formats.vector4(snap))}<div class="muted small">${AA.esc(snap.street || '')}${snap.zone ? ' · ' + AA.esc(snap.zone) : ''} · intérieur ${AA.esc(snap.interior)} · ped ${AA.esc(snap.model)}</div>`;
      $('#dveh').innerHTML = snap.vehicle ? `<div class="section-title">Véhicule</div><dl class="kv"><dt>Modèle</dt><dd>${AA.esc(snap.vehicle.name)} <span class="mono muted">${AA.esc(snap.vehicle.model)}</span></dd><dt>Plaque</dt><dd>${AA.esc(snap.vehicle.plate)}</dd><dt>Moteur · carrosserie</dt><dd>${AA.esc(snap.vehicle.engine)} · ${AA.esc(snap.vehicle.body)}</dd></dl>` : '';
    };
    await refresh();
    if (view.isConnected) AA.every(refresh, 1000);
  },
});
