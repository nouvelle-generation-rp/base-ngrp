'use strict';

// Les fenêtres demandées par le jeu (menu en visant, message du staff).
window.addEventListener('message', async (e) => {
  const msg = e.data || {};
  if (msg.action !== 'zexDialog') return;
  const fields = Array.isArray(msg.fields) ? msg.fields : [];
  const result = await AA.modal({
    title: msg.title || 'Staff',
    html: msg.text ? `<p style="white-space:pre-line">${AA.esc(msg.text)}</p>` : '',
    fields,
    cancel: msg.cancel,
    confirm: msg.confirm,
  });
  AA.post('zexDialog', { id: msg.id, result: result || false });
});

// Outil staff « Coordonnées » : affichées ici plutôt que redessinées par le jeu à chaque image.
(() => {
  let box;
  window.addEventListener('message', (event) => {
    const data = event.data || {};
    if (data.action !== 'coordsText') return;
    if (!box) {
      box = document.createElement('div');
      box.style.cssText = 'position:fixed;top:12px;left:50%;transform:translateX(-50%);padding:6px 14px;border-radius:8px;background:rgba(12,15,20,.78);color:#fff;font:600 14px/1.3 Segoe UI,sans-serif;white-space:pre;pointer-events:none;z-index:50';
      document.body.append(box);
    }
    box.textContent = data.text || '';
    box.style.display = data.text ? 'block' : 'none';
  });
})();
