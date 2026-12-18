<?php
// Offline controller contract tests. Run with PHP 8.3 CLI, without Laravel, a database or a network.
declare(strict_types=1);

namespace {
    if (PHP_SAPI !== 'cli') {
        exit;
    }
    error_reporting(E_ALL);
    set_error_handler(static function ($severity, $message, $file, $line): never {
        throw new ErrorException($message, 0, $severity, $file, $line);
    });
}

namespace App\Http\Controllers {
    class Controller {}
}

namespace App\Http\Controllers\Portal {
    // Advance the approval deadline without sleeping or modifying session values.
    function time(): int { return \Fixture::$now; }
}

namespace App\Models {
    final class Store extends \stdClass
    {
        public static array $records = [];
        public $plugin_version = null;
        public $platform_store_domain = null;
        public $wordpress_user = null;
        public $wordpress_application_password = null;
        public $connection_status = 'ready_to_connect';

        public function __construct(array $values)
        {
            $this->forceFill($values)->save();
        }

        public function forceFill(array $values): self
        {
            foreach ($values as $key => $value) $this->$key = $value;
            return $this;
        }

        public function save(): void { self::$records[$this->public_id] = $this; }
        public function isOdoo(): bool { return $this->platform === 'odoo'; }
        public function isShopify(): bool { return $this->platform === 'shopify'; }
        public static function query(): StoreQuery { return new StoreQuery(self::$records); }
    }

    final class StoreQuery
    {
        public function __construct(private array $rows) {}
        public function where(string $field, mixed $value): self
        {
            $this->rows = array_filter($this->rows, fn ($row) => $row->$field === $value);
            return $this;
        }
        public function first(): ?Store { return reset($this->rows) ?: null; }
    }
}

namespace App\Services {
    use App\Models\Store;

    final class StoreConnectionService
    {
        public array $syncs = [];
        public string $outcome = 'ok';
        public function normalizeUrl(string $url): string { return rtrim($url, '/'); }
        public function inspect(string $url): array
        {
            return [
                'ok' => true, 'platform' => 'woocommerce', 'name' => 'Test shop',
                'logo_url' => null, 'connector_version' => null,
            ];
        }
        public function installAndSync(Store $store, string $login, string $password): array
        {
            $this->syncs[] = $store->public_id;
            if ($this->outcome === 'exception') throw new \RuntimeException('Synthetic sync failure');
            $ok = $this->outcome === 'ok' && $login === 'fixture' && $password === 'test-only';
            if ($ok) $store->connection_status = 'connected';
            return ['ok' => $ok, 'message' => $ok ? 'Connected' : 'Failure from adapter'];
        }
    }
}

namespace Illuminate\Support {
    final class Str
    {
        public static function random(int $length): string { return bin2hex(random_bytes(intdiv($length, 2))); }
        public static function uuid(): string { return 'store-'.self::random(12); }
    }
}

namespace Illuminate\Http {
    final class Request
    {
        public function __construct(
            private \Owner $owner,
            private \Session $session,
            private array $query,
            private string $route,
        ) {}
        public function user(): \Owner { return $this->owner; }
        public function session(): \Session { return $this->session; }
        public function routeIs(string $name): bool { return $name === $this->route; }
        public function boolean(string $key): bool { return filter_var($this->query($key), FILTER_VALIDATE_BOOLEAN); }
        public function query(string $key): mixed { return $this->query[$key] ?? null; }
        public function only(array $keys): array { return array_intersect_key($this->query, array_flip($keys)); }
        public function validate(array $rules): array
        {
            if (\validator($this->query, $rules)->fails()) throw new \InvalidArgumentException('Bad request fixture');
            return $this->only(array_keys($rules));
        }
    }

    final class Response
    {
        public array $headers = [];
        public function __construct(public string $view, public array $data) {}
        public function header(string $name, string $value): self { $this->headers[$name] = $value; return $this; }
    }

    final class RedirectResponse
    {
        public array $errors = [];
        public array $flash = [];
        public function __construct(public string $route, public array $params = [], public string $url = '') {}
        public function withErrors(array $errors): self { $this->errors = $errors; return $this; }
        public function with(string $key, string $value): self { $this->flash[$key] = $value; return $this; }
        public function withInput(): self { return $this; }
    }
}

namespace {
    use App\Http\Controllers\Portal\StoreController;
    use App\Models\Store;
    use App\Services\StoreConnectionService;
    use Illuminate\Http\{RedirectResponse, Request, Response};

    final class Session
    {
        private array $data = [];
        public function get(string $key, mixed $default = null): mixed
        {
            $value = $this->data;
            foreach (explode('.', $key) as $part) $value = $value[$part] ?? null;
            return $value ?? $default;
        }
        public function has(string $key): bool { return $this->get($key) !== null; }
        public function put(string $key, mixed $value): void
        {
            $entry = &$this->data;
            foreach (explode('.', $key) as $part) $entry = &$entry[$part];
            $entry = $value;
        }
        public function pull(string $key): mixed
        {
            $parts = explode('.', $key);
            $leaf = array_pop($parts);
            $entry = &$this->data;
            foreach ($parts as $part) {
                if (!isset($entry[$part])) return null;
                $entry = &$entry[$part];
            }
            $value = $entry[$leaf] ?? null;
            unset($entry[$leaf]);
            return $value;
        }
    }

