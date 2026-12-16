<?php

namespace App\Services;

use App\Models\ApkBuild;
use App\Models\BuildIntent;
use App\Models\Store;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use RuntimeException;
use Throwable;

class CodemagicClient
{
    // Only a one-shot operator process may opt in. No request or snapshot
    // field can turn a normal Android test request into a signed release.
    private ?array $registeredAndroid = null;
    private bool $started = false;

    public static function forRegisteredAndroid(Store $store, BuildIntent $intent, int $version, string $commit, array $providers): self
    {
        if (PHP_SAPI !== 'cli' || !$store->exists || !$intent->exists || $intent->status !== 'ready'
            || (string) $intent->store_id !== (string) $store->getKey()
            || (string) $intent->user_id !== (string) $store->user_id || !$intent->getKey()
            || $version < 1 || $version > 2100000000 || !preg_match('/^[0-9a-f]{40}$/D', $commit)
            || array_diff($providers, ['google', 'facebook_native'])) {
            throw new RuntimeException('A verified Android operator request is required.');
        }
        $client = new self();
        $client->registeredAndroid = [
            'store' => (string) $store->public_id, 'owner' => (string) $store->user_id,
            'intent' => (string) $intent->getKey(), 'version' => $version, 'commit' => $commit,
            'providers' => implode(',', array_unique($providers)),
        ];
        return $client;
    }

