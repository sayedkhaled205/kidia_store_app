<?php
namespace App\Support;

/** Public preferences only. Never copy an arbitrary store settings payload. */
final class AppMeasurementPolicy
{
    public const KEY = 'app_measurement_v1';
    public static function read(array $settings): array
    {
        $raw = is_array($settings[self::KEY] ?? null) ? $settings[self::KEY] : [];
        $result = ['version' => max(0, (int) ($raw['version'] ?? 0))];
        foreach (['analytics', 'advertising', 'crashes', 'performance', 'meta_manual_events_only'] as $key) {
            $result[$key] = ($raw[$key] ?? false) === true;
        }
        $id = $raw['meta_app_id'] ?? '';
        $result['meta_app_id'] = is_string($id) && preg_match('/^[1-9][0-9]{0,63}$/D', $id) ? $id : '';
        return $result;
    }

    public static function replace(array $settings, array $input, int $expectedVersion): array
    {
        $current = self::read($settings);
        if ($current['version'] !== $expectedVersion) throw new \DomainException('stale_measurement_settings');
        $next = self::read([self::KEY => $input]);
        $next['version'] = $current['version'] + 1;
        $settings[self::KEY] = $next;
        return $settings;
    }

    public static function enabled(array $preferences, bool $firebaseReady, bool $analyticsLinked): array
    {
        return [
            'analytics' => $preferences['analytics'] && $firebaseReady && $analyticsLinked,
            'advertising' => $preferences['advertising'] && $preferences['meta_manual_events_only'] && $preferences['meta_app_id'] !== '',
            'crashes' => $preferences['crashes'] && $firebaseReady,
            'performance' => $preferences['performance'] && $firebaseReady,
        ];
    }
}
