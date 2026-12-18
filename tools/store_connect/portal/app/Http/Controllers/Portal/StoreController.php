<?php

namespace App\Http\Controllers\Portal;

use App\Http\Controllers\Controller;
use App\Models\Store;
use App\Services\StoreConnectionService;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Response;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Illuminate\Support\Facades\Http;
use Throwable;

class StoreController extends Controller
{
    public function __construct(private readonly StoreConnectionService $connections) {}

    public function store(Request $request): RedirectResponse|Response
    {
        $data = $request->validate([
            'site_url' => ['required', 'string', 'max:2048'],
        ]);

        try {
            $url = $this->connections->normalizeUrl($data['site_url']);
            $domain = strtolower((string) parse_url($url, PHP_URL_HOST));
            $existing = Store::query()->where('domain', $domain)->first();

            if ($existing && $existing->user_id !== $request->user()->id) {
                return back()->withErrors(['site_url' => 'This domain is already connected to another WooMobile account.']);
            }

            if ($existing) {
                if ($existing->isOdoo() && $existing->connection_status !== 'connected' && $existing->site_url !== $url) {
                    $existing->forceFill(['site_url' => $url])->save();
                }
                if ($existing->connection_status !== 'connected') {
                    return $this->connect($request, $existing);
                }
                return redirect()->route('portal.stores.index', ['store' => $existing->public_id])
                    ->with('status', 'This store is already in your account.');
            }

            $inspection = $this->connections->inspect($url);
            if (! $inspection['ok']) {
                return back()->withErrors(['site_url' => $inspection['message']])->withInput();
            }

            $store = $request->user()->stores()->create([
                'public_id' => (string) Str::uuid(),
                'name' => $inspection['name'],
                'site_url' => $url,
                'domain' => $domain,
                'logo_url' => $inspection['logo_url'],
                'status' => 'checked',
                'connection_status' => 'ready_to_connect',
                'platform' => $inspection['platform'],
                'platform_store_domain' => $inspection['platform_store_domain'] ?? null,
                'plugin_version' => $inspection['connector_version'] ?? null,
                'currency' => $inspection['currency'] ?? null,
                'connected_at' => null,
                'last_synced_at' => null,
                'settings' => ['preflight' => $inspection],
            ]);

            return $this->connect($request, $store);
        } catch (Throwable $exception) {
            report($exception);

            return back()->withErrors(['site_url' => 'WooMobile could not check this store. Confirm the domain and try again.'])->withInput();
        }
    }

    public function connect(Request $request, Store $store): RedirectResponse|Response
    {
        $this->authorizeStore($request, $store);

        if ($store->isShopify()) {
            return $this->connectShopify($request, $store);
        }

        if ($store->isOdoo()) {
            return redirect()->route('portal.odoo.show', ['store' => $store->public_id]);
        }

        // WooCommerce only. Track the handoff per owner and per site, never a
        // connection success. WordPress still authenticates every new attempt.
        $step = $request->query('step');
        $key = 'portal.wp_install_seen.'.$store->user_id.'.'.$store->public_id;
        $installed = $store->plugin_version || $store->connection_status === 'connected'
            || ($request->routeIs('portal.connect.start') && $request->boolean('plugin_installed'));
        $firstVisit = ! $installed && ! $request->session()->has($key);
        if ($step === 'install' || ($step !== 'approve' && $firstVisit)) {
            $request->session()->put($key, true);
            return response()->view('portal.wordpress-install', [
                'store' => $store,
                'automatic' => $firstVisit && $step !== 'install',
            ])->header('Cache-Control', 'private, no-store')->header('Referrer-Policy', 'no-referrer');
        }

        $state = Str::random(32);
        $attempts = array_filter((array) $request->session()->get('portal.wp_attempts', []),
            static fn ($entry) => ($entry['expires'] ?? 0) > time());
        $attempts[$state] = ['store' => $store->public_id, 'expires' => time() + 1800];
        $request->session()->put('portal.wp_attempts', array_slice($attempts, -12, null, true));

        $successUrl = route('portal.wordpress.connected', ['s' => $state]);

        $query = http_build_query([
            'app_name' => 'WooMobile',
            'app_id' => (string) config('services.portal.wordpress_app_id'),
            'success_url' => $successUrl,
            'reject_url' => route('portal.wordpress.rejected', ['s' => $state]),
        ]);

        return redirect()->away(rtrim($store->site_url, '/').'/wp-admin/authorize-application.php?'.$query);
    }

