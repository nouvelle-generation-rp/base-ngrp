'use strict';

(() => {
  const app = $('#app');
  const nav = $('#nav');
  let current = null;
  let pendingShot = null;

  // Thème -----------------------------------------------------------------------
  const applyTheme = (t) => document.documentElement.setAttribute('data-theme', t);
  applyTheme(AA.storage.get('theme', 'dark'));
  $('#themeBtn').onclick = () => {
    const next = document.documentElement.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
    applyTheme(next);
    AA.storage.set('theme', next);
  };

  // Navigation ------------------------------------------------------------------
  const visible = () => AA.pages.filter((p) => !p.perms || AA.canAny(p.perms));

  function buildNav() {
    nav.innerHTML = visible().map((p) => `
      <button class="nav-item ${AA.page === p.id ? 'active' : ''}" data-page="${p.id}">
        ${AA.icon(p.icon)}<span>${AA.esc(p.label)}</span>
        ${p.id === 'reports' && AA.openReports > 0 ? `<span class="badge count">${AA.openReports}</span>` : ''}
      </button>`).join('');
  }
  nav.addEventListener('click', (e) => {
    const b = e.target.closest('[data-page]');
    if (b) AA.go(b.dataset.page);
  });

  AA.go = async (id, params) => {
    const def = AA.pages.find((p) => p.id === id && (!p.perms || AA.canAny(p.perms))) || visible()[0];
    if (!def) return;
    if (current && current.leave) current.leave();
    AA.clearTimers();
    AA.closeModal();
    AA.page = def.id;
    current = def;
    $('#title').textContent = def.label;
    $('#topRight').innerHTML = '';
    // Nouvel élément à chaque page : aucun écouteur de l'ancienne page ne reste accroché
    const old = $('#view');
    const view = old.cloneNode(false);
    view.className = `view${def.fill ? ' fill' : ''}`;
    old.replaceWith(view);
    view.innerHTML = '<div class="loading">Chargement…</div>';
    buildNav();
    AA.storage.set('lastPage', def.id);
    try {
      await def.render(view, params || {});
    } catch (err) {
      console.error('[aa_admin]', def.id, err);
      view.innerHTML = '<div class="empty">Erreur dans cette page (F8 pour le détail).</div>';
    }
  };

  // Service -----------------------------------------------------------------------
  function updateDuty() {
    const s = AA.state;
    const btn = $('#dutyBtn');
    btn.classList.toggle('on', !!s.duty);
    btn.classList.toggle('hidden', !AA.can('duty_toggle'));
    $('#dutyText').textContent = s.duty ? 'En service' : 'Hors service';
    const role = $('#brandRole');
    const g = AA.group(s.group);
    role.textContent = s.groupLabel || g.label || '';
    role.style.color = g.color || '';
  }
  $('#dutyBtn').onclick = () => AA.run('duty.toggle');
  $('#closeBtn').onclick = () => AA.post('close');

  // L'image vient du jeu du joueur ciblé : seule une vraie image en base64 est mise dans la page
  const IMAGE_DATA = /^data:image\/[a-z]+;base64,[a-z0-9+/=]+$/i;

  function showShot() {
    if (!pendingShot || app.classList.contains('hidden')) return;
    const shot = pendingShot;
    pendingShot = null;
    const html = IMAGE_DATA.test(shot.data) ? `<img class="shot" src="${shot.data}" alt=""/>` : '<div class="empty">Image refusée : format invalide.</div>';
    AA.modal({ title: `Capture d'écran · ${shot.name}`, html, confirm: false, wide: true });
  }

  // Changement de mode depuis l'interface (menu rapide → panel)
  AA.switchMode = (mode, opts = {}) => {
    AA.Quick.close();
    AA.Report.close();
    if (mode === 'panel') {
      app.classList.remove('hidden');
      AA.mode = 'panel';
      AA.post('mode', { mode });
      AA.go(opts.page || AA.storage.get('lastPage', 'dashboard'), opts.params);
    }
  };

  function open(msg) {
    AA.state = msg.state || AA.state;
    AA.config = msg.config || AA.config;
    AA.config.groups = AA.state.groups || AA.config.groups || [];
    AA.myId = msg.myId;
    AA.tools = msg.tools || {};
    AA.mode = msg.mode;
    AA.Quick.close();
    AA.Report.close();
    app.classList.add('hidden');

    if (msg.mode === 'report') { AA.Report.open(); return; }
    if (msg.mode === 'quick') { AA.Quick.open(); return; }

    $('#brandName').textContent = AA.config.serverName || 'Admin';
    const logo = $('#logo');
    logo.src = AA.config.logo || '';
    logo.onerror = () => { logo.style.visibility = 'hidden'; };
    updateDuty();
    app.classList.remove('hidden');
    const extra = msg.extra || {};
    AA.go(extra.page || AA.storage.get('lastPage', 'dashboard'), extra.params);
    if (AA.can('reports_view')) {
      AA.rpc('reports.list', {}).then((r) => {
        if (r.ok) { AA.openReports = r.data.filter((x) => x.status === 'open').length; buildNav(); }
      });
    }
    setTimeout(showShot, 300);
  }

  function close() {
    if (current && current.leave) current.leave();
    AA.clearTimers();
    AA.closeModal();
    app.classList.add('hidden');
    AA.Quick.close();
    AA.Report.close();
    AA.mode = null;
  }

  // Messages du jeu ----------------------------------------------------------------
  let bannerTimer = null;

  window.addEventListener('message', (e) => {
    const msg = e.data || {};
    switch (msg.action) {
      case 'open': open(msg); break;
      case 'close': close(); break;
      case 'state': {
        const before = JSON.stringify(AA.state.perms || {}) + AA.state.duty;
        AA.state = msg.state || { staff: false };
        if (AA.state.groups) AA.config.groups = AA.state.groups;
        if (!AA.state.staff) $('#hudCounter').classList.add('hidden');
        updateDuty();
        if (!app.classList.contains('hidden')) {
          buildNav();
          if (before !== JSON.stringify(AA.state.perms || {}) + AA.state.duty && current && current.onState) current.onState();
          if (current && current.perms && !AA.canAny(current.perms)) AA.go('dashboard');
        }
        AA.Quick.refresh();
        break;
      }
      case 'tools':
        AA.tools = msg.tools || {};
        AA.refreshToolToggles();
        break;
      case 'reportEvent': {
        const p = msg.payload || {};
        if (typeof p.openCount === 'number') { AA.openReports = p.openCount; if (!app.classList.contains('hidden')) buildNav(); }
        if (current && current.onReport && !app.classList.contains('hidden')) current.onReport(p);
        break;
      }
      case 'myReport': AA.Report.update(msg.report, msg.event); break;
      case 'reportCounter': {
        const el = $('#hudCounter');
        const n = Number(msg.count) || 0;
        el.innerHTML = `📩 <b>${n}</b> report${n > 1 ? 's' : ''} en attente <span style="opacity:.6">· /${AA.esc(msg.command || 'admin')}</span>`;
        el.classList.toggle('hidden', n <= 0);
        break;
      }
      case 'reportPopup': {
        const r = msg.report || {};
        AA.notify({
          type: 'report',
          title: `Nouveau report #${r.id}${r.category ? ' · ' + r.category : ''}`,
          message: String(r.message || '').slice(0, 220),
          fields: [
            { label: 'Joueur', value: `${r.author || '?'}${r.authorId ? ` (ID ${r.authorId})` : ''}` },
            { label: 'Répondre', value: `/${msg.command || 'admin'} → Reports` },
          ],
        });
        break;
      }
      case 'notify': AA.notify(msg.data); break;
      case 'staffChat':
        if (current && current.onStaffChat && !app.classList.contains('hidden')) current.onStaffChat(msg.entry);
        else if (!app.classList.contains('hidden') && msg.entry && msg.entry.id !== AA.myId) AA.toast(`${msg.entry.name} : ${msg.entry.message}`, 'info', 6000);
        break;
      case 'screenshot':
        pendingShot = { name: msg.name, data: String(msg.data || '') };
        showShot();
        break;
      case 'announce': {
        const banner = $('#banner');
        $('#bannerTitle').textContent = msg.title || 'Annonce';
        $('#bannerText').textContent = msg.message || '';
        banner.classList.remove('hidden');
        clearTimeout(bannerTimer);
        bannerTimer = setTimeout(() => banner.classList.add('hidden'), msg.duration || 12000);
        break;
      }
      default: break;
    }
  });

  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    if (AA.modalOpen()) { AA.closeModal(); return; }
    if (AA.mode) AA.post('close');
  });
})();
