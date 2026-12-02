<?php
declare(strict_types=1);

namespace App\Models {
    class ApkBuild {
        public object $activation;
        public function __construct(object $store) {
            $this->activation = (object) ['license' => (object) ['store' => $store]];
        }
    }
}

namespace App\Services {
    final class SavedBuilderNativeDesign { public const REVISION = 'saved-native-design83-all3'; }
    final class LiveAppDesign {
        public static array $rows = [];
        public static array $calls = [];
        public static ?object $forced = null;
        public static function query(object $store): FloorQuery {
            self::$calls[] = ['query', $store];
            return new FloorQuery($store);
        }
    }
    final class FloorQuery {
        private ?string $digest = null;
        public function __construct(private object $store) {}
        public function where(string $field, string $digest): self {
            if ($field !== 'digest') throw new \RuntimeException('UNEXPECTED_FILTER');
            LiveAppDesign::$calls[] = ['where', $field, $digest];
            $this->digest = $digest;
            return $this;
        }
        public function orderByDesc(string $field): self {
            if ($field !== 'id') throw new \RuntimeException('UNEXPECTED_ORDER');
            LiveAppDesign::$calls[] = ['orderByDesc', $field];
            return $this;
        }
        public function first(): ?object {
            LiveAppDesign::$calls[] = ['first'];
            if (LiveAppDesign::$forced !== null) return LiveAppDesign::$forced;
            $rows = array_values(array_filter(LiveAppDesign::$rows,
                fn($row) => $row->store === $this->store && $row->digest === $this->digest));
            usort($rows, fn($a, $b) => $b->id <=> $a->id);
            return $rows[0] ?? null;
        }
    }
}

namespace {
    use App\Models\ApkBuild;
    use App\Services\{CodemagicClient, LiveAppDesign, SavedBuilderNativeDesign};

    $file = $argv[1] ?? __DIR__ . '/backend/app/Services/CodemagicClient.php';
    require $file;
    $client = new CodemagicClient();
    $method = new ReflectionMethod(CodemagicClient::class, 'nativeDesignMinimumRevision');
    $store = (object) ['id' => 'synthetic-store'];
    $other = (object) ['id' => 'other-store'];
    $build = new ApkBuild($store);
    $bundle = base64_encode('{"home":{"blocks":[]},"synthetic":true}');
    $digest = hash('sha256', $bundle);
    $snapshot = ['builder_project' => 'central-builder', 'native_design_revision' => [
        'producer' => SavedBuilderNativeDesign::REVISION, 'saved_at' => '2026-12-02T17:44:00+00:00', 'sha256' => $digest,
    ], 'build' => ['dartDefines' => ['APP_DESIGN_BUNDLE' => $bundle, 'UNCHANGED_DEFINE' => 'keep']]];
    $checks = [];
    function checkFloor(bool $ok, string $label): void {
        global $checks;
        if (!$ok) throw new RuntimeException('FAILED: ' . $label);
        $checks[] = $label;
    }
    function resetFloor(): void { LiveAppDesign::$rows = []; LiveAppDesign::$calls = []; LiveAppDesign::$forced = null; }
    function publicationFloor(mixed $id, object $store, string $bundle): object {
        return (object) ['id' => $id, 'store' => $store, 'bundle' => $bundle, 'digest' => hash('sha256', $bundle)];
    }
    function rejectsFloor(callable $run, string $label): void {
        try { $run(); } catch (RuntimeException $error) {
            checkFloor(!str_contains($error->getMessage(), 'synthetic-store'), $label);
            return;
        }
        throw new RuntimeException('FAILED rejection: ' . $label);
    }

    foreach (['wordpress-plugin', 'other', null] as $project) {
        resetFloor();
        checkFloor($method->invoke($client, $build, ['builder_project' => $project, 'native_design_revision' => 'invalid']) === null,
            'unrelated project returns null: ' . ($project ?? 'missing'));
        checkFloor(LiveAppDesign::$calls === [], 'unrelated project makes no query: ' . ($project ?? 'missing'));
    }

