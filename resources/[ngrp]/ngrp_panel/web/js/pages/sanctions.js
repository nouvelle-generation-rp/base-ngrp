'use strict';

(() => {
  let tab = 'bans';
  let search = '';
  let inactive = false;

  async function renderBans(box) {
    const r = await AA.rpc('ban.list', { search, inactive });
    if (AA.page !== 'sanctions' || tab !== 'bans') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    const rows = r.data;
    box.innerHTML = rows.length ? `<table class="table"><thead><tr><th>N°</th><th>Joueur</th><th>Raison</th><th>Par</th><th>Le</th><th>Fin</th><th></th></tr></thead><tbody>
      ${rows.map((b) => `<tr>
        <td>${b.id}</td>
        <td class="wrap"><b>${AA.esc(b.target_name || '—')}</b><div class="mono muted">${AA.esc(b.target_identifier)}</div></td>
        <td class="wrap">${AA.esc(b.reason)}</td>
        <td>${AA.esc(b.staff_name || '—')}</td>
        <td>${AA.date(b.created)}</td>
        <td>${b.permanent ? '<span class="badge bad">Définitif</span>' : (b.invalid ? '<span class="badge">sans durée</span>' : (b.expired ? '<span class="badge">terminé</span>' : AA.date(b.expires)))}${!inactive ? '' : (b.unban_staff ? `<div class="muted small">levé par ${AA.esc(b.unban_staff)}</div>` : '')}</td>
        <td>${!inactive && AA.can('player_unban') ? `<button class="btn sm ok" data-act="unban" data-id="${b.id}">Débannir</button>` : ''}
            ${AA.can('ban_delete') ? `<button class="btn sm bad" data-act="delban" data-id="${b.id}">Supprimer</button>` : ''}
            ${AA.can('player_info') ? `<button class="btn sm ghost" data-act="profile" data-ident="${AA.esc(b.target_identifier)}">Fiche</button>` : ''}</td>
      </tr>`).join('')}</tbody></table>` : `<div class="empty">${inactive ? 'Aucun ban levé.' : 'Aucun ban actif.'}</div>`;
  }

  async function renderJail(box) {
    const r = await AA.rpc('jail.list');
    if (AA.page !== 'sanctions' || tab !== 'jail') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    box.innerHTML = r.data.length ? `<table class="table"><thead><tr><th>Joueur</th><th>Raison</th><th>Par</th><th>Reste</th><th></th></tr></thead><tbody>
      ${r.data.map((j) => `<tr>
        <td><b>${AA.esc(j.name || '—')}</b> ${j.online ? `<span class="pid">${j.id}</span>` : '<span class="badge off">hors ligne</span>'}</td>
        <td class="wrap">${AA.esc(j.reason || '—')}</td><td>${AA.esc(j.staff_name || '—')}</td>
        <td>${AA.dur(j.remaining)} / ${AA.dur(j.total)}</td>
        <td>${AA.can('player_unjail') ? `<button class="btn sm ok" data-act="unjail" data-ident="${AA.esc(j.identifier)}" data-id="${j.id || ''}">Libérer</button>` : ''}</td>
      </tr>`).join('')}</tbody></table>` : '<div class="empty">Personne en prison.</div>';
  }

  function draw() {
    const box = $('#sbody');
    if (!box) return;
    box.innerHTML = '<div class="loading">Chargement…</div>';
    if (tab === 'bans') renderBans(box); else renderJail(box);
    $('#sfilters').classList.toggle('hidden', tab !== 'bans');
  }

  AA.addPage({
    id: 'sanctions',
    label: 'Sanctions',
    icon: 'gavel',
    perms: ['ban_list', 'player_unban', 'ban_delete', 'player_jail', 'player_unjail'],
    async render(view) {
      const tabs = [];
      if (AA.canAny(['ban_list', 'player_unban', 'ban_delete'])) tabs.push(['bans', 'Bans']);
      if (AA.canAny(['player_jail', 'player_unjail'])) tabs.push(['jail', 'Prison']);
      if (!tabs.some((t) => t[0] === tab)) tab = tabs[0][0];
      view.innerHTML = `
        <div class="tabs">${tabs.map(([k, l]) => `<button class="tab ${tab === k ? 'active' : ''}" data-tab="${k}">${l}</button>`).join('')}</div>
        <div class="row" id="sfilters" style="margin-bottom:.7rem">
          <input type="search" id="ssearch" class="grow" style="max-width:26rem" placeholder="Nom, identifiant, raison, n° de ban…" value="${AA.esc(search)}"/>
          <label class="check"><input type="checkbox" id="sinactive" ${inactive ? 'checked' : ''}/> Bans levés / terminés</label>
        </div>
        <div class="card" id="sbody"></div>`;
      $$('[data-tab]', view).forEach((t) => { t.onclick = () => { tab = t.dataset.tab; $$('[data-tab]', view).forEach((x) => x.classList.toggle('active', x === t)); draw(); }; });
      $('#ssearch').addEventListener('input', AA.debounce((e) => { search = e.target.value.trim(); draw(); }, 350));
      $('#sinactive').onchange = (e) => { inactive = e.target.checked; draw(); };
      AA.bind(view, {
        unban: async (el) => { if (await AA.confirm('Débannir', `Lever le ban n°${el.dataset.id} ?`)) AA.run('ban.remove', { banId: Number(el.dataset.id) }, 'Ban levé.').then(draw); },
        delban: async (el) => { if (await AA.confirm('Supprimer le ban', `Effacer définitivement le ban n°${el.dataset.id} ? Il disparaît de la liste et de l'historique.`, true)) AA.run('ban.delete', { banId: Number(el.dataset.id) }, 'Ban supprimé.').then(draw); },
        unjail: (el) => AA.run('jail.remove', { targetId: el.dataset.id ? Number(el.dataset.id) : null, identifier: el.dataset.ident }, 'Joueur libéré.').then(draw),
        profile: (el) => AA.go('players', { identifier: el.dataset.ident, tab: 'sanctions' }),
      });
      draw();
    },
  });
})();