    final class Owner
    {
        public function __construct(public int $id) {}
        public function stores(): self { return $this; }
        public function create(array $values): Store { return new Store(['user_id' => $this->id] + $values); }
    }

    final class Fixture
    {
        public static int $now = 1800000000;
        public static string $client = '0123456789abcdef0123456789abcdef';
        public static array $warnings = [];
    }

    function config(string $key): string
    {
        return match ($key) {
            'services.portal.wordpress_app_id' => 'test-portal',
            'services.shopify.client_id' => Fixture::$client,
        };
    }
    function route(string $name, array $params): string { return 'https://portal.test/'.$name.'?'.http_build_query($params); }
    function redirect(): object
    {
        return new class {
            public function away(string $url): RedirectResponse { return new RedirectResponse('away', [], $url); }
            public function route(string $name, array $params = []): RedirectResponse { return new RedirectResponse($name, $params); }
        };
    }
    function back(): RedirectResponse { return new RedirectResponse('back'); }
    function response(): object
    {
        return new class {
            public function view(string $name, array $data): Response { return new Response($name, $data); }
        };
    }
    function logger(): object
    {
        return new class {
            public function warning(string $message, array $context): void { Fixture::$warnings[] = [$message, $context]; }
        };
    }
    function report(Throwable $e): never { throw $e; }
    function abort_unless(bool $ok, int $status): void { if (!$ok) throw new RuntimeException('aborted', $status); }
    function validator(array $data, array $rules): object
    {
        return new class($data, $rules) {
            public function __construct(private array $data, private array $rules) {}
            public function fails(): bool
            {
                foreach ($this->rules as $key => $rules) {
                    $value = $this->data[$key] ?? null;
                    if (!is_string($value) || trim($value) === '') return true;
                    foreach ($rules as $rule) {
                        if (str_starts_with($rule, 'max:') && strlen($value) > (int) substr($rule, 4)) return true;
                    }
                }
                return false;
            }
        };
    }

    require __DIR__.'/portal/app/Http/Controllers/Portal/StoreController.php';
    function check(bool $ok, string $label): void
    {
        if (!$ok) throw new RuntimeException("FAILED: $label");
        echo "PASS $label\n";
    }
    function approval(RedirectResponse $response, Store $store): string
    {
        [$destination, $query] = explode('?', $response->url, 2);
        parse_str($query, $args);
        parse_str(parse_url($args['success_url'], PHP_URL_QUERY), $success);
        $state = $success['s'];
        if ($destination !== rtrim($store->site_url, '/').'/wp-admin/authorize-application.php'
            || $args['app_name'] !== 'WooMobile' || $args['app_id'] !== 'test-portal'
            || !preg_match('/^[a-zA-Z0-9]{32}$/D', $state)
            || $args['success_url'] !== route('portal.wordpress.connected', ['s' => $state])
            || $args['reject_url'] !== route('portal.wordpress.rejected', ['s' => $state])) {
            throw new RuntimeException('Unexpected WordPress approval route or state');
        }
        return $state;
    }
    function fallback(RedirectResponse $response, Store $store): bool
    {
        return $response->route === 'portal.stores.connect' && $response->params['store'] === $store
            && $response->params['step'] === 'install' && isset($response->errors['connection']);
    }

    $session = new Session();
    $owner = new Owner(41);
    $service = new StoreConnectionService();
    $controller = new StoreController($service);
    $request = fn (array $query = [], string $route = 'portal.stores.connect', ?Owner $user = null)
        => new Request($user ?? $owner, $session, $query, $route);
    $create = fn (string $host, string $platform = 'woocommerce')
        => $owner->create(['public_id' => 'site-'.$host, 'domain' => $host, 'site_url' => 'https://'.$host, 'platform' => $platform]);
    $start = fn (Store $shop, array $query = []) => $controller->connect($request($query), $shop);
    $credentials = ['user_login' => 'fixture', 'password' => 'test-only'];
    $complete = fn (string $state, ?Owner $user = null)
        => $controller->connected($request(['s' => $state] + $credentials, 'portal.wordpress.connected', $user));

    $add = $request(['site_url' => 'https://alpha.test/shop/'], 'portal.stores.store');
    $first = $controller->store($add);
    $alpha = $first->data['store'];
    check($first->view === 'portal.wordpress-install' && $first->data['automatic'] === true
        && $first->headers['Cache-Control'] === 'private, no-store'
        && $first->headers['Referrer-Policy'] === 'no-referrer' && !$service->syncs,
        'New WooCommerce site starts the protected download and upload handoff only');
    $abandoned = approval($controller->store($add), $alpha);
    $retry = approval($start($alpha), $alpha);
    check($abandoned !== $retry && count(Store::$records) === 1 && !$service->syncs,
        'Retry after abandoned WordPress login issues a fresh approval for the same subdirectory site');
    $manual = $start($alpha, ['step' => 'install']);
    $blade = file_get_contents(__DIR__.'/portal/resources/views/portal/wordpress-install.blade.php');
    check($manual->view === 'portal.wordpress-install' && !$manual->data['automatic']
        && str_contains($blade, 'id="connector-download"') && str_contains($blade, '.zip"')
        && str_contains($blade, '/wp-admin/plugin-install.php?tab=upload')
        && str_contains($blade, "'step' => 'approve'") && str_contains($blade, '@if ($automatic)'),
        'Manual fallback exposes ZIP, WordPress upload and approval links without auto-handoff');
    check(fallback($controller->rejected($request(['s' => $abandoned])), $alpha)
        && isset($complete($abandoned)->errors['connection']) && !$service->syncs,
        'Rejection gives a manual retry and consumes only its own attempt');