    public function start(ApkBuild $build): string
    {
        $android = $this->registeredAndroid;
        if ($android !== null) {
            if ($this->started) throw new RuntimeException('This Android request was already attempted.');
            $this->started = true;
        }
        $token = (string) config("codemagic.api_token");
        $appId = (string) config("codemagic.app_id");
        $workflowId = (string) config("codemagic.workflow_id");
        $branch = (string) config("codemagic.branch");
        $snapshot = [];
        $dualBuild = false;
        // WordPress plugin requests use their own source branch. Central builder
        // requests retain the configured shared runtime branch.
        if ($build->settings_archive_path) {
            $snapshot = json_decode(
                Storage::disk("local")->get($build->settings_archive_path),
                true,
                512,
                JSON_THROW_ON_ERROR,
            );
            if (($snapshot["builder_project"] ?? null) === "wordpress-plugin" || (($snapshot["builder_project"] ?? null) === "central-builder" && !empty($snapshot["native_design_revision"]))) {
                $branch = (string) config("codemagic.wordpress_branch", "main");
                // Publish the accepted Native runtime to the explicit staging
                // build only. Other existing plugin source branches stay intact.
                if (strtolower((string) parse_url($build->store_url, PHP_URL_HOST)) === "staging.kidiastore.com") {
                    $branch = (string) config("codemagic.native_runtime_branch", "codex/unified-mobile-build");
                }
                $targets = $snapshot["build_targets"] ?? [];
                sort($targets);
                $dualBuild = $targets === ["android", "ios"];
                if ($dualBuild && $android === null) {
                    $firebase = app(StoreNotifications::class)->forActivation($build->activation) ?? $build->activation->firebaseProject;
                    $signing = app(NativeSigningRegistry::class)->dualReleaseIdentity(
                        $build->activation->license->store, $firebase, $build->package_name
                    );
                    if ($signing === null) {
                        throw new RuntimeException("Verified Android release signing and Apple signing are required for this store's combined build.");
                    }
                    $workflowId = $signing['workflow_id'];
                    $branch = (string) config("codemagic.native_runtime_branch", "codex/unified-mobile-build");
                }
            }
        }

        if (($snapshot["builder_project"] ?? null) === "central-builder"
            && isset($snapshot["native_design_revision"])) {
            $branch = (string) config("codemagic.native_runtime_branch", "codex/unified-mobile-build");
        }

        if ($android !== null) {
            $store = $build->activation->license->store;
            if ($android['store'] !== (string) $store->public_id || $android['owner'] !== (string) $store->user_id
                || $android['intent'] !== ($build->metadata['build_intent_id'] ?? null)
                || ($build->metadata['build_targets'] ?? null) !== ['android']
                || ($snapshot['builder_project'] ?? null) !== 'central-builder' || !empty($snapshot['build_targets'])
                || empty($snapshot['native_design_revision']) || $android['version'] !== (int) $build->version_code
                || $build->store_url !== rtrim($store->site_url, '/') || !$build->push_config_url
                || ($store->platform === 'woocommerce' && $build->push_config_url !== $build->store_url.'/wp-json/mobishop/v1/push/config')) {
                throw new RuntimeException('Android request does not match the approved store, intent or version.');
            }
            $highest = ApkBuild::query()->whereHas('activation.license', fn($q) => $q->where('store_id', $store->getKey()))
                ->where('id', '!=', $build->getKey())->max('version_code');
            if ($android['version'] <= (int) $highest) {
                throw new RuntimeException('A newer registered Android build number is required.');
            }
            $project = app(StoreNotifications::class)->forActivation($build->activation) ?? $build->activation->firebaseProject;
            $signing = app(NativeSigningRegistry::class)->dualReleaseIdentity($store, $project, $build->package_name);
            if (!$signing || ($signing['android_signing_provider'] ?? null) !== 'server'
                || $android['version'] < (int) ($signing['minimum_build_number'] ?? 1)) {
                throw new RuntimeException('A matching registered server-side Android release identity is required.');
            }
            $workflowId = 'mobishop-release';
            // The operator verifies this protected ref before making the request.
            $branch = 'codex/registered-android-'.$android['commit'];
        }
        $release = $dualBuild || $android !== null;

        if ($token === "" || $appId === "" || $workflowId === "" || $branch === "") {
            throw new RuntimeException(
                "Codemagic API token, app ID, workflow ID, or branch is not configured.",
            );
        }

        $apiUrl = rtrim((string) config("codemagic.api_url"), "/");
        $buildsUrl = str_ends_with($apiUrl, "/builds")
            ? $apiUrl
            : $apiUrl."/builds";

        // Keep the request limited to fields supported by Codemagic's Builds
        // API. Build machine selection belongs in codemagic.yaml; sending the
        // old top-level instanceType field can cause the API to reject the
        // whole request before a build is created.
        $payload = [
                "appId" => $appId,
                "workflowId" => $workflowId,
                "branch" => $branch,
                "labels" => ["customer-build", "request-".$build->getKey()],
                "environment" => [
                    "variables" => array_filter([
                        ...NativeBuildRouting::environment($build, $snapshot),
                        "APP_DESIGN_MIN_REVISION" => $this->nativeDesignMinimumRevision($build, $snapshot),
                        "STORE_NAME" => $build->app_name,
                        "IOS_BUNDLE_ID" => $dualBuild ? $signing['bundle_id'] : null,
                        "APPLE_TEAM_ID" => $dualBuild ? $signing['team_id'] : null,
                        "IOS_SIGNING_PROFILE_UUID" => $dualBuild ? $signing['profile_uuid'] : null,
                        "IOS_SIGNING_CERTIFICATE_SHA256" => $dualBuild ? $signing['certificate_sha256'] : null,
                        "MOBISHOP_ANDROID_BUILD_MODE" => $release ? 'release' : 'qa',
                        "MOBISHOP_REQUIRE_RELEASE_SIGNING" => $release ? 'true' : null,
                        "ANDROID_SIGNING_CERTIFICATE_SHA256" => $release ? $signing['android_certificate_sha256'] : null,
                    "APP_ICON_URL" => (string) ($snapshot["app_icon_url"] ?? ""),
                        "BUILD_VERSION_NAME" => (string) $build->version_name,
                        "BUILD_VERSION_CODE" => (string) $build->version_code,
                        "STORE_LOCALE" => $build->store_locale ?: "en",
                        ...$this->nativeIdentityVariables($snapshot),
                        "ANDROID_APPLICATION_ID" => $build->package_name,
                    "PUSH_CONFIG_URL" => $build->push_config_url,
                        "MOBISHOP_REQUEST_ID" => $build->getKey(),
                        "MOBISHOP_CALLBACK_URL" => url("/v1/codemagic/callback"),
                        "MOBISHOP_CALLBACK_TOKEN" => (string) config("codemagic.callback_token"),
                    ], static fn ($value): bool => $value !== null && $value !== ""),
                ],
            ];

        if ($android !== null) {
            $payload['environment']['variables']['MOBISHOP_EXPECTED_ANDROID_COMMIT'] = $android['commit'];
            $payload['environment']['variables']['MOBISHOP_REQUIRED_ANDROID_LOGIN'] = $android['providers'];
        }
        if (!$release) $payload['environment']['variables'] = array_merge($payload['environment']['variables'], app(AndroidQaSigningIdentity::class)->variables((string) $build->package_name));

        if ($release && ($signing['android_signing_provider'] ?? '') === 'server') {
            $payload['environment']['variables'] = array_merge($payload['environment']['variables'],
                app(AndroidReleaseSigningIdentity::class)->variables($build->activation->license->store, $signing));
        }
        if ($dualBuild && ($signing['signing_provider'] ?? 'secret_group') === 'secret_group') {
            $payload['environment']['groups'] = [$signing['signing_group']];
        }

        try {
            $response = Http::acceptJson()
                ->asJson()
                ->withHeaders(["x-auth-token" => $token])
                ->timeout(30)
                ->post($buildsUrl, $payload);
        } catch (Throwable $exception) {
            if ($android !== null) throw new RuntimeException('Android build response unknown. Check the provider before any retry.');
            throw new RuntimeException(
                "Could not connect to Codemagic: ".$exception->getMessage(),
                0,
                $exception,
            );
        }

        if ($response->failed()) {
            if ($android !== null) throw new RuntimeException('Android build request rejected (HTTP '.$response->status().').');
            throw new RuntimeException(
                "Codemagic rejected the build request (HTTP ".$response->status().")"
                .$this->errorDetails($response),
            );
        }

        $buildId = $response->json("buildId");
        if (!is_string($buildId) || $buildId === "") {
            throw new RuntimeException("Codemagic did not return a build ID.");
        }

        return $buildId;
    }

