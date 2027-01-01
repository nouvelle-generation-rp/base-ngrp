'use strict';

/** Fenêtre /report des joueurs */
AA.Report = (() => {
  const box = $('#reportWin');
  let report = null;
  let categories = [];

  function statusBadge(r) {
    if (r.status === 'claimed') return `<span class="badge accent">Pris en charge par ${AA.esc(r.claimedBy || 'le staff')}</span>`;
    if (r.status === 'closed') return '<span class="badge">Fermé</span>';
    return '<span class="badge warn">En attente du staff</span>';
  }

  function render() {
    // une réponse du staff redessine la fenêtre : on garde ce que le joueur était en train d'écrire
    const typing = $('#rinput', box);
    const draft = typing ? typing.value : '';
    const head =`<div class="quick-head"><img src="${AA.esc(AA.config.logo || '')}" alt="" style="width:2rem;height:2rem;object-fit:contain" onerror="this.remove()"/><b>Contacter le staff</b><button class="icon-btn" data-act="close">✕</button></div>`;
    if (!report) {
      box.innerHTML = `${head}<div class="quick-body">
        <p class="muted" style="margin-bottom:.8rem">Explique ton problème : un membre du staff te répondra ici dès que possible.</p>
        <label class="field">Catégorie<select id="rcat">${categories.map((c) => `<option>${AA.esc(c)}</option>`).join('')}</select></label>
        <label class="field">Message<textarea id="rmsg" maxlength="${AA.config.reportMax || 500}" style="min-height:9rem" placeholder="Que se passe-t-il ?"></textarea></label>
        <div class="row" style="margin-top:.8rem;justify-content:flex-end"><button class="btn ghost" data-act="close">Annuler</button><button class="btn" data-act="send">Envoyer</button></div>
      </div>`;
      setTimeout(() => { const t = $('#rmsg'); if (t) t.focus(); }, 30);
      return;
    }
    const msgs = (report.messages || []).map((m) => `<div class="msg ${m.staff ? '' : 'me'}"><div class="who">${AA.esc(m.staff ? `${m.author} (staff)` : 'Toi')} · ${AA.time(m.ts)}</div><p>${AA.esc(m.message)}</p></div>`).join('');
    box.innerHTML = `${head}<div class="quick-body">
      <div class="row" style="justify-content:space-between;margin-bottom:.6rem"><b>Report #${report.id} · ${AA.esc(report.category || '')}</b>${statusBadge(report)}</div>
      <div class="card" style="flex:1;display:flex;flex-direction:column;min-height:0">
        <div class="chat" id="rconv"><div class="msg me"><div class="who">Toi · ${AA.time(report.ts)}</div><p>${AA.esc(report.message)}</p></div>${msgs}</div>
        <div class="composer"><input type="text" id="rinput" maxlength="${AA.config.reportMax || 500}" placeholder="Ta réponse…"/><button class="btn" data-act="reply">Envoyer</button></div>
      </div>
      <div class="row" style="margin-top:.6rem;justify-content:space-between"><span class="muted small">Tu peux fermer cette fenêtre : tu seras prévenu des réponses.</span><button class="btn sm bad-soft" data-act="closeReport">Clore mon report</button></div>
    </div>`;
    const conv = $('#rconv');
    conv.scrollTop = conv.scrollHeight;
    const input = $('#rinput');
    input.value = draft;
    input.addEventListener('keydown', (e) => { if (e.key === 'Enter') $('[data-act="reply"]', box).click(); });
    input.focus();
  }

  AA.bind(box, {
    close: () => AA.post('close'),
    send: async () => {
      const message = $('#rmsg').value.trim();
      if (message.length < 3) return AA.toast('Écris un message un peu plus long.', 'error');
      const r = await AA.run('report.create', { category: $('#rcat').value, message }, 'Report envoyé au staff.');
      if (r.ok) { report = r.data; render(); }
    },
    reply: async () => {
      const input = $('#rinput');
      const message = input.value.trim();
      if (!message) return;
      input.value = '';
      const r = await AA.run('report.reply', { message });
      if (r.ok) { report = r.data; render(); }
    },
    closeReport: async () => {
      if (!(await AA.confirm('Clore le report', 'Ton problème est réglé ?'))) return;
      const r = await AA.run('report.closeMine', {}, 'Report clos. Merci !');
      if (r.ok) { report = null; AA.post('close'); }
    },
  });

  return {
    async open() {
      box.classList.remove('hidden');
      box.innerHTML = '<div class="loading">Chargement…</div>';
      const r = await AA.rpc('report.mine');
      if (!r.ok) { AA.toast(AA.err(r.error), 'error'); AA.post('close'); return; }
      report = r.data.report || null;
      categories = r.data.categories || AA.config.reportCategories || [];
      render();
    },
    close() { box.classList.add('hidden'); },
    update(data, event) {
      if (event === 'closed') report = null;
      else if (data) report = data;
      if (!box.classList.contains('hidden')) {
        if (event === 'closed') { AA.toast('Ton report a été fermé par le staff.', 'info'); }
        render();
      }
    },
  };
})();
