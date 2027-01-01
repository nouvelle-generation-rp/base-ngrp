'use strict';

AA.addPage({
  id: 'society',
  label: 'Sociétés',
  icon: 'bank',
  perms: ['society_manage'],
  async render(view) {
    const draw = async () => {
      const r = await AA.rpc('society.list');
      if (AA.page !== 'society') return;
      if (!r.ok) { view.innerHTML = `<div class="empty">${AA.esc(AA.err(r.error))}</div>`; return; }
      const total = r.data.reduce((s, x) => s + (Number(x.money) || 0), 0);
      view.innerHTML = `<div class="card"><h3>Comptes des sociétés <span class="sp"></span><span class="muted small">Total : ${AA.money(total)}</span></h3>
        ${r.data.length ? `<table class="table"><thead><tr><th>Société</th><th>Compte</th><th>Solde</th><th></th></tr></thead><tbody>${r.data.map((s) => `
          <tr><td><b>${AA.esc(s.label)}</b></td><td class="mono muted">${AA.esc(s.name)}</td><td><b>${AA.money(s.money)}</b></td>
          <td><div class="row nowrap"><button class="btn sm ok" data-act="tx" data-a="deposit" data-name="${AA.esc(s.name)}" data-label="${AA.esc(s.label)}">Déposer</button>
          <button class="btn sm warn" data-act="tx" data-a="withdraw" data-name="${AA.esc(s.name)}" data-label="${AA.esc(s.label)}">Retirer</button></div></td></tr>`).join('')}</tbody></table>` : '<div class="empty">Aucune société trouvée.</div>'}</div>`;
    };
    AA.bind(view, {
      tx: async (el) => {
        const deposit = el.dataset.a === 'deposit';
        const v = await AA.modal({ title: `${deposit ? 'Dépôt sur' : 'Retrait de'} ${el.dataset.label}`, fields: [{ name: 'amount', label: 'Montant', type: 'number', min: 1, required: true }], confirm: deposit ? 'Déposer' : 'Retirer' });
        if (v) AA.run('society.transaction', { name: el.dataset.name, action: el.dataset.a, amount: v.amount }, deposit ? 'Dépôt effectué.' : 'Retrait effectué.').then((r) => { if (r.ok) draw(); });
      },
    });
    await draw();
  },
});
