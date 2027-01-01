'use strict';

(() => {
  let page = 1;
  let action = '';
  let search = '';
  let actions = null;
  let rows = [];

  function detailsText(raw) {
    if (!raw) return '';
    try {
      const d = JSON.parse(raw);
      if (!d || typeof d !== 'object') return String(d);
      return Object.entries(d).map(([k, v]) => `${k.replace(/_/g, ' ')} : ${typeof v === 'object' ? JSON.stringify(v) : v}`).join(' · ');
    } catch (e) { return raw; }
  }

  async function load() {
    const box = $('#lbody');
    box.innerHTML = '<div class="loading">Chargement…</div>';
    const r = await AA.rpc('logs.list', { page, action, search });
    if (AA.page !== 'logs') return;
    if (!r.ok) { box.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
    rows = r.data.rows;
    box.innerHTML = rows.length ? `<table class="table"><thead><tr><th>Date</th><th>Action</th><th>Staff</th><th>Joueur</th><th>Détails</th></tr></thead><tbody>${rows.map((l) => `
      <tr><td style="white-space:nowrap">${AA.date(l.ts)}</td><td><span class="badge accent">${AA.esc(l.label)}</span></td>
      <td>${AA.esc(l.staff_name || '—')}</td><td>${AA.esc(l.target_name || '')}</td><td class="wrap small">${AA.esc(detailsText(l.details))}</td></tr>`).join('')}</tbody></table>` : '<div class="empty">Aucun log.</div>';
    $('#lpage').textContent = `Page ${r.data.page}`;
    $('#lprev').disabled = page <= 1;
    $('#lnext').disabled = !r.data.hasMore;
  }

  AA.addPage({
    id: 'logs',
    label: 'Logs',
    icon: 'list',
    perms: ['logs_view'],
    async render(view) {
      if (!actions) {
        const r = await AA.rpc('logs.actions');
        actions = r.ok ? r.data : [];
      }
      view.innerHTML = `
        <div class="row" style="margin-bottom:.7rem">
          <select id="laction" style="max-width:16rem"><option value="">Toutes les actions</option>${actions.map((a) => `<option value="${AA.esc(a.id)}" ${a.id === action ? 'selected' : ''}>${AA.esc(a.label)}</option>`).join('')}</select>
          <input type="search" id="lsearch" class="grow" style="max-width:26rem" placeholder="Staff, joueur, identifiant, détail…" value="${AA.esc(search)}"/>
          <span class="grow"></span>
          <button class="btn sm ghost" id="lprev">‹ Précédent</button><span class="muted small" id="lpage"></span><button class="btn sm ghost" id="lnext">Suivant ›</button>
        </div>
        <div class="card" id="lbody"></div>`;
      $('#laction').onchange = (e) => { action = e.target.value; page = 1; load(); };
      $('#lsearch').addEventListener('input', AA.debounce((e) => { search = e.target.value.trim(); page = 1; load(); }, 400));
      $('#lprev').onclick = () => { if (page > 1) { page -= 1; load(); } };
      $('#lnext').onclick = () => { page += 1; load(); };
      load();
    },
  });
})();