    foreach ([119, 120, '120'] as $id) {
        resetFloor(); LiveAppDesign::$rows = [publicationFloor($id, $store, $bundle)];
        $before = serialize($snapshot);
        checkFloor($method->invoke($client, $build, $snapshot) === (string) $id, 'matching publication floor ' . gettype($id) . (string) $id);
        checkFloor(serialize($snapshot) === $before, 'snapshot untouched ' . gettype($id) . (string) $id);
        checkFloor(LiveAppDesign::$calls === [['query', $store], ['where', 'digest', $digest], ['orderByDesc', 'id'], ['first']],
            'store/digest/latest query contract ' . gettype($id) . (string) $id);
    }

    resetFloor();
    LiveAppDesign::$rows = [publicationFloor(120, $store, $bundle), publicationFloor(121, $store, base64_encode('newer different design'))];
    checkFloor($method->invoke($client, $build, $snapshot) === '120', 'concurrent latest121 keeps matching snapshot120');

    resetFloor(); LiveAppDesign::$rows = [publicationFloor(119, $store, $bundle), publicationFloor(120, $store, $bundle)];
    checkFloor($method->invoke($client, $build, $snapshot) === '120', 'same digest selects latest matching publication');

    resetFloor();
    checkFloor($method->invoke($client, $build, $snapshot) === null, 'valid saved-only snapshot has no floor');
    checkFloor(count(LiveAppDesign::$calls) === 4, 'saved-only lookup remains bounded');

    resetFloor(); LiveAppDesign::$rows = [publicationFloor(120, $other, $bundle)];
    checkFloor($method->invoke($client, $build, $snapshot) === null, 'other store publication cannot supply floor');

    foreach ([null, '120', 120, [], ['sha256' => $digest]] as $index => $revision) {
        resetFloor(); $changed = $snapshot; $changed['native_design_revision'] = $revision;
        rejectsFloor(fn() => $method->invoke($client, $build, $changed), 'invalid metadata ' . $index);
        checkFloor(LiveAppDesign::$calls === [], 'invalid metadata performs no query ' . $index);
    }

    foreach (['sha256' => str_repeat('0', 64), 'producer' => 'wrong-producer', 'saved_at' => ''] as $key => $value) {
        resetFloor(); $changed = $snapshot; $changed['native_design_revision'][$key] = $value;
        rejectsFloor(fn() => $method->invoke($client, $build, $changed), 'metadata mismatch ' . $key);
        checkFloor(LiveAppDesign::$calls === [], 'metadata mismatch performs no query ' . $key);
    }
    foreach (['', null, 120] as $index => $value) {
        resetFloor(); $changed = $snapshot; $changed['build']['dartDefines']['APP_DESIGN_BUNDLE'] = $value;
        rejectsFloor(fn() => $method->invoke($client, $build, $changed), 'invalid snapshot bundle ' . $index);
        checkFloor(LiveAppDesign::$calls === [], 'invalid snapshot bundle performs no query ' . $index);
    }
    foreach ([0, -1, '0', '-1', '1.5', 1.5, true, null] as $index => $id) {
        resetFloor(); LiveAppDesign::$forced = publicationFloor($id, $store, $bundle);
        rejectsFloor(fn() => $method->invoke($client, $build, $snapshot), 'invalid publication id ' . $index);
    }
    foreach (['bundle' => 'corrupt stored bytes', 'digest' => str_repeat('0', 64)] as $key => $value) {
        resetFloor(); LiveAppDesign::$forced = publicationFloor(120, $store, $bundle); LiveAppDesign::$forced->$key = $value;
        rejectsFloor(fn() => $method->invoke($client, $build, $snapshot), 'corrupt publication ' . $key);
    }
    $source = file_get_contents($file);
    checkFloor(substr_count($source, '"APP_DESIGN_MIN_REVISION" => $this->nativeDesignMinimumRevision($build, $snapshot),') === 1,
        'one payload injection uses tested helper');
    checkFloor(str_contains($source, '...NativeBuildRouting::environment($build, $snapshot),'), 'existing routing environment retained');
    checkFloor(str_contains($source, '...$this->nativeIdentityVariables($snapshot),'), 'existing identity environment retained');
    checkFloor(str_contains($source, 'static fn ($value): bool => $value !== null && $value !== ""'), 'null floor uses existing payload filter');
    echo json_encode(['passed' => count($checks), 'checks' => $checks, 'http_called' => false,
        'database_connected' => false, 'actual_private_helper_via_reflection' => true], JSON_PRETTY_PRINT | JSON_THROW_ON_ERROR) . PHP_EOL;
}
