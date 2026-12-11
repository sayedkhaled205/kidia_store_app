<?php

require $argv[1];

$schema = new ReflectionClass(App\Services\SavedBuilderNativeDesign::class);
$types = json_decode($schema->getConstant('FIELD_TYPES_JSON'), true, 64, JSON_THROW_ON_ERROR)['footer'];
$cast = $schema->getMethod('castFields');
$overlay = $schema->getMethod('overlay');

function expectSame(mixed $expected, mixed $actual): void
{
    if ($actual !== $expected) throw new RuntimeException('Discounts footer color changed unexpectedly.');
}

$oldFooter = ['sale_icon_variant' => 'tag', 'sale_label' => 'Discounts', 'active_color' => '#222222'];
$fields = ['sale_use_custom_icon_color' => '1', 'sale_icon_color' => '#BF3529'];
$expected = ['sale_use_custom_icon_color' => true, 'sale_icon_color' => '#BF3529'];
expectSame($oldFooter, $cast->invoke(null, $oldFooter, $types, 'component footer'));
expectSame($expected, $cast->invoke(null, $fields, $types, 'component footer'));
expectSame($oldFooter + $expected, $overlay->invoke(null, $oldFooter, $fields, 'component footer settings'));
expectSame($oldFooter, $overlay->invoke(null, $oldFooter, [], 'component footer settings'));
expectSame(['sale_use_custom_icon_color' => false],
    $cast->invoke(null, ['sale_use_custom_icon_color' => '0'], $types, 'component footer'));

foreach (['red', '#abc', '#123456;display:none'] as $bad) {
    foreach ([
        fn () => $cast->invoke(null, ['sale_icon_color' => $bad], $types, 'component footer'),
        fn () => $overlay->invoke(null, $oldFooter, ['sale_icon_color' => $bad], 'component footer settings'),
    ] as $check) {
        try { $check(); }
        catch (RuntimeException) { continue; }
        throw new RuntimeException('Invalid Discounts icon color accepted.');
    }
}

echo "11 Discounts footer color save and compatibility checks passed.\n";