    public function status(string $buildId): array
    {
        $token = (string) config("codemagic.api_token");
        if ($token === "") {
            throw new RuntimeException("Codemagic API token is not configured.");
        }

        $url = rtrim((string) config("codemagic.status_api_url"), "/")
            ."/".rawurlencode($buildId);

        try {
            $response = Http::acceptJson()
                ->withHeaders(["x-auth-token" => $token])
                ->timeout(30)
                ->retry(2, 500, null, false)
                ->get($url);
        } catch (Throwable $exception) {
            throw new RuntimeException(
                "Could not read Codemagic build status: ".$exception->getMessage(),
                0,
                $exception,
            );
        }

        if ($response->failed()) {
            throw new RuntimeException(
                "Codemagic status request failed (HTTP ".$response->status().")"
                .$this->errorDetails($response),
            );
        }

        $data = $response->json("data");
        $payload = is_array($data) ? $data : $response->json();
        if (!is_array($payload)) {
            throw new RuntimeException(
                "Codemagic status response did not contain valid JSON.",
            );
        }

        return $payload;
    }

    public function cancel(string $buildId): void
    {
        $token = (string) config("codemagic.api_token");
        if ($token === "") {
            throw new RuntimeException("Codemagic API token is not configured.");
        }

        $apiUrl = rtrim((string) config("codemagic.api_url"), "/");
        $buildsUrl = str_ends_with($apiUrl, "/builds")
            ? $apiUrl
            : $apiUrl."/builds";
        $url = $buildsUrl."/".rawurlencode($buildId)."/cancel";

        try {
            $response = Http::acceptJson()
                ->withHeaders(["x-auth-token" => $token])
                ->timeout(30)
                ->retry(2, 500, null, false)
                ->post($url);
        } catch (Throwable $exception) {
            throw new RuntimeException(
                "Could not cancel the Codemagic build: ".$exception->getMessage(),
                0,
                $exception,
            );
        }

        if ($response->failed() && $response->status() !== 208) {
            throw new RuntimeException(
                "Codemagic cancel request failed (HTTP ".$response->status().")"
                .$this->errorDetails($response),
            );
        }
    }

    /** @return array{url:string,expires_at:string|null} */
    public function publicArtifactUrl(string $secureUrl, int $expiresAt): array
    {
        $token = (string) config("codemagic.api_token");
        if ($token === "") {
            throw new RuntimeException(
                "Codemagic API token is not configured.",
            );
        }

        $parts = parse_url($secureUrl);
        $path = is_array($parts)
            ? "/".ltrim((string) ($parts["path"] ?? ""), "/")
            : "";
        if (
            !is_array($parts)
            || strtolower((string) ($parts["scheme"] ?? "")) !== "https"
            || strtolower((string) ($parts["host"] ?? "")) !== "api.codemagic.io"
            || !str_starts_with($path, "/artifacts/")
        ) {
            throw new RuntimeException("Codemagic returned an invalid artifact URL.");
        }

        // Codemagic's build-status response currently exposes a fresh
        // short_lived_download_url. It is already a public signed URL and must
        // be returned directly; appending /public-url to it produces a 404.
        // The forced status sync before each download refreshes this value.
        if (str_starts_with(substr($path, strlen("/artifacts/")), ".")) {
            return [
                "url" => $secureUrl,
                "expires_at" => date(DATE_ATOM, $expiresAt),
            ];
        }

        $url = rtrim($secureUrl, "/")."/public-url";

        try {
            $response = Http::acceptJson()
                ->asJson()
                ->withHeaders(["x-auth-token" => $token])
                ->timeout(30)
                ->retry(2, 500, null, false)
                ->post($url, ["expiresAt" => $expiresAt]);
        } catch (Throwable $exception) {
            throw new RuntimeException(
                "Could not create the Codemagic download link: ".$exception->getMessage(),
                0,
                $exception,
            );
        }

        if ($response->failed()) {
            throw new RuntimeException(
                "Codemagic download-link request failed (HTTP ".$response->status().")"
                .$this->errorDetails($response),
            );
        }

        $publicUrl = $response->json("url");
        if (!is_string($publicUrl)
            || filter_var($publicUrl, FILTER_VALIDATE_URL) === false
            || strtolower((string) parse_url($publicUrl, PHP_URL_SCHEME)) !== "https") {
            throw new RuntimeException(
                "Codemagic did not return a valid public download URL.",
            );
        }

        return [
            "url" => $publicUrl,
            "expires_at" => is_string($response->json("expiresAt"))
                ? $response->json("expiresAt")
                : null,
        ];
    }

