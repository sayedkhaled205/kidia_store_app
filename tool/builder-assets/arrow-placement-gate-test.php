<?php
declare(strict_types=1);
require $argv[1];
$class=new ReflectionClass('App\\Services\\SavedBuilderNativeDesign');
$count=0;
foreach (['quick_links'=>'quickLinkSizes','product_grid'=>'productLayout'] as $kind=>$method) {
    $guard=$class->getMethod($method); $parse=$class->getMethod('homeSettings');
    foreach (['inside','outside'] as $placement) {
        $raw=['arrow_placement'=>$placement]; $guard->invoke(null,$raw);
        if ($parse->invoke(null,$kind,$raw)['arrow_placement']!==$placement) throw new RuntimeException('Placement dropped');
        $count++;
    }
    $guard->invoke(null,[]);
    if ($parse->invoke(null,$kind,[])!==[]) throw new RuntimeException('Legacy state mutated');
    $count++;
    foreach (['',null,[],false,0,'overlay','javascript:x'] as $value) {
        try { $guard->invoke(null,['arrow_placement'=>$value]); }
        catch (RuntimeException $e) {$count++; continue;}
        throw new RuntimeException('Invalid placement accepted');
    }
}
echo "Arrow placement central gate: $count checks passed.\n";
