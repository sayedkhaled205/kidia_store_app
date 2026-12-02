<?php
namespace App\Services;

use App\Models\Store;
use App\Support\AppMeasurementPolicy;

final class AppMeasurement
{
    public function __construct(private StoreNotifications $notifications, private ConnectedStorePush $push) {}

    public function publicConfig(Store $store, string $platform): array
    {
        if (!in_array($platform, ['android', 'ios'], true)) throw new \InvalidArgumentException('Invalid platform.');
        $prefs = AppMeasurementPolicy::read((array) $store->settings);
        $project = $this->notifications->project($store);
        $firebase = null;
        $nativeId = '';
        $linked = false;
        if ($project && $project->status === 'ready') {
            $raw = $this->push->config($store, $platform);
            $options = is_array($raw['firebaseOptions'] ?? null) ? $raw['firebaseOptions'] : [];
            $appId = $platform === 'android' ? $project->android_app_id : $project->ios_app_id;
            $nativeId = (string) ($platform === 'android' ? $project->android_package : $project->ios_bundle_id);
            if (($options['projectId'] ?? '') === $project->google_project_id &&
                ($options['appId'] ?? '') === $appId &&
                (string) ($options['messagingSenderId'] ?? '') === (string) $project->google_project_number &&
                is_string($options['apiKey'] ?? null) && preg_match('/^[A-Za-z0-9_-]{20,200}$/D', $options['apiKey']) &&
                str_contains((string) $appId, ':'.$platform.':') &&
                preg_match('/^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$/D', $nativeId)) {
                $firebase = ['apiKey'=>$options['apiKey'], 'appId'=>(string) $appId,
                    'messagingSenderId'=>(string) $project->google_project_number,
                    'projectId'=>(string) $project->google_project_id];
                if (is_string($options['storageBucket'] ?? null) && preg_match('/^[a-z0-9][a-z0-9.-]{2,220}$/D', $options['storageBucket'])) {
                    $firebase['storageBucket'] = $options['storageBucket'];
                }
                if ($platform === 'ios' && ($options['iosBundleId'] ?? null) === $nativeId) $firebase['iosBundleId'] = $nativeId;
            }
            $link = (array) data_get($project->metadata ?? [], 'google_analytics', []);
            $linked = ($link['status'] ?? '') === 'linked' && preg_match('#^properties/[0-9]+$#D', (string) ($link['property'] ?? '')) === 1;
        }
        return [
            'schema_version' => 1, 'store_origin' => rtrim($store->site_url, '/'),
            'platform' => $platform, 'settings_version' => $prefs['version'],
            'enabled' => AppMeasurementPolicy::enabled($prefs, $firebase !== null, $linked),
            'firebase' => $firebase, 'native_application_id' => $firebase !== null ? $nativeId : '',
            'meta_app_id' => $prefs['meta_app_id'], 'meta_manual_events_only' => $prefs['meta_manual_events_only'],
        ];
    }
}
