<?php
namespace App\Services;

use GuzzleHttp\TransferStats;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Log;

/** Recover a failed connection only when cURL proves no HTTP request was sent. */
final class BuilderStoreRequest
{
    /**
     * A host administrator can opt a co-located WooCommerce installation into
     * a direct HTTPS connection. A merchant URL alone can never opt in.
     */
    public static function originOptions(\App\Models\Store $store): array
    {
        if ($store->platform !== 'woocommerce' || !defined('CURLOPT_RESOLVE')
            || !defined('CURLOPT_PINNEDPUBLICKEY') || !function_exists('openssl_x509_fingerprint')) return [];
        $path = base_path('bootstrap/builder-local-origins.json');
        if (!is_readable($path)) return [];
        $routes = json_decode((string) @file_get_contents($path), true);
        $route = $routes[(string) $store->public_id] ?? null;
        if (!is_array($route)) return [];
        return self::verifiedOrigin(rtrim((string) $store->site_url, '/'), $route, '/var/cpanel/ssl/apache_tls');
    }

    private static function verifiedOrigin(string $url, array $route, string $tlsRoot): array
    {
        if (($route['origin'] ?? null) !== $url ||
            !preg_match('~\Ahttps://([a-z0-9][a-z0-9.-]*[a-z0-9])\z~D', $url, $matches)) return [];
        $host = $matches[1];
        $pin = $route['certificate_sha256'] ?? null;
        if (!is_string($pin) || !preg_match('/^[a-f0-9]{64}$/D', $pin)) return [];
        $cert = $tlsRoot.'/'.$host.'/certificates';
        $pem = is_readable($cert) ? @file_get_contents($cert) : false;
        if (!$pem || substr_count($pem, 'BEGIN CERTIFICATE') !== 1
            || !hash_equals($pin, (string) @openssl_x509_fingerprint($pem, 'sha256'))) return [];
        $info = openssl_x509_parse($pem);
        $now = time();
        if (!$info || ($info['validFrom_time_t'] ?? PHP_INT_MAX) > $now
            || ($info['validTo_time_t'] ?? 0) <= $now) return [];

        $key = openssl_pkey_get_public($pem);
        if (!$key) return [];
        $public = openssl_pkey_get_details($key)['key'] ?? '';
        $der = base64_decode(str_replace(['-----BEGIN PUBLIC KEY-----','-----END PUBLIC KEY-----'], '', $public), true);
        if (!$der) return [];

        // Preserve the public URL, Host, SNI and certificate name checks.
        return [
            'allow_redirects' => false,
            'verify' => $cert,
            'proxy' => '',
            'curl' => [
                CURLOPT_RESOLVE => [$host.':443:127.0.0.1'],
                CURLOPT_PINNEDPUBLICKEY => 'sha256//'.base64_encode(hash('sha256', $der, true)),
                CURLOPT_FRESH_CONNECT => true,
                CURLOPT_FORBID_REUSE => true,
            ],
        ];
    }

    public function send(callable $send, float $budget, ?\App\Models\Store $store = null): Response
    {
        $deadline = hrtime(true) / 1e9 + $budget;
        for ($attempt = 0; $attempt < 2; $attempt++) {
            $stats = null;
            $errno = null;
            $remaining = $deadline - hrtime(true) / 1e9;
            if ($remaining <= 0) throw new ConnectionException('Store connection deadline exceeded.');
            $options = [
                'timeout' => $remaining,
                'connect_timeout' => min(8.0, $remaining),
                'on_stats' => static function (TransferStats $transfer) use (&$stats, &$errno): void {
                    $stats = $transfer->getHandlerStats();
                    $errno = $transfer->getHandlerErrorData();
                },
            ];
            // Only the first attempt may use the enrolled local origin.
            // Recovery goes to the public host after a proven pre-delivery failure.
            if ($attempt === 0 && $store) $options += self::originOptions($store);
            if ($attempt === 1) $options['force_ip_resolve'] = 'v4';
            try {
                return $send($options);
            } catch (ConnectionException $error) {
                if ($attempt !== 0 || !self::notDelivered($errno, $stats)
                    || $deadline - hrtime(true) / 1e9 < 0.1) throw $error;
                // No URL, headers, credentials, form state or exception message in logs.
                Log::notice('builder_store_connection_retry_before_delivery', ['curl_errno' => $errno]);
            }
        }
        throw new \LogicException('Unreachable transport state.');
    }

    public static function notDelivered(mixed $errno, ?array $stats): bool
    {
        if (!in_array($errno, [6, 7, 28], true) || $stats === null) return false;
        // Missing measurements are uncertainty, never evidence that retry is safe.
        foreach (['request_size', 'size_upload', 'http_code', 'redirect_count',
            'pretransfer_time', 'starttransfer_time'] as $key) {
            if (!array_key_exists($key, $stats) || !is_numeric($stats[$key])
                || (float) $stats[$key] !== 0.0) return false;
        }
        return true;
    }
}
