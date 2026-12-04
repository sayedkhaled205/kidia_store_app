"""Patch the reviewed central save gate; deployment must pin the live input hash."""
import json
from pathlib import Path
import re
import sys

FIELDS = {
    'show_arrows': 'checkbox', 'arrow_style': 'text', 'arrow_size': 'number',
    'arrow_color': 'text', 'arrow_background': 'text', 'show_dots': 'checkbox',
    'auto_play': 'checkbox', 'interval_ms': 'number', 'loop': 'checkbox',
}

GUARD = '''
        foreach (['arrow_size' => [16, 32], 'interval_ms' => [2000, 15000]] as $key => [$minimum, $maximum]) {
            if (!array_key_exists($key, $settings)) continue;
            $value = $key === 'interval_ms' ? self::integer($settings[$key], 'Quick Links interval') : self::number($settings[$key], 'Quick Links arrow size');
            if ($value < $minimum || $value > $maximum) self::fail('Quick Links '.$key.' is out of range.');
        }
        if (array_key_exists('arrow_style', $settings) && !in_array($settings['arrow_style'], ['circle', 'rounded', 'plain'], true)) self::fail('Invalid Quick Links arrow style.');
        foreach (['arrow_color', 'arrow_background'] as $key) {
            if (array_key_exists($key, $settings) && (!is_string($settings[$key]) || !preg_match('/^#(?:[a-fA-F0-9]{3}|[a-fA-F0-9]{6})$/D', $settings[$key]))) self::fail('Invalid Quick Links color.');
        }
        foreach (['show_arrows', 'show_dots', 'auto_play', 'loop'] as $key) {
            if (array_key_exists($key, $settings)) self::boolean($settings[$key] === '' ? false : $settings[$key], 'Quick Links '.$key);
        }
'''


def patch(source):
    found = re.search(r"private const HOME_FIELD_TYPES_JSON = '(.*?)';", source)
    assert found, 'Home field schema missing'
    schema = json.loads(found[1])
    for key, kind in FIELDS.items():
        assert schema['quick_links'].get(key) in (None, kind), key
    schema['quick_links'].update(FIELDS)
    result = source[:found.start(1)] + json.dumps(schema, ensure_ascii=False, separators=(',', ':')).replace("'", r'\u0027') + source[found.end(1):]
    anchor = 'private static function quickLinkSizes(array $settings): void\n    {'
    assert result.count(anchor) == 1, 'Pre-save/publish gate missing'
    if GUARD.strip() not in result:
        result = result.replace(anchor, anchor + GUARD, 1)
    return result


if __name__ == '__main__':
    before, after = map(Path, sys.argv[1:3])
    assert before.resolve() != after.resolve()
    after.write_text(patch(before.read_text(encoding='utf-8')), encoding='utf-8')