    private function takeAttempt(Request $request, string $provided): array
    {
        if (! preg_match('/^[a-zA-Z0-9]{32}$/D', $provided)) {
            return [];
        }
        $attempt = $request->session()->pull('portal.wp_attempts.'.$provided);
        if ($attempt) {
            return ($attempt['expires'] ?? 0) > time() ? ['state' => $provided] + $attempt : [];
        }
        // Keep already-open approvals working during rollout.
        $legacy = (array) $request->session()->get('portal.wordpress_connect', []);
        if (hash_equals((string) ($legacy['state'] ?? ''), $provided)) {
            return $request->session()->pull('portal.wordpress_connect');
        }
        return [];
    }

    public function connected(Request $request, ?Store $store = null): RedirectResponse
    {
        if ($store) {
            $this->authorizeStore($request, $store);
            $expected = (string) $request->session()->pull('portal.store_connect.'.$store->public_id);
            $provided = (string) $request->query('state');
        } else {
            $provided = (string) $request->query('s');
            $connection = $this->takeAttempt($request, $provided);
            $expected = (string) ($connection['state'] ?? '');
            $store = Store::query()
                ->where('public_id', (string) ($connection['store'] ?? ''))
                ->where('user_id', $request->user()->id)
                ->first();
        }

        if (! $store || $expected === '' || ! hash_equals($expected, $provided)) {
            return redirect()->route('portal.stores.index')
                ->withErrors(['connection' => 'The WordPress approval expired. Start the connection again.']);
        }

        $data = $request->only(['user_login', 'password']);
        if (validator($data, [
            'user_login' => ['required', 'string', 'max:255'],
            'password' => ['required', 'string', 'max:255'],
        ])->fails()) {
            return redirect()->route('portal.stores.connect', ['store' => $store, 'step' => 'install'])
                ->withErrors(['connection' => 'Approval was incomplete. Sign in to WordPress again.']);
        }

        try {
            $result = $this->connections->installAndSync($store, $data['user_login'], $data['password']);
            if (! $result['ok']) {
                return redirect()->route('portal.stores.connect', ['store' => $store, 'step' => 'install'])
                    ->withErrors(['connection' => 'Check that the connector is active, then approve the connection again.']);
            }

            return redirect()->route('portal.stores.index', ['store' => $store->public_id])
                ->with($result['ok'] ? 'status' : 'warning', $result['message']);
        } catch (Throwable $exception) {
            logger()->warning('WordPress connection failed', ['type' => $exception::class]);
            return redirect()->route('portal.stores.connect', ['store' => $store, 'step' => 'install'])
                ->withErrors(['connection' => 'WordPress approved access but verification failed. Check the connector and retry.']);
        }
    }

    public function rejected(Request $request): RedirectResponse
    {
        $connection = $this->takeAttempt($request, (string) $request->query('s'));
        $store = Store::query()
            ->where('public_id', (string) ($connection['store'] ?? ''))
            ->where('user_id', $request->user()->id)
            ->first();

        if ($store) {
            return redirect()->route('portal.stores.connect', ['store' => $store, 'step' => 'install'])
                ->withErrors(['connection' => 'Approval was cancelled. You can resume here.']);
        }
        return redirect()->route('portal.stores.index')
            ->with('warning', 'Connection cancelled. Nothing was changed on your store.');
    }

    public function reconnect(Request $request, Store $store): RedirectResponse|Response
    {
        $this->authorizeStore($request, $store);

        if ($store->isOdoo()) {
            return redirect()->route('portal.odoo.show', ['store' => $store->public_id]);
        }

        if ($store->isShopify() || ! $store->wordpress_user || ! $store->wordpress_application_password) {
            return $this->connect($request, $store);
        }

        try {
            $result = $this->connections->installAndSync(
                $store,
                $store->wordpress_user,
                $store->wordpress_application_password
            );

            if (! $result['ok']) {
                return redirect()->route('portal.stores.connect', ['store' => $store, 'step' => 'approve'])
                    ->withErrors(['connection' => 'Please approve a new WordPress connection.']);
            }
            return back()->with('status', $result['message']);
        } catch (Throwable $exception) {
            logger()->warning('WordPress reconnect failed', ['type' => $exception::class]);

            return redirect()->route('portal.stores.connect', ['store' => $store, 'step' => 'approve']);
        }
    }

