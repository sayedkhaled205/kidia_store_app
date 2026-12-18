// The released app fixes these slots. Preserve the legacy serialized layout
// for other consumers without offering edits that the shopper cannot see.
function showAccountToolbar(root) {
  const header = root.querySelector('[data-chrome-part="header"][data-page="account"]');
  if (!header) return;
  const composer = header.querySelector('.mobishop-chrome-composer:not(.mobishop-chrome-composer--collapsed)');
  if (!composer) return;
  const cart = header.querySelector('[data-item-section="cart"]');
  if (cart) cart.hidden = false;
  if (header.hasAttribute('data-account-toolbar')) return;
  header.setAttribute('data-account-toolbar', '');
  const styles = document.createElement('style');
  styles.textContent = [
    '[data-account-toolbar] :is(.mobishop-header-presets,.mobishop-chrome-layout,.mobishop-chrome-palette,.mobishop-chrome-reset),',
    '[data-account-toolbar] .mobishop-chrome-composer--collapsed .mobishop-chrome-composer__heading p,',
    '[data-account-toolbar] [data-item-section]:not([data-item-section="cart"]),',
    '[data-account-toolbar] :is([data-setting="row_2_position"],[data-setting="row_2_height"],[data-setting="row_merge"],[data-setting="show_count"]) { display:none!important }',
    '[data-account-toolbar] [data-item-section="cart"] { display:block!important }',
    '.wm-account-positions { display:flex; flex-wrap:wrap; gap:8px; align-items:center; padding:12px;',
    'border:1px solid #cbe2db; border-radius:12px; background:#f5fbf9; direction:ltr }',
    '.wm-account-positions button { color:#216957; font-weight:600; background:white; border:1px solid #badad1;',
    'border-radius:8px; padding:8px 12px; cursor:pointer }',
    '.wm-account-positions button:hover { background:#e2f2ee }',
    '.wm-account-positions button:last-child { margin-left:auto }'
  ].join('\n');
  header.appendChild(styles);
  const note = document.createElement('p');
  note.textContent = 'Account uses a fixed layout in both languages. Adjust spacing, header appearance and cart settings below.';
  const positions = document.createElement('div');
  positions.className = 'wm-account-positions';
  for (const [text, target] of [
    ['Settings + Language · Spacing', header.querySelector('[data-setting="icon_gap"]')],
    ['Cart settings', cart]
  ]) {
    if (!target) continue;
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = text;
    button.addEventListener('click', () => {
      for (let node = target; node && node !== header; node = node.parentNode) {
        if (node.tagName === 'DETAILS') node.open = true;
      }
      target.tabIndex = -1;
      target.focus({preventScroll:true});
      target.scrollIntoView({block:'center', behavior:'smooth'});
    });
    positions.appendChild(button);
  }
  composer.append(note, positions);
}
