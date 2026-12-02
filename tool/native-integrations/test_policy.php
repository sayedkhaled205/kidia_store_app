<?php
require __DIR__.'/backend/app/Support/AppMeasurementPolicy.php';
use App\Support\AppMeasurementPolicy as Policy;
function check(bool $ok, string $message): void { if (!$ok) throw new RuntimeException($message); }
$empty = Policy::read([]);
foreach (['analytics','advertising','crashes','performance'] as $key) check(!$empty[$key], 'default disabled');
check(!Policy::read([Policy::KEY => ['analytics'=>'true','crashes'=>1]])['analytics'], 'strict booleans');
$settings = ['design'=>['revision'=>119], 'native_auth'=>['facebook_app_id'=>'123'], 'notifications'=>['enabled'=>true]];
$next = Policy::replace($settings, ['analytics'=>true,'advertising'=>true,'crashes'=>true,'performance'=>true,'meta_app_id'=>'123'], 0);
check(array_diff_key($next,[Policy::KEY=>null]) === $settings, 'unrelated settings preserved');
check($next[Policy::KEY]['version'] === 1, 'version advances');
try { Policy::replace($next, ['analytics'=>false], 0); throw new RuntimeException('stale save accepted'); }
catch (DomainException $expected) {}
$enabled = Policy::enabled(Policy::read($next), true, false);
check(!$enabled['analytics'] && !$enabled['advertising'] && $enabled['crashes'] && $enabled['performance'], 'provider readiness independent');
$next = Policy::replace($next, ['advertising'=>true,'meta_app_id'=>'123','meta_manual_events_only'=>true], 1);
$enabled = Policy::enabled(Policy::read($next), false, false);
check($enabled['advertising'] && !$enabled['analytics'], 'manual event prerequisites');
$next = Policy::replace($next, [], 2);
check(!array_filter(Policy::enabled(Policy::read($next), true, true)), 'withdraw all');
foreach (['1e10','123<script>',' person@example.com','0',str_repeat('1',65)] as $id) {
    check(Policy::read([Policy::KEY=>['meta_app_id'=>$id]])['meta_app_id'] === '', 'invalid Meta ID');
}
echo "Measurement policy checks passed.\n";