    public function shopifyCallback(Request $request, Store $store): RedirectResponse
    {
        $this->authorizeStore($request, $store);
        $expected = (string) $request->session()->pull('portal.shopify_connect.'.$store->public_id);
        $state = (string) $request->query('state');
        abort_unless($expected !== '' && hash_equals($expected, $state), 403);
        $bridge = app(\App\Services\ShopifyConnectorPortal::class);
        $ticket = $bridge->ticket((string) $request->query('connector_ticket'));
        abort_unless(($ticket['store'] ?? '') === $store->public_id && ($ticket['state'] ?? '') === $state, 403);
        abort_unless($ticket['shop'] === strtolower((string) ($store->platform_store_domain ?: $store->domain)), 403);
        try {
            $bridge->sync($store, $ticket['installationId'], $ticket['shop']);
            return redirect()->route('portal.stores.index', ['store' => $store->public_id])
                ->with('status', 'Shopify is connected. Design and preview your app for free.');
        } catch (Throwable $exception) {
            report($exception);
            return redirect()->route('portal.stores.index', ['store' => $store->public_id])
                ->withErrors(['connection' => 'Shopify connection could not finish. Please retry Connect Now.']);
        }
    }
    public function disconnect(Request $request, Store $store): RedirectResponse
    {
        $this->authorizeStore($request, $store);

        $store->forceFill([
            'connection_status' => 'not_connected',
            'status' => 'checked',
            'wordpress_user' => null,
            'wordpress_application_password' => null,
            'platform_access_token' => null,
            'connected_at' => null,
            'last_synced_at' => null,
        ])->save();

        return redirect()->route('portal.stores.index', ['store' => $store->public_id])
            ->with('status', $store->name.' is disconnected from WooMobile.');
    }

    public function activate(Request $request, Store $store): RedirectResponse
    {
        $this->authorizeStore($request, $store);
        app(\App\Services\Licensing\StoreLicenseRecovery::class)->recover($store, (int) $request->user()->id);
        $store->load('licenses');

        if ($store->connection_status !== 'connected') {
            return redirect()->route('portal.stores.index', ['store' => $store->public_id])
                ->withErrors(['activation' => 'Connect the store before choosing a plan.']);
        }

        if ($store->hasBuildEntitlement()) {
            return redirect()->route('portal.billing', ['store' => $store->public_id])
                ->with('status', 'This store is already activated.');
        }

        $pricing = rtrim((string) config('services.portal.website_url'), '/').'/pricing/?'.http_build_query([
            'store' => $store->public_id,
            'email' => $request->user()->email,
            'source' => 'activate',
        ]);

        return redirect()->away($pricing);
    }

    public function destroy(Request $request, Store $store): RedirectResponse
    {
        $this->authorizeStore($request, $store);
        $name = $store->name;
        $store->delete();

        return redirect()->route('portal.stores.index', [], 303)->with('status', $name.' was removed from your account.');
    }

    public function update(Request $request, Store $store): RedirectResponse
    {
        $this->authorizeStore($request, $store);

        $data = $request->validate([
            'name' => ['required', 'string', 'max:160'],
            'logo_url' => ['nullable', 'url:http,https', 'max:2048'],
            'primary_color' => ['required', 'regex:/^#[0-9a-fA-F]{6}$/'],
            'secondary_color' => ['required', 'regex:/^#[0-9a-fA-F]{6}$/'],
            'locale' => ['required', 'string', 'max:16'],
        ]);

        $store->update($data);

        return back()->with('status', 'App settings saved for '.$store->domain.'.');
    }

    private function authorizeStore(Request $request, Store $store): void
    {
        abort_unless($store->user_id === $request->user()->id, 404);
    }

    private function connectShopify(Request $request, Store $store): RedirectResponse
    {
        $shop = strtolower((string) ($store->platform_store_domain ?: $store->domain));
        if (! preg_match('/^[a-z0-9][a-z0-9-]*\.myshopify\.com$/D', $shop)) {
            return redirect()->route('portal.stores.index')->withErrors([
                'connection' => 'Use your store’s original .myshopify.com domain from Shopify Settings → Domains.',
            ]);
        }
        $clientId = (string) config('services.shopify.client_id');
        if (! preg_match('/^[a-f0-9]{32}$/iD', $clientId)) {
            return redirect()->route('portal.stores.index')
                ->withErrors(['connection' => 'Shopify installation is temporarily unavailable. Please retry later.']);
        }
        // Shopify owns installation and store identification. The embedded app
        // then uses App Bridge token exchange and a signed WooMobile claim.
        return redirect()->away('https://admin.shopify.com/store/'.rawurlencode(substr($shop, 0, -strlen('.myshopify.com')))
            .'/oauth/install?'.http_build_query(['client_id' => $clientId]));
    }
    private function validShopifyHmac(Request $request): bool
    {
        $provided = strtolower((string) $request->query('hmac'));
        $secret = (string) config('services.shopify.client_secret');
        $query = $request->query();
        unset($query['hmac'], $query['signature']);
        ksort($query);
        $message = http_build_query($query, '', '&', PHP_QUERY_RFC3986);

        return $provided !== '' && $secret !== ''
            && hash_equals(hash_hmac('sha256', $message, $secret), $provided);
    }
}
