/* Loaded before the editor frame. Use only the store verified by its parent. */
const WooConnect = (() => {
  function plan(raw, ar) {
    const value = String(raw ?? '').trim();
    if (!value || /^(?:[-–—]+|null|undefined|none|n\/a)$/i.test(value) ||
        /\uFFFD|(?:â|Ã|Â|€)[\u0080-\u00ff\u2000-\u2122]|^(?:[€âÃÂ¢¬Í¡\u0080-\u00bf\s]+)$/.test(value)) {
      return ar ? 'لم يتم اختيار باقة' : 'No plan selected';
    }
    return value.replace(/_/g, ' ').replace(/^./, first => first.toUpperCase());
  }
  function bind(root, id) {
    const link = root.querySelector('.mobishop-customer-journey a.button-hero') ||
      Array.from(root.querySelectorAll('a,button')).find(n => /^Connect (website|store)$/.test(n.textContent.trim()));
    if (!link) return;
    link.removeAttribute('href');
    if (!/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(id || '')) {
      link.setAttribute('aria-disabled', 'true');
      return;
    }
    link.removeAttribute('aria-disabled');
    link.textContent = 'Connect store';
    link.href = '/account/stores/' + id + '/connect';
    link.target = '_blank';
    link.rel = 'noopener noreferrer';
  }
  function category(layout, values) {
    if (Object.hasOwn(values, 'category_element_enabled')) {
      const flags = [].concat(values.category_element_enabled);
      layout.settings = {...layout.settings, category_element_enabled:
        ['1', 'on', 'yes', 'true'].includes(String(flags[flags.length - 1]).toLowerCase())};
    }
  }
  return {plan, bind, category};
})();
