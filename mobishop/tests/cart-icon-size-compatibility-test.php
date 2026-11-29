<?php
declare(strict_types=1);
define('ABSPATH', __DIR__);
function __(string $text, string $domain = ''): string { return $text; }
require $argv[1] ?? dirname(__DIR__) . '/includes/class-mobishop-page-layout-store.php';
$field = array_values(array_filter(MobiShop_Page_Layout_Store::header_fields(), fn($f) => $f['key'] === 'cart_size'))[0];
$store = new MobiShop_Page_Layout_Store();
$sanitize = new ReflectionMethod($store, 'sanitize_settings');
foreach ([16, 26.6, 26.65, 26.666666, 40] as $size) {
    $saved = $sanitize->invoke($store, ['cart_size' => $size], [$field]);
    if (abs($saved['cart_size'] - $size) > 0.000001) throw new RuntimeException('Saved size changed');
    if ($field['step'] === 'any') continue;
    $steps = ($size - $field['min']) / $field['step'];
    if (abs($steps - round($steps)) > 0.000001) throw new RuntimeException('HTML step rejects saved size: ' . $size);
}
foreach ([15.9, 40.1] as $size) {
    if ($size >= $field['min'] && $size <= $field['max']) throw new RuntimeException('Out-of-range size accepted');
}
echo "Cart icon decimal size retained and HTML constraints compatible; bounds preserved.\n";
