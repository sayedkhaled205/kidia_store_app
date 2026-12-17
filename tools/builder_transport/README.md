# Builder connection recovery

On 28 October 2026 the live access log recorded two failed `PUT /account/builder/state`
requests at 10:43:16 and 10:44:19 UTC. Laravel logged connection timeouts to the
connected WooCommerce store's HTTPS endpoint in the same interval. PHP-FPM also
reached the API pool's five-worker limit. This establishes an outbound connection
failure and concurrent capacity pressure; it does not establish why the external
network connection failed or attribute it to a theme deployment.

`BuilderStoreRequest` makes one additional connection attempt only when actual
cURL measurements prove that no HTTP request was delivered. All measurements
must be present and zero: request bytes, upload bytes, response status, redirects,
pre-transfer time and first-response time. Only DNS/connect/timeout errors qualify.
Missing statistics, TLS errors, HTTP errors and a timeout after sending a request
never qualify. The recovery uses IPv4 without changing TLS verification, redirects,
credentials, payload or the existing total deadline. The default public connection
retains dual-stack behavior. No domain or customer is hard-coded in the fix.

The transport is shared by connector-backed application saves and WooCommerce/Odoo
catalog reads in the portal. Foreign-platform local design commits and Shopify's
existing connector path are unchanged. No merchant setting, theme snapshot or
mobile source is changed. An installed app does not need rebuilding for this fix.

## Optional HTTPS connection for stores on the same server

The portal can contact a co-located WooCommerce site directly for application
settings, media, brands, products and categories. The public hostname stays in
the request and TLS still checks the hostname. The administrator must verify
that the local virtual host belongs to the store. Leave the store unenrolled
when the public gateway provides required access controls or request handling.

The server reads a private JSON object at
`bootstrap/builder-local-origins.json`, keyed by the store public ID. Each
entry contains an exact `origin` such as `https://shop.example` and a lowercase
`certificate_sha256` fingerprint of the DER leaf certificate. The mapping
belongs to the host administrator. Keep it outside merchant uploads and Git.
This connection requires a single current certificate in
`/var/cpanel/ssl/apache_tls/<hostname>/certificates`. The client checks
its fingerprint and pins the matching public key during the handshake.
The route uses loopback, with redirects and proxies disabled.

On certificate renewal, verify the new fingerprint against the hosting panel
and update the mapping. Missing or expired enrollment and changed certificates
select normal public HTTPS before sending. Removing an entry disables its
local route. A transport recovery after a proven pre-delivery connection
failure uses public IPv4 within the existing budget. Never replay an HTTP
error, TLS failure or uncertain write. The media request keeps its existing
single-attempt deadline.

### Verification and staging

- Run `php test_transport.php /path/to/vendor/autoload.php` and
  `php test_origin.php /path/to/current-public-certificate.pem` with the
  portal PHP runtime, cURL and OpenSSL.
- Use `python3 stage_local_origin.py PORTAL_ROOT PRIVATE_NEW_DIRECTORY PHP_BINARY`
  to check the recorded baselines and prepare four reviewed files. Compare
  the generated before and after trees and checksums. Keep backups private.
  Reconcile concurrent updates before deploying. The older deploy.py only
  targets the original connection recovery migration.
- Enable the compatible transport first, then activate the callers with
  atomic file replacements. Check a validation-only save, media lookup and
  catalog read. Verify successful responses, loopback destination, zero
  TLS verification errors and zero redirects for an enrolled store.
- To revert, disable the mapping and restore callers before the transport
  from the saved originals, after verifying each installed checksum.

## Original transport checks and deployment

Run `php test_transport.php /path/to/vendor/autoload.php`. The script never boots
Laravel or accesses its database. It covers pre-delivery recovery, missing metrics,
delivered requests, TLS/HTTP errors, the two-attempt limit and the shared deadline.
It also uses the actual Laravel/cURL stack against a closed loopback port and a
loopback server that receives a POST but deliberately withholds its response.
All 36 checks passed on the deployment server with PHP 8.3.

From the WHM terminal, `python3 deploy.py --check` verifies current server hashes,
generates a narrow patch to the four existing catalog reads, lints all three PHP
files, and runs the tests. `--apply` repeats those checks, saves the original files
outside the web root and activates the files atomically. `--rollback` checks that
the deployed files still match before restoring the callers. It retains the unused
helper rather than deleting a potentially concurrently loaded file.

Separate operational change: increase only `api.woomobile.app`'s PHP-FPM pool from
5 to 10 workers through cPanel's supported API after backing up its pool configuration.
The server had about 44 GB available RAM. Keep max requests (20), idle timeout (10)
and other domains' pool settings unchanged. This addresses observed saturation;
it does not claim to repair an external network outage.

References: [Guzzle transfer statistics](https://docs.guzzlephp.org/en/stable/request-options.html#on-stats),
[cURL request size](https://curl.se/libcurl/c/CURLINFO_REQUEST_SIZE.html),
[cPanel pool tuning](https://support.cpanel.net/hc/en-us/articles/360036533754-How-to-modify-the-max-children-limit-for-PHP-FPM).
