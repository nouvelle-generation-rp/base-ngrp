'use strict';

(() => {
  let resources = [];
  let resFilter = '';
  let resStarted = true;

  function resHtml() {
    const q = resFilter.toLowerCase();
    const rows = resources.filter((r) => (!resStarted || r.state === 'started') && (!q || r.name.toLowerCase().includes(q)));
    if (!rows.length) return '<div class="empty">Aucune ressource.</div>';
    return `<table class="table"><thead><tr><th>Ressource</th><th>État</th><th></th></tr></thead><tbody>${rows.map((r) => `
      <tr><td class="mono">${AA.esc(r.name)}${r.version ? ` <span class="muted">${AA.esc(r.version)}</span>` : ''}${r.protected ? ' <span class="badge">protégée</span>' : ''}</td>
      <td><span class="badge ${r.state === 'started' ? 'ok' : (r.state === 'stopped' ? 'bad' : 'warn')}">${AA.esc(r.state)}</span></td>
      <td><div class="row nowrap">
        ${r.state !== 'started' ? `<button class="btn sm ok" data-act="res" data-a="start" data-name="${AA.esc(r.name)}">Démarrer</button>` : ''}
        ${r.state === 'started' && !r.protected ? `<button class="btn sm ghost" data-act="res" data-a="restart" data-name="${AA.esc(r.name)}">Redémarrer</button><button class="btn sm bad-soft" data-act="res" data-a="stop" data-name="${AA.esc(r.name)}">Arrêter</button>` : ''}
      </div></td></tr>`).join('')}</tbody></table>`;
  }

  async function loadResources() {
    const r = await AA.rpc('resources.list');
    if (AA.page !== 'server') return;
    resources = r.ok ? r.data : [];
    const box = $('#sres');
    if (box) box.innerHTML = resHtml();
    const count = $('#srescount');
    if (count) count.textContent = `${resources.filter((x) => x.state === 'started').length} démarrées / ${resources.length}`;
  }

  async function loadWeather() {
    const box = $('#sweather');
    if (!box) return;
    const r = await AA.rpc('weather.get');
    if (AA.page !== 'server') return;
    if (!r.ok || !r.data.available) { box.innerHTML = '<p class="muted">ps_meteo n\'est pas démarré.</p>'; return; }
    const w = r.data;
    box.innerHTML = `
      <dl class="kv" style="margin-bottom:.7rem"><dt>Météo actuelle</dt><dd>${AA.esc(w.weather || '—')}</dd><dt>Heure</dt><dd>${String(w.hours ?? '—').padStart(2, '0')}:${String(w.mins ?? '0').padStart(2, '0')}</dd><dt>Blackout</dt><dd>${w.blackout ? 'Oui' : 'Non'}</dd></dl>
      ${AA.can('server_weather') ? `<div class="row nowrap" style="margin-bottom:.5rem"><select id="sw">${w.types.map((t) => `<option ${t === w.weather ? 'selected' : ''}>${AA.esc(t)}</option>`).join('')}</select><button class="btn" data-act="weather">Appliquer</button></div>` : ''}
      ${AA.can('server_time') ? `<div class="row nowrap" style="margin-bottom:.5rem"><input type="number" id="sh" min="0" max="23" value="${w.hours ?? 12}" style="max-width:6rem"/><span>h</span><input type="number" id="sm" min="0" max="59" value="${w.mins ?? 0}" style="max-width:6rem"/><span>min</span><button class="btn" data-act="time">Changer l'heure</button></div>` : ''}
      ${AA.can('server_blackout') ? `<button class="btn ${w.blackout ? 'ok' : 'warn'}" data-act="blackout" data-state="${w.blackout ? 0 : 1}">${w.blackout ? 'Couper le blackout' : 'Lancer un blackout'}</button>` : ''}`;
  }

  AA.addPage({
    id: 'server',
    label: 'Serveur',
    icon: 'server',
    perms: ['server_announce', 'server_weather', 'server_time', 'server_blackout', 'server_resources', 'server_console', 'server_kickall'],
    async render(view) {
      view.innerHTML = `
        <div class="grid g2">
          ${AA.can('server_announce') ? `<div class="card"><h3>Annonce</h3>
            <textarea id="sann" maxlength="300" placeholder="Message pour tous les joueurs"></textarea>
            <div class="row" style="margin-top:.6rem"><select id="sannstyle" style="max-width:18rem"><option value="banner">Bannière en haut de l'écran</option><option value="notify">Notification</option></select><button class="btn" data-act="announce">Envoyer</button></div>
          </div>` : ''}
          ${AA.canAny(['server_weather', 'server_time', 'server_blackout']) ? '<div class="card"><h3>Météo et heure</h3><div id="sweather"><div class="loading">Chargement…</div></div></div>' : ''}
        </div>
        ${AA.can('server_resources') ? `<div class="card"><h3>Ressources <span class="sp"></span><span class="muted small" id="srescount"></span></h3>
          <div class="row" style="margin-bottom:.6rem"><input type="search" id="sresq" class="grow" style="max-width:24rem" placeholder="Filtrer…"/>
          <label class="check"><input type="checkbox" id="sresstarted" ${resStarted ? 'checked' : ''}/> Démarrées seulement</label>
          <button class="btn sm ghost" data-act="resRefresh">↻</button></div>
          <div id="sres" style="max-height:24rem;overflow-y:auto"><div class="loading">Chargement…</div></div></div>` : ''}
        <div class="grid g2">
          ${AA.can('server_console') ? `<div class="card"><h3>Commande console</h3><p class="muted small" style="margin-bottom:.5rem">Exécutée sur le serveur comme dans la console txAdmin.</p>
            <div class="row nowrap"><input type="text" id="scmd" class="mono" placeholder="ex. ensure ma_ressource"/><button class="btn" data-act="console">Exécuter</button></div></div>` : ''}
          ${AA.can('server_kickall') ? `<div class="card"><h3>Expulser tout le monde</h3><p class="muted small" style="margin-bottom:.5rem">Avant un redémarrage. Le staff de rang supérieur ou égal n'est pas expulsé.</p>
            <div class="row nowrap"><input type="text" id="skick" placeholder="Raison (ex. Redémarrage du serveur)"/><button class="btn bad" data-act="kickall">Expulser</button></div></div>` : ''}
        </div>`;

      const q = $('#sresq');
      if (q) q.addEventListener('input', (e) => { resFilter = e.target.value.trim(); $('#sres').innerHTML = resHtml(); });
      const started = $('#sresstarted');
      if (started) started.onchange = (e) => { resStarted = e.target.checked; $('#sres').innerHTML = resHtml(); };
      const cmd = $('#scmd');
      if (cmd) cmd.addEventListener('keydown', (e) => { if (e.key === 'Enter') $('[data-act="console"]').click(); });

      AA.bind(view, {
        announce: async () => { const m = $('#sann').value.trim(); if (!m) return; const r = await AA.run('server.announce', { message: m, style: $('#sannstyle').value }, 'Annonce envoyée.'); if (r.ok) $('#sann').value = ''; },
        weather: () => AA.run('weather.set', { weather: $('#sw').value }, 'Météo changée.').then(loadWeather),
        time: () => AA.run('time.set', { hours: Number($('#sh').value), mins: Number($('#sm').value) }, 'Heure changée.').then(loadWeather),
        blackout: (el) => AA.run('blackout.set', { state: el.dataset.state === '1' }, 'Fait.').then(loadWeather),
        resRefresh: loadResources,
        res: async (el) => {
          const labels = { start: 'Démarrer', stop: 'Arrêter', restart: 'Redémarrer' };
          if (el.dataset.a !== 'start' && !(await AA.confirm(labels[el.dataset.a], `${labels[el.dataset.a]} ${el.dataset.name} ?`, el.dataset.a === 'stop'))) return;
          const r = await AA.run('resources.action', { name: el.dataset.name, action: el.dataset.a }, 'Fait.');
          if (r.ok) setTimeout(loadResources, 1200);
        },
        console: async () => { const c = $('#scmd').value.trim(); if (!c) return; if (await AA.confirm('Commande console', c)) { const r = await AA.run('server.console', { command: c }, 'Commande exécutée.'); if (r.ok) $('#scmd').value = ''; } },
        kickall: async () => { const reason = $('#skick').value.trim(); if (await AA.confirm('Expulser tout le monde', 'Expulser tous les joueurs connectés ?', true)) AA.run('server.kickall', { reason }).then((r) => { if (r.ok) AA.toast(`${r.data.count} joueur(s) expulsé(s).`, 'success'); }); },
      });
      loadWeather();
      if (AA.can('server_resources')) loadResources();
    },
  });
})();
