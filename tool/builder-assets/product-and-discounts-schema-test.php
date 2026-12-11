<?php

require $argv[1];

$class = new ReflectionClass(App\Services\SavedBuilderNativeDesign::class);
$schema = json_decode($class->getConstant('FIELD_TYPES_JSON'), true, 64, JSON_THROW_ON_ERROR);
$cast = $class->getMethod('castFields');
$overlay = $class->getMethod('overlay');

function expectSame(mixed $expected, mixed $actual): void
{
    if ($expected !== $actual) throw new RuntimeException('Saved setting did not round-trip.');
}

function expectRejected(callable $parse): void
{
    try { $parse(); }
    catch (RuntimeException) { return; }
    throw new RuntimeException('Invalid setting was accepted.');
}

foreach (['sign_in_recommendations', 'empty_recommendations', 'products_recommendations'] as $section) {
    $settings = $schema['pages']['wishlist'][$section];
    foreach ([['00013', 13], ['72', 72], [' ALL ', 'all'], [1, 1], [4.0, 4]] as [$input, $expected]) {
        expectSame(['limit' => $expected], $cast->invoke(null, ['limit' => $input], $settings, $section));
    }
    foreach ([0, '-1', '1.5', '12x', '9223372036854775808', true] as $invalid) {
        expectRejected(fn () => $cast->invoke(null, ['limit' => $invalid], $settings, $section));
    }
}

expectSame(['limit' => 'all'], $overlay->invoke(null, ['limit' => 4], ['limit' => 'all'], 'component recommendations settings', true));
expectSame(['limit' => 72], $overlay->invoke(null, ['limit' => 'all'], ['limit' => '72'], 'component recommendations settings', true));
expectSame(['show_ean' => true], $cast->invoke(null, ['show_ean' => '1'], $schema['pages']['product']['product_summary'], 'Product Information'));
expectSame(['show_quantity' => false], $cast->invoke(null, ['show_quantity' => '0'], $schema['pages']['product']['variations'], 'Product Variations'));
foreach (['percent', 'tag', 'ticket', 'flame'] as $icon) {
    $footer = ['sale_icon_variant' => $icon, 'sale_label' => 'Discounts'];
    expectSame($footer, $cast->invoke(null, $footer, $schema['footer'], 'footer'));
}
expectRejected(fn () => $cast->invoke(null, ['sale_icon_variant' => 'unknown'], $schema['footer'], 'footer'));

echo "42 central builder save checks passed.\n";
