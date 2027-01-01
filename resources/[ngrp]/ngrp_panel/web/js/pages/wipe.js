'use strict';

/** Wipe d'un personnage : deux confirmations + mot à taper. Renvoie true si fait. */
AA.wipeFlow = async (ref, name, online) => {
  const word = AA.config.wipeConfirm || 'WIPE';
  const step1 = await AA.modal({
    title: 'Wipe du personnage',
    danger: true,
    warning: 'Action irréversible.',
    html: `<p>Le personnage <b>${AA.esc(name)}</b> sera supprimé : compte, inventaire, véhicules, téléphone, apparence, licences…</p>
      <p class="muted small" style="margin-top:.5rem">${online ? 'Le joueur sera d\'abord expulsé, puis le personnage supprimé.' : 'Joueur hors ligne : suppression directe en base.'} Les bans, avertissements et notes du staff sont conservés.</p>`,
    confirm: 'Continuer',
  });
  if (!step1) return false;
  const step2 = await AA.modal({
    title: 'Confirmation finale',
    danger: true,
    fields: [{ name: 'confirm', label: `Tape ${word} pour confirmer`, required: true, max: 20 }],
    confirm: 'Wipe',
  });
  if (!step2) return false;
  if (step2.confirm !== word) { AA.toast(AA.err('confirm'), 'error'); return false; }
  AA.toast('Wipe en cours…', 'info');
  const r = await AA.run('wipe.run', { ...ref, confirm: step2.confirm }, 'Personnage wipe.');
  return r.ok;
};

(() => {
  let query = '';

  AA.addPage({
    id: 'wipe',
    label: 'Wipe',
    icon: 'trash',
    perms: ['player_wipe'],
    async render(view) {
      view.innerHTML = `
        <div class="card">
          <h3>Wipe d'un personnage</h3>
          <p class="muted small" style="margin-bottom:.6rem">Cherche le personnage (en ligne ou hors ligne, 2 lettres minimum pour la base).</p>
          <input type="search" id="wsearch" placeholder="Nom, prénom, identifiant (char1:…) ou ID" value="${AA.esc(query)}"/>
          <div id="wresults" style="margin-top:.7rem"></div>
        </div>`;
      const box = $('#wresults');
      const load = async () => {
        if (query.length < 2 && !/^\d+$/.test(query)) { box.innerHTML = '<div class="empty">Tape au moins 2 caractères.</div>'; return; }
        box.innerHTML = '<div class="loading">Recherche…</div>';
        const r = await AA.rpc('players.list', { query });
        if (AA.page !== 'wipe') return;
        const list = r.ok ? r.data.players : [];
        box.innerHTML = list.length ? `<table class="table"><tbody>${list.map((p) => `
          <tr><td>${p.online ? `<span class="pid">${p.id}</span>` : '<span class="pid off">—</span>'}</td><td><b>${AA.esc(p.name)}</b><div class="mono muted">${AA.esc(p.identifier)}</div></td>
          <td>${AA.esc(p.job || '')}</td><td>${AA.groupBadge(p.group)}</td>
          <td><button class="btn sm bad" data-act="wipe" data-id="${p.online ? p.id : ''}" data-ident="${AA.esc(p.identifier)}" data-name="${AA.esc(p.name)}" data-online="${p.online ? 1 : 0}">Wipe</button></td></tr>`).join('')}</tbody></table>` : '<div class="empty">Aucun personnage trouvé.</div>';
      };
      $('#wsearch').addEventListener('input', AA.debounce((e) => { query = e.target.value.trim(); load(); }, 350));
      AA.bind(view, {
        wipe: async (el) => {
          const ok = await AA.wipeFlow({ targetId: el.dataset.id ? Number(el.dataset.id) : null, identifier: el.dataset.ident }, el.dataset.name, el.dataset.online === '1');
          if (ok) load();
        },
      });
      load();
    },
  });
})();
