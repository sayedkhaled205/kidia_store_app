(function (host) {
  'use strict';
  const own = (value, key) => Object.prototype.hasOwnProperty.call(value, key);
  // These are the settings the existing Home section applied after shared
  // Catalog appearance. Keep their values while moving to the same element.
  const sectionOverrides = new Set([
    'columns', 'show_name', 'show_price', 'show_regular_price', 'show_rating',
    'show_badge', 'margin_top', 'margin_bottom', 'space_up', 'space_down', 'padding_vertical',
    'padding_horizontal',
  ]);
  function upgrade(settings, status, fields) {
    if (!settings || typeof settings !== 'object' || Array.isArray(settings)) {
      throw new Error('The saved Product Grid settings are invalid. Reload before saving.');
    }
    // A migrated section owns its saved settings. Opening Catalog or changing
    // a shared default must never overwrite an edited Home section.
    if (own(settings, 'products_per_page')) return settings;
    if (!status || status.known !== true || !status.settings || !Array.isArray(fields)) {
      throw new Error('Catalog Product Grid settings could not be loaded. Reload before saving.');
    }
    const result = Object.assign({}, settings);
    for (const field of fields) {
      const key = field.key;
      if (key === 'share_style_across_app') continue;
      const keepSection = own(settings, key) && (!status.enabled || sectionOverrides.has(key));
      if (keepSection) continue;
      if (!own(status.settings, key)) {
        throw new Error('Catalog Product Grid settings are incomplete. Open Catalog and save its layout first.');
      }
      result[key] = status.settings[key];
    }
    return result;
  }
  host.KidiaCatalogGridMigration = { upgrade };
})(typeof window === 'undefined' ? globalThis : window);
