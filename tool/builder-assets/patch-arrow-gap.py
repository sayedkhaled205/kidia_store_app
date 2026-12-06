"""Prepare the optional numeric arrow spacing save gate. No deployment/state writes."""
import hashlib
import json
from pathlib import Path
import re
import sys


def once(source, before, after):
    if source.count(before) != 1:
        raise ValueError('Arrow spacing boundary changed: ' + before[:80])
    return source.replace(before, after, 1)


def patch(source):
    if 'arrow_gap' in source:
        raise ValueError('Arrow spacing already present; reconcile source')
    match = re.search(r"private const HOME_FIELD_TYPES_JSON = '(.*?)';", source)
    if not match:
        raise ValueError('Home schema missing')
    schema = json.loads(match[1])
    for kind in ('quick_links', 'product_grid'):
        if schema[kind].get('arrow_placement') != 'text':
            raise ValueError('Placement-enabled source required')
        schema[kind]['arrow_gap'] = 'number'
    result = source[:match.start(1)] + json.dumps(schema, ensure_ascii=False, separators=(',', ':')).replace("'", r'\u0027') + source[match.end(1):]
    for method in ('quickLinkSizes', 'productLayout'):
        anchor = 'private static function ' + method + '(array $settings): void\n    {'
        guard = """
        if (array_key_exists('arrow_gap', $settings) && $settings['arrow_gap'] !== null && $settings['arrow_gap'] !== '') {
            $gap = self::number($settings['arrow_gap'], 'arrow spacing');
            if ($gap < 0 || $gap > 24) self::fail('Arrow spacing must be from 0 to 24.');
        }"""
        result = once(result, anchor, anchor + guard)
    # Scoped to this optional field: all other numeric validation remains strict.
    anchor = "            if ($type === 'product_grid' && $key === 'limit' && $value === 'all') continue;"
    return once(result, anchor, anchor + "\n            if (in_array($type, ['quick_links', 'product_grid'], true) && $key === 'arrow_gap' && ($value === null || $value === '')) { unset($settings[$key]); continue; }")


if __name__ == '__main__':
    before, after = map(Path, sys.argv[1:3])
    expected = sys.argv[3]
    raw = before.read_bytes()
    if hashlib.sha256(raw).hexdigest() != expected or before.resolve() == after.resolve():
        raise ValueError('Source hash or output path differs')
    output = patch(raw.decode('utf-8').replace('\r\n', '\n')).encode('utf-8')
    after.parent.mkdir(parents=True, exist_ok=True)
    if after.exists() and after.read_bytes() != output:
        raise ValueError('Different output already exists')
    if not after.exists():
        after.write_bytes(output)
    print(json.dumps({'before': expected, 'after': hashlib.sha256(output).hexdigest(), 'bytes': len(output), 'design_writes': 0}))
