"""Prepare a scoped central-save patch; never deploy or change design state."""
import hashlib
import json
from pathlib import Path
import re
import sys


def patch(source):
    match = re.search(r"private const HOME_FIELD_TYPES_JSON = '(.*?)';", source)
    if not match:
        raise ValueError('Home schema missing')
    schema = json.loads(match[1])
    for kind in ('quick_links', 'product_grid'):
        if 'arrow_position' not in schema[kind] or 'arrow_placement' in schema[kind]:
            raise ValueError('Reconcile navigation schema')
        schema[kind]['arrow_placement'] = 'text'
    result = source[:match.start(1)] + json.dumps(schema, ensure_ascii=False, separators=(',', ':')).replace("'", r'\u0027') + source[match.end(1):]
    for method in ('quickLinkSizes', 'productLayout'):
        anchor = 'private static function ' + method + '(array $settings): void\n    {'
        if result.count(anchor) != 1:
            raise ValueError('Navigation validation boundary changed')
        guard = "\n        if (array_key_exists('arrow_placement', $settings) && !in_array($settings['arrow_placement'], ['inside', 'outside'], true)) self::fail('Choose Inside card or Outside card for arrows.');"
        result = result.replace(anchor, anchor + guard, 1)
    return result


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
