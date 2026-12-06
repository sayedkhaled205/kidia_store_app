<?php
declare(strict_types=1);
define('ABSPATH', __DIR__);
$GLOBALS['mobishop_category_option'] = [];
function absint($v): int { return abs((int)$v); }
function sanitize_key($v): string { return preg_replace('/[^a-z0-9_\-]/', '', strtolower((string)$v)) ?: ''; }
function sanitize_text_field($v): string { return trim(strip_tags((string)$v)); }
function sanitize_hex_color($v) { return preg_match('/^#[0-9a-f]{6}$/i', (string)$v) ? strtoupper((string)$v) : null; }
function get_option(string $name, $default = false) { return $GLOBALS['mobishop_category_option'] ?? $default; }
function update_option(string $name, $value, bool $autoload = false): bool { $GLOBALS['mobishop_category_option'] = $value; return true; }
function mobishop_category_assert(bool $condition, string $message): void { if (!$condition) throw new RuntimeException($message); }
require dirname(__DIR__) . '/includes/class-mobishop-category-page-store.php';
$store = new MobiShop_Category_Page_Store();
$html = file_get_contents($argv[1] ?? dirname(__DIR__) . '/admin/pages/category-builder.php');
if (!preg_match('/<input[^>]+name="category_general\[image_size\]"[^>]*>/', $html, $match)) throw new RuntimeException('Missing image size control');
$attrs = [];
foreach (['min', 'max', 'step'] as $attr) {
    if (!preg_match('/\b' . $attr . '="([0-9]+)"/', $match[0], $m)) throw new RuntimeException('Missing numeric constraint');
    $attrs[$attr] = (int)$m[1];
}
$valid = static fn(int $n): bool => $n >= $attrs['min'] && $n <= $attrs['max'] && ($n - $attrs['min']) % $attrs['step'] === 0;
foreach (array_unique(array_merge([118], range(32, 120))) as $size) {
    $saved = $store->save_settings(['general' => ['image_size' => $size]]);
    mobishop_category_assert($saved['general']['image_size'] === $size, 'Backend must retain supported size');
    mobishop_category_assert($valid($size), 'Hydrated supported size must pass HTML constraints: ' . $size);
}
foreach ([31, 121] as $size) mobishop_category_assert(!$valid($size), 'Out of range must remain invalid');
fwrite(STDOUT, "All supported category image sizes hydrate without step mismatch; bounds retained.\n");

// Existing saved heights need to remain valid even when the card panel is collapsed.
if (!preg_match('/<input[^>]+name="category_general\[card_height\]"[^>]*>/', $html, $match)) throw new RuntimeException('Missing card height control');
$heightAttrs = [];
foreach (['min', 'max', 'step'] as $attr) {
    if (!preg_match('/\b' . $attr . '="([0-9]+)"/', $match[0], $m)) throw new RuntimeException('Missing card height constraint');
    $heightAttrs[$attr] = (int)$m[1];
}
$validHeight = static fn(float $n): bool => $n >= $heightAttrs['min'] && $n <= $heightAttrs['max'] && fmod($n - $heightAttrs['min'], $heightAttrs['step']) === 0.0;
foreach (array_unique(array_merge([170], range(0, 320))) as $height) {
    $saved = $store->save_settings(['general' => ['card_height' => $height]]);
    mobishop_category_assert($saved['general']['card_height'] === $height, 'Backend must retain supported card height');
    mobishop_category_assert($validHeight($height), 'Hydrated supported card height must pass HTML constraints: ' . $height);
}
foreach ([-1, 321, 170.5] as $height) mobishop_category_assert(!$validHeight($height), 'Out of range or fractional card height must remain invalid');
fwrite(STDOUT, "All supported category card heights hydrate without step mismatch; bounds and integer steps retained.\n");
