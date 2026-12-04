"""Add the unified product layout contract to an explicitly selected source copy."""
import json,re,sys
from pathlib import Path

def patch(source):
    match=re.search(r"private const HOME_FIELD_TYPES_JSON = '([^']+)';",source)
    assert match, 'Home field gate missing'
    fields=json.loads(match[1]);fields['product_grid'].update(layout='text',item_width='number')
    source=source[:match.start(1)]+json.dumps(fields,separators=(',',':'),ensure_ascii=False)+source[match.end(1):]
    anchor="        if ($type === 'quick_links') self::quickLinkSizes($settings);"
    assert source.count(anchor)==1
    source=source.replace(anchor,anchor+"\n        if ($type === 'product_grid') self::productLayout($settings);")
    anchor="                if (!is_array($block) || ($block['type'] ?? null) !== 'quick_links') continue;"
    assert source.count(anchor)==1
    source=source.replace(anchor,"""                if (!is_array($block)) continue;
                if (($block['type'] ?? null) === 'product_grid' && is_array($block['settings'] ?? null)) self::productLayout($block['settings']);
                if (($block['type'] ?? null) !== 'quick_links') continue;""")
    anchor='    private static function homeSettings(string $type, array $settings): array'
    method='''    private static function productLayout(array $settings): void
    {
        if (array_key_exists('layout', $settings) && !in_array($settings['layout'], ['grid', 'carousel'], true)) self::fail('Choose Grid or Horizontal row for products.');
        if (array_key_exists('item_width', $settings)) {
            $width = self::number($settings['item_width'], 'product card width');
            if ($width < 110 || $width > 260) self::fail('Product card width must be between 110 and 260.');
        }
    }

'''
    assert source.count(anchor)==1
    return source.replace(anchor,method+anchor)

if __name__=='__main__':
    before,after=map(Path,sys.argv[1:]);after.write_text(patch(before.read_text(encoding='utf-8')),encoding='utf-8')