    $beta = $create('beta.test');
    check($start($beta)->data['automatic'], 'Second site has its own first-visit handoff');
    $other = approval($start($beta, ['step' => 'approve']), $beta);
    $invalid = $complete($retry.'.nested');
    check(isset($invalid->errors['connection']) && !$service->syncs,
        'Malformed callback cannot access another session key or consume a real approval');
    check($complete($other)->params['store'] === $beta->public_id
        && $complete($retry)->params['store'] === $alpha->public_id
        && $service->syncs === [$beta->public_id, $alpha->public_id],
        'Overlapping approvals complete in reverse order against their own stores');
    check(isset($complete($other)->errors['connection']) && count($service->syncs) === 2,
        'Replayed success cannot sync again');

    $expired = approval($start($alpha), $alpha);
    Fixture::$now += 1801;
    check(isset($complete($expired)->errors['connection']) && count($service->syncs) === 2,
        'Expired approval cannot sync');
    $outside = new Owner(77);
    $blocked = false;
    try {
        $controller->connect($request([], 'portal.stores.connect', $outside), $alpha);
    } catch (RuntimeException $e) {
        $blocked = $e->getCode() === 404;
    }
    check($blocked && isset($controller->store($request(['site_url' => $alpha->site_url], 'portal.stores.store', $outside))->errors['site_url']),
        'Another owner cannot start a connection or re-add a claimed domain');
    $scoped = approval($start($alpha), $alpha);
    check(isset($complete($scoped, $outside)->errors['connection']) && count($service->syncs) === 2,
        'Approval is scoped to its owner even with the same session');
    $code = approval($start($alpha), $alpha);
    $foreign = $controller->connected(new Request($owner, new Session(), ['s' => $code] + $credentials, 'portal.wordpress.connected'));
    check(isset($foreign->errors['connection']) && count($service->syncs) === 2,
        'A different session cannot redeem an approval');
    $missing = $controller->connected($request(['s' => $code]));
    check(fallback($missing, $alpha) && isset($complete($code)->errors['connection']) && count($service->syncs) === 2,
        'Incomplete credentials require a new attempt without calling the adapter');

    $fresh = $create('fresh.test');
    $service->outcome = 'failed';
    $failure = $complete(approval($start($fresh, ['step' => 'approve']), $fresh));
    check(fallback($failure, $fresh) && $fresh->connection_status !== 'connected' && !$failure->flash,
        'Adapter failure returns to upload instructions without a success message');
    $service->outcome = 'exception';
    $error = $complete(approval($start($fresh, ['step' => 'approve']), $fresh));
    check(fallback($error, $fresh) && count(Fixture::$warnings) === 1
        && Fixture::$warnings[0][1] === ['type' => RuntimeException::class] && $fresh->connection_status !== 'connected',
        'Adapter exceptions use the retry route and log only the exception class');
    $service->outcome = 'ok';

    $installed = $create('installed.test');
    $launched = $controller->connect($request(['plugin_installed' => '1'], 'portal.connect.start'), $installed);
    check(approval($launched, $installed) !== '' && $installed->connection_status !== 'connected',
        'Plugin-initiated /connect skips the ZIP but still requires WordPress authorization');
    $plain = $create('plain.test');
    check($start($plain, ['plugin_installed' => '1'])->data['automatic'],
        'The installation hint is ignored outside the plugin entry route');
    $detected = $create('detected.test');
    $detected->plugin_version = '1.2.3';
    check(approval($start($detected), $detected) !== '', 'Detected connector goes directly to approval');

    $odoo = $create('erp.test', 'odoo');
    foreach (['connect', 'reconnect'] as $method) {
        $jump = $controller->$method($request(), $odoo);
        check($jump->route === 'portal.odoo.show' && $jump->params['store'] === $odoo->public_id,
            "Odoo $method opens its connection form");
    }

    $shopify = $create('shop.test', 'shopify');
    check(isset($start($shopify)->errors['connection']), 'Shopify requires an original myshopify.com domain');
    $shopify->platform_store_domain = 'Demo-Store.myshopify.com';
    check($start($shopify)->url === 'https://admin.shopify.com/store/demo-store/oauth/install?client_id='.Fixture::$client,
        'Shopify uses the merchant handle and official installation route');
    Fixture::$client = '';
    check(isset($start($shopify)->errors['connection']), 'Missing Shopify client configuration does not redirect away');
}
