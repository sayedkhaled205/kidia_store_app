"""Apply only reviewed preview contract fixes to the current live shell."""
from pathlib import Path

def replace_once(source, before, after):
    assert source.count(before) == 1, 'Unexpected live source: ' + before[:65]
    return source.replace(before, after, 1)

def repair_central(source):
    if 'category_artwork: payload.category_artwork || {},' not in source:
        source = replace_once(source, '          settings: payload.state || {},',
            '          settings: payload.state || {},\n          category_artwork: payload.category_artwork || {},')
    source = repair_centered_loader_central(source)
    source = repair_category_brand_central(source)
    if '/* preview-commerce-contract-v1 */' in source:
        return repair_home_headings_central(source)
    helper = Path(__file__).with_name('preview-commerce-config.js').read_text()
    source = replace_once(source, '  function sendMobilePreview() {',
        '  function sendMobilePreview(forceNavigation = false) {')
    source = replace_once(source, '    if (mobileEditor !== currentScreen) {',
        '    if (forceNavigation || mobileEditor !== currentScreen) {')
    source = replace_once(source, "    if (message.type !== 'mobishop-preview-catalog-request') return;", """    if (message.type === 'mobishop-preview-checkout-config-request') {
      const requestId = Number(message.request_id);
      if (!Number.isSafeInteger(requestId) || requestId < 1 || !store) return;
      let response;
      try {
        response = await KidiaPreviewCommerce.load(await load('checkout-builder'), window.fetch.bind(window));
      } catch (error) { response = {error: 'Checkout preview configuration unavailable.'}; }
      mobileFrame.contentWindow.postMessage(JSON.stringify(Object.assign(response, {
        type: 'mobishop-preview-checkout-config-response', request_id: requestId
      })), location.origin);
      return;
    }
    if (message.type !== 'mobishop-preview-catalog-request') return;""")
    source = replace_once(source, "    positionMobile();\n    sendMobilePreview();\n    setTransition('');",
        "    positionMobile();\n    sendMobilePreview(true);\n    setTransition('');")
    source = replace_once(source, "      frame.inert = false;\n      setTransition('');\n      return;",
        "      frame.inert = false;\n      sendMobilePreview(true);\n      setTransition('');\n      return;")
    return repair_home_headings_central('/* preview-commerce-contract-v1 */\n' + helper + '\n' + source)

def repair_centered_loader_central(source):
    if '/* centered-page-loader-v1 */' in source:
        return source
    return replace_once(source,
        "  const transitionText = document.getElementById('kidia-page-transition-text');",
        """  const transitionText = document.getElementById('kidia-page-transition-text');
  /* centered-page-loader-v1 */
  const loaderStyle = document.createElement('style');
  loaderStyle.textContent = `
    #kidia-page-transition:not(.is-error) {
      inset: 0; transform: none; width: auto; max-width: none;
      display: grid; place-items: center; padding: 0; border: 0;
      border-radius: 0; background: transparent; box-shadow: none;
      pointer-events: none;
    }
    #kidia-page-transition:not(.is-error)::before {
      content: ''; width: 48px; height: 48px; box-sizing: border-box;
      border: 4px solid #dfeee9; border-top-color: var(--web-accent, #21806b);
      border-radius: 50%; animation: kidia-page-loader-spin .8s linear infinite;
    }
    #kidia-page-transition:not(.is-error) #kidia-page-transition-text {
      position: absolute; width: 1px; height: 1px; padding: 0;
      margin: -1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap;
    }
    @keyframes kidia-page-loader-spin { to { transform: rotate(360deg); } }
    @media (prefers-reduced-motion: reduce) {
      #kidia-page-transition:not(.is-error)::before { animation-duration: 2s; }
    }
  `;
  document.head.append(loaderStyle);""")

def repair_category_brand_central(source):
    if 'identity: applicationPreviewIdentity || {},' in source:
        return source
    return replace_once(source, '          settings: payload.state || {},',
        '          settings: payload.state || {},\n          identity: applicationPreviewIdentity || {},')

