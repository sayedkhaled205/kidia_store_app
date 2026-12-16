<?php

require $argv[1];

$schema = new ReflectionClass(App\Services\SavedBuilderNativeDesign::class);
$types = json_decode($schema->getConstant('FIELD_TYPES_JSON'), true, 64, JSON_THROW_ON_ERROR);
$cast = $schema->getMethod('castFields');
$overlay = $schema->getMethod('overlay');
$count = 0;
function same($expected, $actual) {
    global $count;
    if ($actual !== $expected) throw new RuntimeException('Footer setting failed to round trip.');
    $count++;
}
function rejects(callable $test) {
    global $count;
    try { $test(); }
    catch (RuntimeException) { $count++; return; }
    throw new RuntimeException('Unexpected setting accepted.');
}

$before = ['sale_icon_variant' => 'flame', 'sale_use_custom_icon_color' => true, 'sale_icon_color' => '#228866'];
same($before, $overlay->invoke(null, $before, [], 'component footer settings'));
foreach (['home','categories','sale','wishlist','account','search','cart','orders'] as $id) {
    foreach (['icon_color','icon_fill_color'] as $kind) {
        $key = $id.'_'.$kind;
        $toggle = $id.'_use_custom_'.$kind;
        same('color', $types['footer'][$key]);
        same('checkbox', $types['footer'][$toggle]);
        foreach (['0','1'] as $flag) {
            $input = [$toggle => $flag, $key => '#FFC21A'];
            $expected = [$toggle => $flag === '1', $key => '#FFC21A'];
            same($expected, $cast->invoke(null, $input, $types['footer'], 'component footer'));
            same(array_replace($before, $expected), $overlay->invoke(null, $before, $input, 'component footer settings'));
        }
        foreach ([[$key => '#fff'], [$key => '#AABBCC;display:none'], [$toggle => 'maybe']] as $bad) {
            rejects(fn () => $cast->invoke(null, $bad, $types['footer'], 'component footer'));
            rejects(fn () => $overlay->invoke(null, $before, $bad, 'component footer settings'));
        }
    }
}
rejects(fn () => $overlay->invoke(null, [], ['unknown_icon_color' => '#123456'], 'component footer settings'));
rejects(fn () => $overlay->invoke(null, [], ['home_icon_fill_color' => '#123456'], 'component header settings'));
echo "$count footer icon schema checks passed.\n";
