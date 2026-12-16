<?php
/** Offline dispatch contract. All external dependencies, including HTTP and keys, are fixtures. */
namespace App\Models {
    #[\AllowDynamicProperties]
    class Record {
        public bool $exists = true;
        public function __construct(public string $id) {}
        public function getKey(): string { return $this->id; }
    }
    class Store extends Record {}
    class BuildIntent extends Record {}
    class ApkBuild extends Record {
        public static int $highest = 20;
        public static function query() { return new self('query'); }
        public function whereHas($path, $callback) { $callback($this); return $this; }
        public function where(...$args) { return $this; }
        public function max($field) { return self::$highest; }
    }
}
namespace Illuminate\Support\Facades {
    class Storage {
        public static array $snapshot;
        public static function disk($name) { return new self; }
        public function get($path) { return json_encode(self::$snapshot, JSON_THROW_ON_ERROR); }
    }
    class Http {
        public static array $requests = [];
        public static function acceptJson() { return new self; }
        public function asJson() { return $this; }
        public function withHeaders($headers) { return $this; }
        public function timeout($seconds) { return $this; }
        public function post($url, $payload) { self::$requests[] = $payload; return $this; }
        public function failed() { return false; }
        public function json($key) { return 'fixture-build'; }
    }
}
namespace App\Services {
    class StoreNotifications { public function forActivation($activation) { return $activation; } }
    class NativeSigningRegistry {
        public static bool $verified = true;
        public function dualReleaseIdentity($store, $project, $package) {
            if (!self::$verified || $package !== 'app.customer.store') return null;
            return ['android_signing_provider' => 'server', 'android_certificate_sha256' => str_repeat('a', 64),
                'minimum_build_number' => 20, 'workflow_id' => 'combined', 'bundle_id' => 'app.store.ios',
                'team_id' => 'A', 'profile_uuid' => 'P', 'certificate_sha256' => 'C', 'signing_group' => 'group'];
        }
    }
    class NativeBuildRouting { public static function environment($build, $snapshot) { return ['STORE_URL' => $build->store_url]; } }
    class SavedBuilderNativeDesign { const REVISION = 10; }
    class LiveAppDesign {
        public static function query($store) { return new self; }
        public function where(...$args) { return $this; }
        public function orderByDesc($column) { return $this; }
        public function first() { return null; }
    }
    class AndroidQaSigningIdentity { public function variables($package) { return ['MOBISHOP_QA_KEYSTORE' => 'fixture']; } }
    class AndroidReleaseSigningIdentity {
        public function variables($store, $row) { return ['CM_KEYSTORE' => 'fixture']; }
    }
}
namespace {
    use App\Models\{ApkBuild, BuildIntent, Store};
    use App\Services\{CodemagicClient, NativeSigningRegistry};
    use Illuminate\Support\Facades\{Http, Storage};
    require __DIR__.'/backend/app/Services/CodemagicClient.php';
    function config($key, $default = null) { return $default ?? 'fixture'; }
    function app($class) { return new $class(); }
    function url($path) { return 'https://api.example'.$path; }
    function check(bool $ok) { if (!$ok) throw new RuntimeException('Android dispatch assertion failed'); }
    function blocked(callable $dispatch) {
        $count = count(Http::$requests);
        try { $dispatch(); } catch (RuntimeException $e) { check(count(Http::$requests) === $count); return; }
        throw new RuntimeException('Invalid release was accepted');
    }
    $store = new Store('one');
    $store->user_id = $store->public_id = 'store';
    $store->site_url = 'https://store.example';
    $store->platform = 'woocommerce';
    $intent = new BuildIntent('approved');
    $intent->user_id = 'store';
    $intent->store_id = 'one';
    $intent->status = 'ready';
    $build = new ApkBuild('request');
    $build->activation = (object)['license' => (object)['store' => $store]];
    $build->metadata = ['build_intent_id' => 'approved', 'build_targets' => ['android']];
    $build->settings_archive_path = 'fixture';
    $build->store_url = $store->site_url;
    $build->push_config_url = $store->site_url.'/wp-json/mobishop/v1/push/config';
    $build->store_locale = 'en';
    $build->version_name = '1.0.0';
    $build->version_code = 21;
    $build->package_name = 'app.customer.store';
    $build->app_name = 'Test';
    $bundle = base64_encode('{}');
    Storage::$snapshot = ['builder_project' => 'central-builder', 'registered_android' => true,
        'native_design_revision' => ['producer' => 10, 'saved_at' => 'today', 'sha256' => hash('sha256', $bundle)],
        'build' => ['dartDefines' => ['APP_DESIGN_BUNDLE' => $bundle]]];
    $commit = str_repeat('a', 40);
    $client = fn() => CodemagicClient::forRegisteredAndroid($store, $intent, 21, $commit, ['google', 'facebook_native']);

    (new CodemagicClient)->start($build);
    $qa = Http::$requests[0]['environment']['variables'];
    check($qa['MOBISHOP_ANDROID_BUILD_MODE'] === 'qa' && isset($qa['MOBISHOP_QA_KEYSTORE']) && !isset($qa['CM_KEYSTORE']));
    $once = $client();
    check($once->start($build) === 'fixture-build');
    $payload = Http::$requests[1];
    $vars = $payload['environment']['variables'];
    check($payload['workflowId'] === 'mobishop-release' && !isset($payload['environment']['groups']));
    check($payload['branch'] === 'codex/registered-android-'.$commit
        && $vars['MOBISHOP_REQUIRED_ANDROID_LOGIN'] === 'google,facebook_native');
    check($vars['MOBISHOP_ANDROID_BUILD_MODE'] === 'release' && isset($vars['CM_KEYSTORE'])
        && $vars['MOBISHOP_EXPECTED_ANDROID_COMMIT'] === $commit && $vars['PUSH_CONFIG_URL'] === $build->push_config_url);
    check(!preg_grep('/^(IOS_|APPLE_|MOBISHOP_QA_)/', array_keys($vars)));
    blocked(fn() => $once->start($build));
    foreach (['metadata' => [], 'package_name' => 'app.other', 'version_code' => 20,
              'store_url' => 'https://other.example', 'push_config_url' => 'https://other.example/push'] as $key => $value) {
        $invalid = clone $build;
        $invalid->$key = $value;
        blocked(fn() => $client()->start($invalid));
    }
    $other = clone $store;
    $other->public_id = 'other';
    blocked(fn() => CodemagicClient::forRegisteredAndroid($other, $intent, 21, $commit, [])->start($build));
    ApkBuild::$highest = 21;
    blocked(fn() => $client()->start($build));
    ApkBuild::$highest = 20;
    NativeSigningRegistry::$verified = false;
    blocked(fn() => $client()->start($build));
    NativeSigningRegistry::$verified = true;
    Storage::$snapshot['build_targets'] = ['android', 'ios'];
    blocked(fn() => $client()->start($build));
    (new CodemagicClient)->start($build);
    check(count(Http::$requests) === 3 && Http::$requests[2]['workflowId'] === 'combined');
    echo "Registered Android, QA isolation, combined and rejected requests passed (offline).\n";
}