def repair_frame(source):
    if '/* category-designer-v5:' in source or '/* category-designer-v6:' in source:
        return repair_home_headings_frame(repair_product_outline_frame(repair_category_artwork_frame(source)))
    if any(f'/* category-designer-v{v}:' in source for v in (1, 2, 3, 4)):
        end = source.index("})(typeof window==='undefined'?globalThis:window);") + len("})(typeof window==='undefined'?globalThis:window);")
        source = source[end:].lstrip('\n')
        source = source.replace("\n      if (screen === 'category-builder') KidiaCategoryDesigner.prepare(root);", '')
        source = source.replace("\n    if (screen === 'category-builder') { KidiaCategoryDesigner.hydrate(root, store); if (window.KidiaCategoryMenu) window.KidiaCategoryMenu.init(); }", '')
        source = source.replace("\n    if (screen === 'category-builder') { KidiaCategoryDesigner.hydrate(root, store, payload.settings); if (window.KidiaCategoryMenu) window.KidiaCategoryMenu.init(); }", '')
    helper = Path(__file__).with_name('category-designer.js').read_text(encoding='utf-8')
    source = replace_once(source,
        '      root.innerHTML = normalizeReferenceHtml(html);',
        "      root.innerHTML = normalizeReferenceHtml(html);\n      if (screen === 'category-builder') KidiaCategoryDesigner.prepare(root);")
    source = replace_once(source,
        '  async function hydrate(payload) {\n    const store = payload && payload.store ? payload.store : {};',
        "  async function hydrate(payload) {\n    const store = payload && payload.store ? payload.store : {};\n    if (screen === 'category-builder') { KidiaCategoryDesigner.hydrate(root, store, payload.settings, payload.identity); if (window.KidiaCategoryMenu) window.KidiaCategoryMenu.init(); }")
    return repair_home_headings_frame(repair_product_outline_frame(repair_category_artwork_frame(helper + '\n' + source)))

def repair_category_artwork_frame(source):
    if '/* category-artwork-hydration-v1 */' in source:
        return source
    start = source.index('/* category-designer-v')
    closing = "})(typeof window==='undefined'?globalThis:window);"
    end = source.index(closing, start) + len(closing)
    helper = Path(__file__).with_name('category-designer.js').read_text(encoding='utf-8')
    source = source[:start] + helper.rstrip() + source[end:]
    source = replace_once(source,
        'KidiaCategoryDesigner.hydrate(root, store, payload.settings, payload.identity);',
        'KidiaCategoryDesigner.hydrate(root, store, payload.settings, payload.identity, payload.category_artwork);')
    source = replace_once(source,
        '    if (window.KidiaCategoryMenu) window.KidiaCategoryMenu.restore();\n    updateDestinationWarnings();',
        "    if (window.KidiaCategoryMenu) window.KidiaCategoryMenu.restore();\n    if (screen === 'category-builder') KidiaCategoryDesigner.syncArtwork(root);\n    updateDestinationWarnings();")
    source = replace_once(source, '          input.value = String(imageId);',
        '          KidiaCategoryDesigner.rememberArtwork(root, imageId, imageUrl);\n          input.value = String(imageId);')
    return '/* category-artwork-hydration-v1 */\n' + source

def repair_product_outline_frame(source):
    if '/* product-outline-field-v2 */' in source:
        return source
    helper = Path(__file__).with_name('product-outline.js').read_text(encoding='utf-8')
    if '/* product-outline-field-v1 */' in source:
        start = source.index('/* product-outline-field-v1 */')
        closing = "})(typeof window === 'undefined' ? globalThis : window);"
        end = source.index(closing, start) + len(closing)
        return source[:start] + '/* product-outline-field-v2 */\n' + helper + source[end:]
    source = replace_once(source, '      root.innerHTML = normalizeReferenceHtml(html);',
        '      root.innerHTML = normalizeReferenceHtml(html);\n      KidiaProductOutline.prepare(root);')
    source = replace_once(source, '    const store = payload && payload.store ? payload.store : {};\n    if (screen === \'category-builder\')',
        '    const store = payload && payload.store ? payload.store : {};\n    KidiaProductOutline.prepare(root, payload.identity);\n    if (screen === \'category-builder\')')
    source = replace_once(source, '        KidiaApplicationSave.prepareHomeItems(rendered, savedBlock.settings || {})();',
        '        KidiaProductOutline.prepare(rendered, payload.identity);\n        KidiaApplicationSave.prepareHomeItems(rendered, savedBlock.settings || {})();')
    return '/* product-outline-field-v2 */\n' + helper + '\n' + source


def remove_previous_home_headings_helper(source, marker):
    start = source.index(marker)
    closing = "})(typeof window === 'undefined' ? globalThis : window);"
    end = source.index(closing, start) + len(closing)
    return source[:start] + source[end:].lstrip('\n')