    private function errorDetails(Response $response): string
    {
        $details = $response->json("message")
            ?? $response->json("error.message")
            ?? $response->json("error")
            ?? $response->json("detail")
            ?? $response->json("details")
            ?? trim($response->body());

        if (is_array($details)) {
            $details = json_encode(
                $details,
                JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE,
            );
        }

        if (!is_string($details) || trim($details) === "") {
            return "";
        }

        return ": ".mb_substr(strip_tags(trim($details)), 0, 1000);
    }
    private function nativeDesignMinimumRevision(ApkBuild $build, array $snapshot): ?string
    {
        if (($snapshot['builder_project'] ?? null) !== 'central-builder') return null;
        $revision = $snapshot['native_design_revision'] ?? null;
        $bundle = $snapshot['build']['dartDefines']['APP_DESIGN_BUNDLE'] ?? null;
        $digest = is_array($revision) ? ($revision['sha256'] ?? null) : null;
        if (!is_array($revision) || ($revision['producer'] ?? null) !== SavedBuilderNativeDesign::REVISION
            || !is_string($revision['saved_at'] ?? null) || $revision['saved_at'] === ''
            || !is_string($bundle) || $bundle === '' || !is_string($digest)
            || !preg_match('/^[a-f0-9]{64}$/D', $digest) || !hash_equals($digest, hash('sha256', $bundle))) {
            throw new RuntimeException('Invalid Native design revision snapshot.');
        }
        $published = LiveAppDesign::query($build->activation->license->store)
            ->where('digest', $digest)->orderByDesc('id')->first();
        // Saved-only designs have no published revision to use as a floor.
        if ($published === null) return null;
        $id = $published->id;
        if ((!is_int($id) && !(is_string($id) && preg_match('/^[1-9][0-9]*$/D', $id))) || (int) $id <= 0
            || !is_string($published->bundle) || !is_string($published->digest)
            || !hash_equals($digest, $published->digest) || !hash_equals($digest, hash('sha256', $published->bundle))) {
            throw new RuntimeException('Invalid published Native design revision.');
        }
        return (string) $id;
    }

    private function nativeIdentityVariables(array $snapshot): array {
        $build = is_array($snapshot['build'] ?? null) ? $snapshot['build'] : [];
        $defines = is_array($build['dartDefines'] ?? null) ? $build['dartDefines'] : [];
        $application = is_array($snapshot['application'] ?? null) ? $snapshot['application'] : [];
        $result = [];
        $fields = ['STORE_DIRECTION' => 'direction', 'STORE_FONT_FAMILY' => 'fontFamily', 'STORE_PRIMARY_COLOR' => 'primaryColor', 'STORE_SECONDARY_COLOR' => 'secondaryColor', 'APP_ICON_SHAPE' => 'appIconShape'];
        foreach ($fields as $key => $field) {
            $value = $defines[$key] ?? $application[$field] ?? null;
            if (!is_string($value)) continue;
            $valid = match ($key) {
                'APP_ICON_SHAPE' => in_array($value, ['rounded_square', 'circle', 'square'], true),
                'STORE_DIRECTION' => in_array($value, ['rtl', 'ltr'], true),
                'STORE_FONT_FAMILY' => in_array($value, ['system', 'poppins', 'roboto', 'noto_sans_arabic', 'serif', 'monospace'], true),
                default => (bool) preg_match('/^#[a-fA-F0-9]{6}$/D', $value),
            };
            if ($valid) $result[$key] = $value;
        }
        return $result;
    }

}
