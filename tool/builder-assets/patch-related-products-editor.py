"""Port the scoped Related Products changes to reviewed central editor assets."""

from __future__ import annotations

import argparse
from hashlib import sha256
from pathlib import Path


ASSETS = Path(__file__).resolve().parents[2] / 'mobishop/admin/assets'
PRODUCT_SELECTOR = '.mobishop-page-card[data-element="related_products"]'
ADD_HEADINGS = 'if (!container.closest(".mobishop-chrome-settings")) { addHeadings(container); }'
NORMALIZE_TOGGLE = 'var label = input.closest("label");'
OLD_SHOW_QUICK_ADD = (
    'var showQuickAdd = field(card, "show_quick_add") ? checked(card, '
    '"show_quick_add", true) : checked(card, "quick_add_enabled", true);'
)


def replace_once(source: str, old: str, new: str) -> str:
    if source.count(old) != 1:
        raise ValueError('Expected one matching editor anchor')
    return source.replace(old, new, 1)


def patch_asset(asset: str, source: str) -> str:
    after = (ASSETS / asset).read_text(encoding='utf-8')
    if asset == 'settings-sections.js':
        organize = '\tfunction organizeRelatedProductFields('
        enhance = '\tfunction enhanceBooleanToggles('
        if source.count('function organizeRelatedProductFields(') == 1:
            return source
        required = ('function productSettingKey(', 'function addHeadings(', enhance)
        if not all(source.count(anchor) == 1 for anchor in required):
            raise ValueError('Related Products requires the existing editor helpers')
        routine = after[after.index(organize):after.index(enhance)]
        enhancement_start = after.index(NORMALIZE_TOGGLE, after.index(enhance))
        enhancement_end = after.index('\n\t\t\tif (!label) { return; }', enhancement_start)
        enhanced = after[enhancement_start:enhancement_end]
        source = replace_once(source, ADD_HEADINGS, ADD_HEADINGS + '\n\t\t\torganizeRelatedProductFields(container);')
        source = replace_once(source, enhance, routine + enhance)
        return replace_once(source, NORMALIZE_TOGGLE, enhanced)
    if asset == 'page-builder.css':
        first = PRODUCT_SELECTOR + ' .mobishop-product-position {'
        if first in source:
            return source
        layout = after[after.index(first):after.index('/* Flutter-parity live preview.')].rstrip()
        if source.count('.mobishop-product-position__image') < 1:
            raise ValueError('Related Products requires the existing position picker')
        return source + '\n\n' + layout + '\n'
    if asset == 'page-builder.js':
        marker = 'var showQuickAdd = card.dataset.element === "related_products"'
        if marker in source:
            return source
        start = after.index(marker)
        end = after.index(';', start)
        return replace_once(source, OLD_SHOW_QUICK_ADD, after[start:end + 1])
    raise ValueError('Unexpected editor asset')


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('asset', choices=('settings-sections.js', 'page-builder.css', 'page-builder.js'))
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('expected_sha256')
    args = parser.parse_args()
    raw = args.source.read_bytes()
    if sha256(raw).hexdigest() != args.expected_sha256:
        raise ValueError('The reviewed source changed')
    source = raw.decode('utf-8')
    result = patch_asset(args.asset, source).encode('utf-8')
    with args.output.open('xb') as output:
        output.write(result)
    print(sha256(result).hexdigest())


if __name__ == '__main__':
    main()