def repair_home_headings_frame(source):
    if '/* home-heading-translations-frame-v2 */' in source:
        return source
    previous = '/* home-heading-translations-frame-v1 */' in source
    if previous:
        source = remove_previous_home_headings_helper(source, '/* home-heading-translations-frame-v1 */')
    helper = Path(__file__).with_name('home-heading-localization.js').read_text(encoding='utf-8')
    if not previous:
        source = replace_once(source, '      root.innerHTML = normalizeReferenceHtml(html);',
            "      root.innerHTML = normalizeReferenceHtml(html);\n      if (screen === 'home-builder') KidiaHomeHeadings.prepare(root);")
        source = replace_once(source, '        KidiaProductOutline.prepare(rendered, payload.identity);',
            '        KidiaProductOutline.prepare(rendered, payload.identity);\n        KidiaHomeHeadings.refresh(rendered);')
        source = replace_once(source, '  function sendFlutterPreview(current) {',
            '  const homeHeadingPreview = KidiaHomeHeadings.previewState();\n  function sendFlutterPreview(current) {')
        source = replace_once(source, '    const packet = completeFlutterPayload(current);',
            '    const packet = homeHeadingPreview.project(Object.assign({}, completeFlutterPayload(current), {identity: lastHydration.identity || current.identity || {}}));')
        source = replace_once(source, "    if (message && message.type === 'mobishop-preview-catalog-request') {",
            "    if (message && message.type === 'mobishop-preview-locale') {\n      if (homeHeadingPreview.receive(message)) refreshFlutterPreview();\n      return;\n    }\n    if (message && message.type === 'mobishop-preview-catalog-request') {")
    hydrate_start = '    KidiaProductOutline.prepare(root, payload.identity);'
    if previous:
        hydrate_start += "\n    if (screen === 'home-builder') KidiaHomeHeadings.prepare(root);"
    source = replace_once(source, hydrate_start,
        "    KidiaProductOutline.prepare(root, payload.identity);\n    const homeHeadingFields = new Set();\n    if (screen === 'home-builder') KidiaHomeHeadings.beginHydration(root);")
    source = replace_once(source, '    if (!entries.length) return;',
        "    if (!entries.length) {\n      if (screen === 'home-builder') KidiaHomeHeadings.completeHydration(root, homeHeadingFields);\n      return;\n    }")
    source = replace_once(source, '            setHydratedFieldValue(field, [value]);',
        '            setHydratedFieldValue(field, [value]);\n            homeHeadingFields.add(field.name);')
    source = replace_once(source, '      setHydratedFieldValue(field, values);\n      hydratedFields.push(field);',
        '      setHydratedFieldValue(field, values);\n      homeHeadingFields.add(field.name);\n      hydratedFields.push(field);')
    source = replace_once(source, "    if (screen === 'category-builder') KidiaCategoryDesigner.syncArtwork(root);",
        "    if (screen === 'category-builder') KidiaCategoryDesigner.syncArtwork(root);\n    if (screen === 'home-builder') KidiaHomeHeadings.completeHydration(root, homeHeadingFields);")
    source = replace_once(source,
        "        latestHomeBlocks=KidiaApplicationSave.applyHome(root,state,setHydratedFieldValue);",
        "        KidiaHomeHeadings.beginHydration(root);\n        const homeHeadingFields = new Set();\n        latestHomeBlocks=KidiaApplicationSave.applyHome(root,state,(field,values)=>{setHydratedFieldValue(field,values);homeHeadingFields.add(field.name);});")
    source = replace_once(source,
        "        root.querySelectorAll('.mobishop-builder-block input,.mobishop-builder-block select,.mobishop-builder-block textarea').forEach(field=>{field.dispatchEvent(new Event('input',{bubbles:true}));field.dispatchEvent(new Event('change',{bubbles:true}));});",
        "        root.querySelectorAll('.mobishop-builder-block input,.mobishop-builder-block select,.mobishop-builder-block textarea').forEach(field=>{field.dispatchEvent(new Event('input',{bubbles:true}));field.dispatchEvent(new Event('change',{bubbles:true}));});\n        KidiaHomeHeadings.completeHydration(root, homeHeadingFields);")
    source = replace_once(source, '        if (pending || blocked) return false;\n        const draft = state({entries:options.serialize(form)});',
        "        if (pending || blocked) return false;\n        if (options.screen === 'home-builder' && window.KidiaHomeHeadings && !window.KidiaHomeHeadings.validate(form)) return false;\n        const draft = state({entries:options.serialize(form)});")
    return '/* home-heading-translations-frame-v2 */\n' + helper + '\n' + source

def repair_home_headings_central(source):
    if '/* home-heading-translations-central-v2 */' in source:
        return source
    previous = '/* home-heading-translations-central-v1 */' in source
    if previous:
        source = remove_previous_home_headings_helper(source, '/* home-heading-translations-central-v1 */')
    helper = Path(__file__).with_name('home-heading-localization.js').read_text(encoding='utf-8')
    if not previous:
        source = replace_once(source, '  function sendMobilePreview(forceNavigation = false) {',
            '  const homeHeadingPreview = KidiaHomeHeadings.previewState();\n  function sendMobilePreview(forceNavigation = false) {')
        source = replace_once(source,
            'JSON.stringify(window.MobiShopPageControls ? window.MobiShopPageControls.decoratePreview(packet) : packet)',
            'JSON.stringify(homeHeadingPreview.project(window.MobiShopPageControls ? window.MobiShopPageControls.decoratePreview(packet) : packet))')
        source = replace_once(source, '  async function handleMobileMessage(message) {',
            "  async function handleMobileMessage(message) {\n    if (message.type === 'mobishop-preview-locale') {\n      if (homeHeadingPreview.receive(message)) sendMobilePreview();\n      return;\n    }")
    return '/* home-heading-translations-central-v2 */\n' + helper + '\n' + source
