"""Refresh Discounts controls and carry their icon color into saved designs."""

import json
from pathlib import Path
import re
import sys


COLOR_FIELDS = {'sale_use_custom_icon_color': 'checkbox', 'sale_icon_color': 'color'}
VARIANTS = ('percent', 'tag', 'ticket', 'flame')


def only(pattern, source, label):
    matches = list(re.finditer(pattern, source))
    if len(matches) != 1:
        raise ValueError(f'{label}: expected one match, got {len(matches)}')
    return matches[0]


def replace_once(source, before, after):
    if source.count(before) != 1:
        raise ValueError(f'Unexpected Discounts source: {before[:80]}')
    return source.replace(before, after, 1)


def sale_settings(source):
    return only(
        r'<div\b[^>]*\bdata-item-section="sale"[^>]*>[\s\S]*?'
        r'(?=<div\b[^>]*\bdata-item-section="search"[^>]*>)',
        source,
        'Discounts footer settings',
    )


def patch_capture(source, canonical):
    """Replace only four icon drawings and insert the two new controls."""
    current_match = sale_settings(source)
    current = current_match[0]
    rendered = sale_settings(canonical)[0]
    if 'data-discounts-icon' in current or any(key in current for key in COLOR_FIELDS):
        raise ValueError('Discounts footer already refreshed')

    for variant in VARIANTS:
        button = r'<button\b[^>]*\bdata-icon-value="' + variant + r'"[^>]*>([\s\S]*?)</button>'
        old = only(button, current, f'Captured {variant} Discounts option')
        new = only(button, rendered, f'Canonical {variant} Discounts option')
        if 'data-discounts-icon' not in new[1]:
            raise ValueError(f'Missing Discounts vector: {variant}')
        current = current[:old.start(1)] + new[1] + current[old.end(1):]

    control_markup = ''.join(
        only(r'<div\b[^>]*\bdata-setting="' + key + r'"[^>]*>[\s\S]*?</div>',
             rendered, f'Canonical {key} control')[0]
        for key in COLOR_FIELDS
    )
    fields = only(r'</div>\s*</div>\s*$', current, 'End of Discounts controls')
    current = current[:fields.start()] + control_markup + current[fields.start():]
    return source[:current_match.start()] + current + source[current_match.end():]


def patch_chrome(source, canonical):
    if 'function discountsIconMarkup(' in source:
        raise ValueError('Discounts preview already refreshed')
    declare_icon = '  function icon(card, item, filled) {'
    addition = only(
        r'(?m)^  function discountsIconMarkup\(card, variant, filled\) \{[\s\S]*?'
        r'^  function icon\(card, item, filled\) \{\r?\n'
        r'^    if \(item === "sale"\) \{[\s\S]*?^    \}',
        canonical,
        'Canonical Discounts preview and icon entry point',
    )[0]
    newline = '\r\n' if '\r\n' in source else '\n'
    addition = re.sub(r'\r?\n', newline, addition)
    source = replace_once(source, declare_icon, addition)
    defaults = only(
        r'(?m)^            inactive_color: "#6B7280",\r?\n'
        r'            sale_use_custom_icon_color: false,\r?\n'
        r'            sale_icon_color: "#[0-9A-Fa-f]{6}",',
        canonical,
        'Canonical Discounts color defaults',
    )[0]
    return replace_once(
        source, '            inactive_color: "#6B7280",',
        re.sub(r'\r?\n', newline, defaults),
    )


def patch_schema(source):
    match = only(r"private const FIELD_TYPES_JSON = '(.*?)';", source, 'Saved page fields')
    fields = json.loads(match[1])
    footer = fields['footer']
    if footer.get('sale_icon_variant') != 'select' or any(key in footer for key in COLOR_FIELDS):
        raise ValueError('Unexpected prior Discounts footer schema')
    footer.update(COLOR_FIELDS)
    encoded = json.dumps(fields, ensure_ascii=False, separators=(',', ':')).replace("'", r'\u0027')
    source = source[:match.start(1)] + encoded + source[match.end(1):]
    variant = "            elseif ($key === 'sale_icon_variant') $result[$key] = self::discountsIcon($value);"
    source = replace_once(source, variant, variant + """
            elseif ($key === 'sale_icon_color') {
                self::color($value, 'Discounts icon color');
                $result[$key] = $value;
            }""")
    overlay = """        self::publicValue($base); self::publicValue($raw);
        foreach ($raw as $key => $value) {
            if (!array_key_exists($key, $base)) {"""
    return replace_once(source, overlay, """        self::publicValue($base); self::publicValue($raw);
        foreach ($raw as $key => $value) {
            if ($path === 'component footer settings' && $key === 'sale_use_custom_icon_color') {
                $base[$key] = self::boolean($value, 'custom Discounts icon color');
                continue;
            }
            if ($path === 'component footer settings' && $key === 'sale_icon_color') {
                self::color($value, 'Discounts icon color');
                $base[$key] = $value;
                continue;
            }
            if (!array_key_exists($key, $base)) {""")


if __name__ == '__main__':
    mode, before, canonical, after = sys.argv[1:]
    source = Path(before).read_text(encoding='utf-8')
    if mode == 'schema':
        updated = patch_schema(source)
    else:
        renderer = Path(canonical).read_text(encoding='utf-8')
        updated = {'capture': patch_capture, 'chrome': patch_chrome}[mode](source, renderer)
    with Path(after).open('x', encoding='utf-8', newline='\n') as target:
        target.write(updated)
