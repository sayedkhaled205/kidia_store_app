/* Home headings use optional translations; the original heading remains the fallback. */
(function (scope) {
  'use strict';
  if (scope.KidiaHomeHeadings?.version === 2) {
    if (typeof module !== 'undefined' && module.exports) module.exports = scope.KidiaHomeHeadings;
    return;
  }
  const roots = new WeakMap();
  const records = new WeakMap();
  const baseName = /^(blocks\[[^\]]+\]\[settings\])\[(title|subtitle)\]$/;
  const translatedName = /^(blocks\[[^\]]+\]\[settings\])\[(title|subtitle)_(ar|en)\]$/;
  const languages = [['ar', 'Arabic'], ['en', 'English']];
  const arabic = /[\u0600-\u06ff\u0750-\u077f\u08a0-\u08ff\ufb50-\ufdff\ufe70-\ufeff]/;

  function bases(root) {
    return Array.from(root.querySelectorAll('input[name],textarea[name]')).filter(base =>
      baseName.test(base.name) && base.closest('.mobishop-builder-block'));
  }
  function group(base) {
    const match = baseName.exec(base.name), card = base.closest('.mobishop-builder-block');
    if (!match || !card) return null;
    return {key:match[2], card, fields:Object.fromEntries(languages.map(([code]) => [code,
      Array.from(card.querySelectorAll('input[name],textarea[name]')).find(field => field.name === match[1] + '[' + match[2] + '_' + code + ']')]))};
  }
  function seed(base, state, explicit) {
    if (state.initialized.has(base)) return;
    const record = records.get(base), info = group(base);
    if (!record || !info) return;
    // Migration only: do not infer a translation from the editor/store language.
    record.primary = arabic.test(base.value) ? 'ar' : 'en';
    const target = info.fields[record.primary];
    if (base.value.trim() && target && !target.value.trim() && !explicit.has(target.name)) {
      target.value = base.value;
      record.automatic.set(target, target.value);
    }
    state.initialized.add(base);
    validity(base);
  }
  function validity(base) {
    const info = group(base);
    if (!info) return;
    const enabled = info.card.querySelector('input[name$="[enabled]"][type="checkbox"]');
    const required = info.key === 'title' && info.card.dataset.type === 'section_header' && (!enabled || enabled.checked);
    const message = required && !base.value.trim() ? 'Enter a title in Arabic or English.' : '';
    // The scalar is hidden. Any required constraint belongs on a visible control.
    if (info.fields.ar) info.fields.ar.setCustomValidity(message);
  }
  function refresh(root) {
    const state = roots.get(root);
    bases(root).forEach(base => {
      const match = baseName.exec(base.name), card = base.closest('.mobishop-builder-block');
      const anchor = base.closest('.mobishop-builder-field') || base.closest('label');
      if (!anchor || !card.contains(anchor)) return;
      if (!records.has(base)) records.set(base, {primary:'en', automatic:new Map()});
      anchor.hidden = true;
      anchor.style.display = 'none';
      base.required = false;
      if (base.tagName === 'INPUT') base.type = 'hidden';
      let after = anchor;
      for (const [code, language] of languages) {
        const name = match[1] + '[' + match[2] + '_' + code + ']';
        let field = Array.from(card.querySelectorAll('input[name],textarea[name]')).find(candidate => candidate.name === name);
        let wrapper = field && field.closest('.mobishop-builder-field');
        if (!field) {
          wrapper = root.ownerDocument.createElement('div');
          field = root.ownerDocument.createElement('input');
          field.type = 'text'; field.name = name;
          wrapper.append(field); after.after(wrapper);
        }
        if (!wrapper) continue;
        wrapper.classList.add('mobishop-builder-field', 'kidia-home-heading-translation');
        wrapper.hidden = false;
        let label = wrapper.querySelector('label');
        if (!label) { label = root.ownerDocument.createElement('label'); wrapper.prepend(label); }
        const caption = (match[2] === 'title' ? 'Title' : 'Subtitle') + ' — ' + language;
        // Preserve the field node and its listeners when normalizing PHP-rendered labels.
        const existingText = Array.from(label.childNodes).filter(node => node.nodeType === 3).map(node => node.textContent).join('').trim();
        if (existingText !== caption) {
          Array.from(label.childNodes).filter(node => node.nodeType === 3).forEach(node => node.remove());
          label.prepend(root.ownerDocument.createTextNode(caption));
        }
        if (!label.contains(field)) label.append(field);
        field.maxLength = 2000; field.dir = code === 'ar' ? 'rtl' : 'ltr';
        field.placeholder = '';
        after = wrapper;
      }
      if (state?.ready) seed(base, state, new Set());
    });
  }
  function edited(root, event) {
    const state = roots.get(root), match = translatedName.exec(event.target?.name || '');
    if (!state?.ready) return;
    if (!match) {
      const card = event.target?.closest?.('.mobishop-builder-block');
      if (card && /\[enabled\]$/.test(event.target.name || '')) bases(card).forEach(validity);
      return;
    }
    const card = event.target.closest('.mobishop-builder-block');
    const base = card && Array.from(card.querySelectorAll('input[name],textarea[name]')).find(field => field.name === match[1] + '[' + match[2] + ']');
    const record = base && records.get(base), info = base && group(base);
    if (!record || !info) return;
    record.automatic.delete(event.target);
    const preferred = info.fields[record.primary]?.value.trim() || '';
    const alternate = info.fields[record.primary === 'ar' ? 'en' : 'ar']?.value.trim() || '';
    // User edits deliberately replace/erase the legacy fallback; hydration never does.
    const next = preferred || alternate;
    if (base.value !== next) {
      base.value = next;
      base.dispatchEvent(new root.ownerDocument.defaultView.Event('input', {bubbles:true}));
    }
    validity(base);
  }
  function prepare(root) {
    if (!roots.has(root)) {
      roots.set(root, {ready:false, initialized:new WeakSet()});
      root.addEventListener('input', event => edited(root, event), true);
      root.addEventListener('change', event => edited(root, event), true);
      const Observer = root.ownerDocument.defaultView?.MutationObserver;
      if (Observer) new Observer(() => refresh(root)).observe(root, {childList:true, subtree:true});
    }
    refresh(root);
  }
  function beginHydration(root) {
    prepare(root);
    const state = roots.get(root);
    state.ready = false; state.initialized = new WeakSet();
    bases(root).forEach(base => {
      const record = records.get(base);
      record?.automatic.forEach((value, field) => { if (field.value === value) field.value = ''; });
      record?.automatic.clear();
    });
  }
  function completeHydration(root, explicitNames = []) {
    prepare(root);
    const state = roots.get(root), explicit = new Set(explicitNames);
    bases(root).forEach(base => seed(base, state, explicit));
    state.ready = true;
  }
  function mount(root) {
    // WordPress renders presence metadata; central hydration supplies actual saved names.
    const explicit = Array.from(root.querySelectorAll('[data-kidia-heading-saved="1"][name]'), field => field.name);
    beginHydration(root); completeHydration(root, explicit);
  }
  function validate(root) {
    bases(root).forEach(validity);
    const invalid = Array.from(root.querySelectorAll('.kidia-home-heading-translation input,.kidia-home-heading-translation textarea')).find(field => !field.checkValidity());
    if (!invalid) return true;
    const body = invalid.closest('.mobishop-builder-block');
    body?.classList.remove('is-collapsed');
    body?.querySelector('.mobishop-toggle-block-settings')?.setAttribute('aria-expanded', 'true');
    invalid.reportValidity();
    return false;
  }

  // Match resolveDeviceAppLocale: unsupported device/identity languages use English.
  function language(value) { return String(value || '').trim().toLowerCase().split(/[-_]/)[0]; }
  function resolveLocale(packet, runtimeLocale, deviceLanguage) {
    const explicit = language(runtimeLocale);
    if (explicit === 'ar' || explicit === 'en') return explicit;
    const simulated = String(packet?.identity?.language || '').trim();
    return language(simulated || deviceLanguage) === 'ar' ? 'ar' : 'en';
  }

  function project(packet, runtimeLocale, deviceLanguage) {
    if (!packet?.home || !Array.isArray(packet.home.blocks)) return packet;
    const locale = resolveLocale(packet, runtimeLocale, deviceLanguage);
    const blocks = packet.home.blocks.map(block => {
      if (!block?.data || typeof block.data !== 'object' || Array.isArray(block.data)) return block;
      const data = {...block.data};
      for (const key of ['title', 'subtitle']) {
        const value = data[key + '_' + locale];
        if (typeof value === 'string' && value.trim() && [...value].length <= 2000) data[key] = value.trim();
      }
      return {...block, data};
    });
    // Never localize the persisted form or cached draft: each switch starts from its scalar fallback.
    return {...packet, home: {...packet.home, locale, blocks}};
  }

  function previewState() {
    let runtimeLocale = '';
    return {
      receive(message) {
        if (message?.type !== 'mobishop-preview-locale') return false;
        const next = language(message.locale);
        if (!['ar', 'en'].includes(next) || next === runtimeLocale) return false;
        runtimeLocale = next;
        return true;
      },
      project(packet) { return project(packet, runtimeLocale, scope.navigator?.language); }
    };
  }
  const api = {version:2, prepare, refresh, beginHydration, completeHydration, mount, validate, project, resolveLocale, previewState};
  scope.KidiaHomeHeadings = api;
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
})(typeof window === 'undefined' ? globalThis : window);
