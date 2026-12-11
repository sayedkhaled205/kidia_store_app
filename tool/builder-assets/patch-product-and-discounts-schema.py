"""Prepare the central builder save schema for Discounts and product controls."""

import hashlib
import json
from pathlib import Path
import re
import sys


def replace_once(source, old, new):
    if source.count(old) != 1:
        raise ValueError('Central save schema boundary changed: ' + old[:80])
    return source.replace(old, new, 1)


def patch(source):
    match = re.search(r"private const FIELD_TYPES_JSON = '(.*?)';", source)
    if not match:
        raise ValueError('Page settings schema missing')
    fields = json.loads(match[1])
    for section in ('sign_in_recommendations', 'empty_recommendations', 'products_recommendations'):
        recommendation = fields['pages']['wishlist'][section]
        if recommendation['limit'] != 'number':
            raise ValueError('Recommendation count definition changed')
        recommendation['limit'] = 'recommendation_count'
    fields['pages']['product']['product_summary']['show_ean'] = 'checkbox'
    fields['pages']['product']['variations']['show_quantity'] = 'checkbox'
    fields['footer'].update(sale_icon_variant='select', sale_label='text')
    encoded = json.dumps(fields, ensure_ascii=False, separators=(',', ':')).replace("'", r'\u0027')
    source = source[:match.start(1)] + encoded + source[match.end(1):]
    source = replace_once(
        source,
        "            elseif ($type === 'number') {\n                $result[$key] = self::number($value, $path.'.'.$key);",
        "            elseif ($type === 'recommendation_count') $result[$key] = self::wishlistRecommendationCount($value);\n"
        "            elseif ($key === 'sale_icon_variant') $result[$key] = self::discountsIcon($value);\n"
        "            elseif ($type === 'number') {\n                $result[$key] = self::number($value, $path.'.'.$key);",
    )
    source = replace_once(
        source,
        "self::overlay($base['settings'], $raw['settings'] ?? [], 'component '.$id.' settings')",
        "self::overlay($base['settings'], $raw['settings'] ?? [], 'component '.$id.' settings',\n"
        "                $page === 'wishlist' && in_array($type, ['sign_in_recommendations', 'empty_recommendations', 'products_recommendations'], true))",
    )
    source = replace_once(
        source,
        'private static function overlay(array $base, array $raw, string $path): array',
        'private static function overlay(array $base, array $raw, string $path, bool $wishlistRecommendations = false): array',
    )
    source = replace_once(
        source,
        '            $existing = $base[$key];\n            if (is_array($existing)) {',
        "            $existing = $base[$key];\n"
        "            if ($wishlistRecommendations && $key === 'limit') $base[$key] = self::wishlistRecommendationCount($value);\n"
        "            elseif ($path === 'component footer settings' && $key === 'sale_icon_variant') $base[$key] = self::discountsIcon($value);\n"
        '            elseif (is_array($existing)) {',
    )
    marker = '    private static function categoryGeneral(array $settings): array'
    return replace_once(source, marker, '''    private static function wishlistRecommendationCount(mixed $value): int|string
    {
        if (is_string($value) && strtolower(trim($value)) === 'all') return 'all';
        if (is_float($value) && $value >= 1 && $value < PHP_INT_MAX && floor($value) === $value) return (int) $value;
        if (is_string($value) && ctype_digit(trim($value))) $value = ltrim(trim($value), '0');
        if (is_int($value) || (is_string($value) && ctype_digit($value))) {
            $count = filter_var($value, FILTER_VALIDATE_INT, ['options' => ['min_range' => 1]]);
            if ($count !== false) return $count;
        }
        self::fail('Products count must be a positive whole number or All.');
    }

    private static function discountsIcon(mixed $value): string
    {
        if (!in_array($value, ['percent', 'tag', 'ticket', 'flame'], true)) self::fail('Discounts icon is not supported.');
        return $value;
    }

''' + marker)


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
    print(json.dumps({'before': expected, 'after': hashlib.sha256(output).hexdigest(), 'design_writes': 0}))
