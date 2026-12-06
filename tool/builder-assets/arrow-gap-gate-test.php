<?php
declare(strict_types=1);
require $argv[1];
$class = new ReflectionClass('App\\Services\\SavedBuilderNativeDesign');
$parse = $class->getMethod('homeSettings');
$count = 0;
foreach (['quick_links'=>'quickLinkSizes','product_grid'=>'productLayout'] as $kind=>$method) {
    $guard=$class->getMethod($method);
    foreach ([0,4.5,24,'0','4.5','24'] as $value) {
        $raw=['arrow_gap'=>$value,'title'=>'Keep me','arrow_placement'=>'outside'];
        $guard->invoke(null,$raw);
        $saved=$parse->invoke(null,$kind,$raw);
        if ($saved['arrow_gap'] != $value || !is_numeric($saved['arrow_gap']) || is_string($saved['arrow_gap']) || $saved['title'] !== 'Keep me') throw new RuntimeException('Numeric roundtrip');
        $count++;
    }
    foreach ([[],['arrow_gap'=>null],['arrow_gap'=>'']] as $raw) {
        $guard->invoke(null,$raw);
        if ($parse->invoke(null,$kind,$raw)!==[]) throw new RuntimeException('Legacy state changed');
        $count++;
    }
    foreach ([false,true,[],new stdClass(),INF,NAN,'NaN','Infinity','4px','1e1',' ',-0.1,24.1,25] as $value) {
        foreach ([$guard,$parse] as $call) {
            try { $call->invokeArgs(null,$call===$guard ? [['arrow_gap'=>$value]] : [$kind,['arrow_gap'=>$value]]); }
            catch (RuntimeException $e) { $count++; continue; }
            throw new RuntimeException('Invalid spacing accepted');
        }
    }
}
echo "Arrow spacing central gate: $count checks passed.\n";
