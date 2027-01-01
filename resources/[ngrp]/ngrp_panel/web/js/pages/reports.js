'use strict';

(() => {
  let mode = 'open';
  let current = null;
  let reports = [];

  function itemHtml(r) {
    const status = r.status === 'claimed' ? `<span class="badge accent">Pris · ${AA.esc(r.claimedBy || '')}</span>` : (r.status === 'open' ? '<span class="badge bad">En attente</span>' : '<span class="badge">Fermé</span>');
    return `<button class="list-item ${current === r.id ? 'active' : ''}" data-id="${r.id}">
      <span class="pid">#${r.id}</span>
      <span class="main-text"><div class="name">${AA.esc(r.author || '?')} · ${AA.esc(r.category || '')}</div>
      <div class="sub">${AA.esc((r.message || '').slice(0, 90))}</div></span>
      <span style="display:flex;flex-direction:column;align-items:flex-end;gap:.2rem">${status}<span class="muted small">${AA.time(r.ts)}</span></span>
    </button>`;
  }

  // Après une action, la réponse ET l'événement du serveur rechargent la page presque en même temps :
  // le serveur refuse le deuxième appel (« too_fast »). On réessaie au lieu d'afficher du vide.
  const retryList = AA.debounce(() => { if (AA.page === 'reports') loadList(); }, 350);
  const retryDetail = AA.debounce(() => { if (AA.page === 'reports' && current) open(current); }, 200);

  async function loadList() {
    const r = await AA.rpc('reports.list', { closed: mode === 'closed' });
    if (AA.page !== 'reports') return;
    if (!r.ok && r.error === 'too_fast') return retryList();
    reports = r.ok ? r.data : [];
    const box = $('#rlist');
    if (box) box.innerHTML = reports.length ? reports.map(itemHtml).join('') : `<div class="empty">${mode === 'open' ? 'Aucun report en attente. 🎉' : 'Aucun report fermé.'}</div>`;
  }

  async function open(id) {
    const box = $('#rdetail');
    if (!box) return;
    // même report rafraîchi : pas d'écran de chargement, et la réponse en cours de frappe est gardée
    const same = current === id && !!$('#rchat');
    current = id;
    $$('#rlist .list-item').forEach((el) => el.classList.toggle('active', Number(el.dataset.id) === id));
    if (!same) box.innerHTML = '<div class="loading">Chargement…</div>';
    const r = await AA.rpc('reports.get', { id });
    if (AA.page !== 'reports' || current !== id) return;
    if (!r.ok && r.error === 'too_fast') return retryDetail();
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    const typing = same ? $('#rreply') : null;
    const draft = typing ? { text: typing.value, focus: document.activeElement === typing } : null;
    const d = r.data;
    const closed = d.status === 'closed';
    const manage = AA.can('reports_manage') && !closed;
    box.innerHTML = `
      <div class="phead">
        <div>
          <h2>Report #${d.id} · ${AA.esc(d.category || '')}</h2>
          <div class="row">
            <b>${AA.esc(d.author || '?')}</b>
            ${d.online ? `<span class="pid">${d.authorId}</span><span class="badge on">En ligne</span>` : '<span class="badge off">Hors ligne</span>'}
            <span class="muted small">${AA.date(d.ts)}</span>
            ${d.claimedBy ? `<span class="badge accent">Pris par ${AA.esc(d.claimedBy)}</span>` : ''}
            ${closed ? `<span class="badge">Fermé${d.closedBy ? ' par ' + AA.esc(d.closedBy) : ''}</span>` : ''}
          </div>
        </div>
      </div>
      <div class="row" style="margin-bottom:.7rem">
        ${manage && d.status === 'open' ? '<button class="btn" data-act="claim">Prendre en charge</button>' : ''}
        ${d.online && AA.can('player_teleport_to') ? '<button class="btn ghost" data-act="goto">Aller sur lui</button>' : ''}
        ${d.online && AA.can('player_teleport_here') ? '<button class="btn ghost" data-act="bring">L\'amener</button>' : ''}
        ${d.online && AA.can('player_spectate') ? '<button class="btn ghost" data-act="spectate">Spectate</button>' : ''}
        ${AA.can('player_info') ? '<button class="btn ghost" data-act="profile">Fiche joueur</button>' : ''}
        <span class="grow"></span>
        ${manage ? '<button class="btn bad-soft" data-act="close">Fermer le report</button>' : ''}
      </div>
      <div class="card" style="flex:1;display:flex;flex-direction:column;min-height:0">
        <div class="chat" id="rchat">
          <div class="msg"><div class="who">${AA.esc(d.author || '?')} · ${AA.time(d.ts)}</div><p>${AA.esc(d.message)}</p></div>
          ${(d.messages || []).map((m) => `<div class="msg ${m.staff ? 'staff' : ''}"><div class="who">${AA.esc(m.author || '?')}${m.staff ? ' (staff)' : ''} · ${AA.time(m.ts)}</div><p>${AA.esc(m.message)}</p></div>`).join('')}
        </div>
        ${manage ? '<div class="composer"><input type="text" id="rreply" maxlength="1000" placeholder="Répondre au joueur…"/><button class="btn" data-act="reply">Envoyer</button></div>' : ''}
      </div>`;
    box.dataset.author = d.authorIdentifier || '';
    box.dataset.authorId = d.authorId || '';
    const chat = $('#rchat');
    chat.scrollTop = chat.scrollHeight;
    const input = $('#rreply');
    if (!input) return;
    input.addEventListener('keydown', (e) => { if (e.key === 'Enter') $('[data-act="reply"]').click(); });
    if (draft) {
      input.value = draft.text;
      if (draft.focus) input.focus();
    }
  }

  const handlers = {
    claim: () => AA.run('reports.claim', { id: current }, 'Report pris en charge.').then(() => { loadList(); open(current); }),
    close: async () => { if (await AA.confirm('Fermer le report', `Fermer le report #${current} ?`)) AA.run('reports.close', { id: current }, 'Report fermé.').then(() => { current = null; loadList(); const box = $('#rdetail'); if (box) box.innerHTML = '<div class="empty">Report fermé.</div>'; }); },
    reply: async () => {
      const input = $('#rreply');
      const message = input && input.value.trim();
      if (!message) return;
      input.value = '';
      const r = await AA.run('reports.reply', { id: current, message });
      if (r.ok) open(current);
    },
    goto: () => AA.run('player.goto', { targetId: Number($('#rdetail').dataset.authorId) }),
    bring: () => AA.run('player.bring', { targetId: Number($('#rdetail').dataset.authorId) }, 'Joueur amené.'),
    spectate: () => AA.runClient('spectate', { targetId: Number($('#rdetail').dataset.authorId) }),
    profile: () => AA.go('players', { targetId: Number($('#rdetail').dataset.authorId) || null, identifier: $('#rdetail').dataset.author }),
  };

  AA.addPage({
    id: 'reports',
    label: 'Reports',
    icon: 'flag',
    perms: ['reports_view'],
    fill: true,
    async render(view, params) {
      view.innerHTML = `
        <div class="split">
          <div class="card">
            <div class="tabs" style="margin-bottom:.2rem">
              <button class="tab ${mode === 'open' ? 'active' : ''}" data-mode="open">En cours</button>
              <button class="tab ${mode === 'closed' ? 'active' : ''}" data-mode="closed">Fermés</button>
            </div>
            <div class="list" id="rlist"><div class="loading">Chargement…</div></div>
          </div>
          <div class="card detail" id="rdetail" style="display:flex;flex-direction:column"><div class="empty">Choisis un report.</div></div>
        </div>`;
      $$('[data-mode]', view).forEach((t) => { t.onclick = () => { mode = t.dataset.mode; $$('[data-mode]', view).forEach((x) => x.classList.toggle('active', x === t)); loadList(); }; });
      $('#rlist').addEventListener('click', (e) => { const it = e.target.closest('.list-item'); if (it) open(Number(it.dataset.id)); });
      AA.bind($('#rdetail'), handlers);
      await loadList();
      if (params.id) open(params.id);
      else if (current) open(current);
    },
    onReport(payload) {
      if (mode === 'open') loadList();
      if (payload.report && payload.report.id === current) open(current);
    },
  });
})();
