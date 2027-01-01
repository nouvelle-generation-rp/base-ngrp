'use strict';

AA.addPage({
  id: 'dashboard',
  label: 'Accueil',
  icon: 'home',
  perms: ['stats_view'],
  async render(view) {
    view.innerHTML = '<div class="loading">Chargement…</div>';

    const draw = async () => {
      const r = await AA.rpc('dashboard.get');
      if (AA.page !== 'dashboard') return;
      if (!r.ok) { view.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
      const d = r.data;
      const e = d.economy;
      const pct = d.maxPlayers ? Math.round((d.players / d.maxPlayers) * 100) : 0;
      view.innerHTML = `
        <div class="grid g4">
          <div class="stat accent"><span>Joueurs connectés</span><b>${d.players}<small> / ${d.maxPlayers}</small></b><small>${pct} % de remplissage</small></div>
          <div class="stat ok"><span>Staff en service</span><b>${d.staffDuty}<small> / ${d.staffOnline} en ligne</small></b><small>${AA.state.duty ? 'Tu es en service' : 'Tu es hors service'}</small></div>
          <div class="stat ${d.reports ? 'bad' : ''}"><span>Reports en attente</span><b>${d.reports}</b><small>${d.reports ? 'À traiter' : 'Rien en attente'}</small></div>
          <div class="stat"><span>Bans actifs · prison</span><b>${d.bans}<small> · ${d.jailed}</small></b><small>Serveur lancé depuis ${AA.dur(d.uptime)}</small></div>
        </div>
        <div class="grid g2" style="margin-top:.9rem">
          <div class="card"><h3>Fréquentation (24 h)</h3>${AA.sparkline(d.history)}</div>
          <div class="card">
            <h3>Économie <span class="sp"></span><span class="muted small">${e ? `calculée à ${AA.time(d.economyAt)}` : ''}</span></h3>
            ${e ? `<dl class="kv">
              <dt>Total en circulation</dt><dd>${AA.money(e.total)}</dd>
              <dt>Liquide</dt><dd>${AA.money(e.cash)}</dd>
              <dt>Banque</dt><dd>${AA.money(e.bank)}</dd>
              <dt>Argent sale</dt><dd>${AA.money(e.black)}</dd>
              <dt>Coffres des sociétés</dt><dd>${AA.money(e.society || 0)}</dd>
              <dt>Comptes annexes</dt><dd>${AA.money(e.personal || 0)}</dd>
              <dt>Personnages en base</dt><dd>${AA.short(e.characters)}</dd>
            </dl>` : '<p class="muted">Indisponible.</p>'}
          </div>
        </div>
        <div class="card" style="margin-top:.9rem">
          <h3>Raccourcis</h3>
          <div class="actions">
            ${AA.can('player_list') ? '<button class="btn soft" data-go="players">Joueurs</button>' : ''}
            ${AA.can('reports_view') ? '<button class="btn soft" data-go="reports">Reports</button>' : ''}
            ${AA.can('server_announce') ? '<button class="btn soft" data-act="announce">Annonce</button>' : ''}
            ${AA.can('self_noclip') ? '<button class="btn soft" data-go="tools">Outils staff</button>' : ''}
            ${AA.can('vehicle_spawn') ? '<button class="btn soft" data-go="vehicles">Véhicules</button>' : ''}
            ${AA.can('staff_view') ? '<button class="btn soft" data-go="staff">Staff</button>' : ''}
          </div>
        </div>`;
      $$('[data-go]', view).forEach((b) => { b.onclick = () => AA.go(b.dataset.go); });
      const ann = $('[data-act="announce"]', view);
      if (ann) ann.onclick = () => AA.announceFlow();
    };

    await draw();
    if (view.isConnected) AA.every(draw, 15000); // page changée entre-temps : pas de minuterie
  },
});

AA.announceFlow = async () => {
  const v = await AA.modal({
    title: 'Annonce à tout le serveur',
    fields: [
      { name: 'message', label: 'Message', type: 'textarea', required: true, max: 300 },
      { name: 'style', label: 'Affichage', type: 'select', value: 'banner', options: [{ value: 'banner', label: 'Bannière en haut de l\'écran' }, { value: 'notify', label: 'Notification' }] },
    ],
    confirm: 'Envoyer',
  });
  if (v) AA.run('server.announce', v, 'Annonce envoyée.');
};
