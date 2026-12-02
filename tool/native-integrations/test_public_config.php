<?php
// Narrow contract fixture: no Laravel database, accounts or provider requests.
namespace App\Models { class Store { public array $settings = []; public string $site_url = 'https://shop.test'; } }
namespace App\Services {
    class StoreNotifications { public mixed $value; public function project($store) { return $this->value; } }
    class ConnectedStorePush { public array $value = []; public function config($store, $platform) { return $this->value; } }
}
namespace {
function data_get($value, $path, $default = null) { foreach (explode('.', $path) as $key) { if (!is_array($value) || !array_key_exists($key, $value)) return $default; $value = $value[$key]; } return $value; }
require __DIR__.'/backend/app/Support/AppMeasurementPolicy.php';
require __DIR__.'/backend/app/Services/AppMeasurement.php';
function check($condition, $message) { if (!$condition) throw new \RuntimeException($message); }
$store = new \App\Models\Store();
$notifications = new \App\Services\StoreNotifications();
$push = new \App\Services\ConnectedStorePush();
$service = new \App\Services\AppMeasurement($notifications, $push);
$notifications->value = (object) ['status'=>'ready','android_app_id'=>'1:123:android:abcd','ios_app_id'=>'1:123:ios:abcd',
    'android_package'=>'app.example.store','ios_bundle_id'=>'app.example.store','google_project_id'=>'example-project',
    'google_project_number'=>'123','metadata'=>['google_analytics'=>['status'=>'linked','property'=>'properties/42']]];
$public = ['apiKey'=>'public_client_key_123456789','appId'=>'1:123:android:abcd','projectId'=>'example-project','messagingSenderId'=>'123'];
$push->value = ['firebaseOptions'=>$public, 'private_sibling'=>'must-not-export'];
$store->settings = \App\Support\AppMeasurementPolicy::replace([], ['analytics'=>true,'crashes'=>true,'performance'=>true], 0);
$result = $service->publicConfig($store,'android');
$actual = $result['firebase']; ksort($actual); ksort($public);
check($actual === $public, 'Only verified public keys exported');
check($result['enabled']['analytics'] === true, 'Linked Google project enables analytics');
check(!str_contains(json_encode($result), 'must-not-export'), 'Sibling private field escaped');
$push->value['firebaseOptions']['apiKey'] = ['unexpected'=>'private-marker'];
check($service->publicConfig($store,'android')['firebase'] === null, 'Array apiKey accepted');
$push->value = ['firebaseOptions'=>$public + ['storageBucket'=>['unexpected'=>'private-marker']]];
$result = $service->publicConfig($store,'android');
check(!isset($result['firebase']['storageBucket']), 'Nested bucket exported');
$push->value['firebaseOptions']['projectId'] = 'other-project';
check($service->publicConfig($store,'android')['firebase'] === null, 'Mismatched project accepted');
$push->value = ['firebaseOptions'=>$public];
$notifications->value->metadata = [];
$result = $service->publicConfig($store,'android');
check($result['enabled']['analytics'] === false, 'Missing Google linkage enabled analytics');
check($result['enabled']['crashes'] === true, 'Optional crashes incorrectly require analytics');
$notifications->value->status = 'pending';
check($service->publicConfig($store,'android')['firebase'] === null, 'Unready project exported');
echo "Public measurement configuration contract passed.\n";
}
