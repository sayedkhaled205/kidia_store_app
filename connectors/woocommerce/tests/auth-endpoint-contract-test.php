<?php
/**
 * Customer authentication endpoint contract test with WordPress stubs.
 *
 * Run with: php mobishop/tests/auth-endpoint-contract-test.php
 */

declare( strict_types=1 );

define( 'ABSPATH', __DIR__ );
define( 'MINUTE_IN_SECONDS', 60 );
define( 'HOUR_IN_SECONDS', 3600 );
define( 'DAY_IN_SECONDS', 86400 );
define( 'ARRAY_A', 'ARRAY_A' );

$_SERVER['REMOTE_ADDR'] = '127.0.0.1';

$GLOBALS['mobishop_routes']     = array();
$GLOBALS['mobishop_transients'] = array();
// Authoritative "database" rows, separate from the per-request/object cache below so
// tests can show the lock + cache-invalidation path actually reads a fresh value.
$GLOBALS['mobishop_user_meta_store'] = array();
$GLOBALS['mobishop_user_meta_cache'] = array();
$GLOBALS['mobishop_user_meta_write_calls'] = 0;
$GLOBALS['mobishop_force_meta_write_failure'] = false;
$GLOBALS['mobishop_held_locks'] = array();
$GLOBALS['mobishop_lock_calls'] = array();
$GLOBALS['mobishop_social_tracker'] = '';
// The real optional Push integration now removes revoked bindings from options.
// More detailed cache/lease fixtures may supply these WordPress functions first.
if ( ! function_exists( 'get_option' ) ) {
	function get_option( $key, $default = false ) {
		return $GLOBALS['mobishop_fixture_options'][ $key ] ?? $default;
	}
}
if ( ! function_exists( 'update_option' ) ) {
	function update_option( $key, $value, $autoload = null ): bool {
		$GLOBALS['mobishop_fixture_options'][ $key ] = $value;
		return true;
	}
}
$GLOBALS['mobishop_users']      = array(
	7 => array(
		'email'        => 'customer@example.com',
		'password'     => 'correct-password',
		'display_name' => 'Test Customer',
		'roles'        => array( 'customer' ),
		'allcaps'      => array(),
	),
	8 => array(
		'email'        => 'manager@example.com',
		'password'     => 'manager-password',
		'display_name' => 'Store Manager',
		'roles'        => array( 'customer', 'shop_manager' ),
		'allcaps'      => array( 'manage_woocommerce' => true ),
	),
);

class WP_REST_Server {
	public const READABLE  = 'GET';
	public const CREATABLE = 'POST';
}

class WP_REST_Request {
	private array $params;
	private array $headers;

	public function __construct( array $params = array(), array $headers = array() ) {
		$this->params  = $params;
		$this->headers = array_change_key_case( $headers, CASE_LOWER );
	}

	public function get_param( string $key ) {
		return $this->params[ $key ] ?? null;
	}

	public function get_header( string $key ): string {
		return (string) ( $this->headers[ strtolower( $key ) ] ?? '' );
	}
}

class WP_REST_Response {
	public $data;
	public int $status;
	public array $headers = array();

	public function __construct( $data, int $status = 200 ) {
		$this->data   = $data;
		$this->status = $status;
	}

	public function header( string $name, string $value ): void {
		$this->headers[ $name ] = $value;
	}
}

// Load the real integration to catch calls to unsupported capabilities.
if ( ! class_exists( 'MobiShop_Push_Service' ) ) {
	require_once ( getenv( 'MOBISHOP_CONNECTOR_TEST_ROOT' ) ?: dirname( __DIR__ ) . '/source' ) . '/includes/class-mobishop-push-service.php';
}

class NextendSocialLogin {
	public static string $tracker_data = '';

	public static function getTrackerData(): string {
		return self::$tracker_data;
	}
}

class WP_Error {
	private string $code;
	private string $message;
	private array $data;

	public function __construct( string $code, string $message, array $data = array() ) {
		$this->code    = $code;
		$this->message = $message;
		$this->data    = $data;
	}

	public function get_error_code(): string {
		return $this->code;
	}

	public function get_error_message(): string {
		return $this->message;
	}

	public function get_error_data(): array {
		return $this->data;
	}
}

class WP_User {
	public string $user_pass;
	public int $ID;
	public string $user_email;
	public string $user_login;
	public string $display_name;
	public array $roles;
	public array $allcaps;

	public function __construct( int $id, array $record ) {
		$this->ID           = $id;
		$this->user_pass = (string) ( $record['password_hash'] ?? 'fixture-hash:' . ( $record['password'] ?? '' ) );
		$this->user_login = (string)($record['login'] ?? 'customer-'.$id);
		$this->user_email   = (string) $record['email'];
		$this->display_name = (string) $record['display_name'];
		$this->roles        = (array) $record['roles'];
		$this->allcaps      = (array) ( $record['allcaps'] ?? array() );
	}
}

function add_action( string $hook, $callback, int $priority = 10, int $accepted_args = 1 ): void {
	$GLOBALS['mobishop_actions'][ $hook ][] = $callback;
}

function wp_check_password( $password, $hash, $id = '' ): bool {
	return hash_equals( 'fixture-hash:' . $password, $hash ) || hash_equals( 'fixture-rehashed:' . $password, $hash );
}

function add_filter( string $hook, $callback, int $priority = 10 ): void {
	unset( $hook, $callback, $priority );
}

function register_rest_route( string $namespace, string $route, array $definition ): void {
	$GLOBALS['mobishop_routes'][ $namespace . $route ] = $definition;
}

function __( string $text, string $domain = '' ): string {
	unset( $domain );
	return $text;
}

function is_wp_error( $value ): bool {
	return $value instanceof WP_Error;
}

function wp_is_using_https(): bool {
	return true;
}

function sanitize_email( $value ): string {
	return strtolower( filter_var( (string) $value, FILTER_SANITIZE_EMAIL ) );
}

function is_email( $value ): bool {
	return false !== filter_var( (string) $value, FILTER_VALIDATE_EMAIL );
}

function sanitize_text_field( $value ): string {
	return trim( strip_tags( (string) $value ) );
}

function sanitize_key( $value ): string {
	return preg_replace( '/[^a-z0-9_\-]/', '', strtolower( (string) $value ) ) ?: '';
}

function wp_strip_all_tags( $value ): string {
	return strip_tags( (string) $value );
}

function wp_unslash( $value ) {
	return $value;
}

function wp_salt( string $scheme = 'auth' ): string {
	return 'test-salt-' . $scheme;
}

function get_transient( string $key ) {
	$snapshot = $GLOBALS['mobishop_transients'][ $key ] ?? false;
	if ( isset( $GLOBALS['mobishop_after_transient_read'] ) ) ( $GLOBALS['mobishop_after_transient_read'] )( $key );
	return $snapshot;
}

function set_transient( string $key, $value, int $expiration ): bool {
	unset( $expiration );
	$GLOBALS['mobishop_transients'][ $key ] = $value;
	return true;
}

function delete_transient( string $key ): bool {
	$exists = array_key_exists( $key, $GLOBALS['mobishop_transients'] );
	unset( $GLOBALS['mobishop_transients'][ $key ] );
	return $exists;
}

function shortcode_exists( string $tag ): bool {
	return 'nextend_social_login' === $tag;
}

function esc_url_raw( string $url ): string {
	return $url;
}

function rest_url( string $path = '' ): string {
	if ( array_key_exists( 'mobishop_rest_url', $GLOBALS ) ) return $GLOBALS['mobishop_rest_url'];
	return 'https://shop.example.com/wp-json/' . ltrim( $path, '/' );
}

function add_query_arg( string $key, string $value, string $url ): string {
	$separator = str_contains( $url, '?' ) ? '&' : '?';
	return $url . $separator . rawurlencode( $key ) . '=' . rawurlencode( $value );
}

function home_url( string $path = '' ): string {
	return ( $GLOBALS['mobishop_home'] ?? 'https://shop.example.com/' ) . ltrim( $path, '/' );
}

function wp_parse_url( string $url, int $component = -1 ) {
	return parse_url( $url, $component );
}

function do_shortcode( string $shortcode ): string {
	if ( isset( $GLOBALS['mobishop_social_html_override'] ) ) return $GLOBALS['mobishop_social_html_override'];
	preg_match( '/provider="([^"]+)"/', $shortcode, $provider );
	preg_match( '/redirect="([^"]+)"/', $shortcode, $redirect );
	preg_match( '/trackerdata="([^"]+)"/', $shortcode, $tracker );
	$GLOBALS['mobishop_social_tracker'] = html_entity_decode( (string) ( $tracker[1] ?? '' ), ENT_QUOTES | ENT_HTML5, 'UTF-8' );
	$query = http_build_query(
		array(
			'loginSocial' => (string) ( $provider[1] ?? '' ),
			'redirect'    => html_entity_decode( (string) ( $redirect[1] ?? '' ), ENT_QUOTES | ENT_HTML5, 'UTF-8' ),
			'trackerdata' => $GLOBALS['mobishop_social_tracker'],
		),
		'',
		'&',
		PHP_QUERY_RFC3986
	);
	return '<a href="https://shop.example.com/wp-login.php?' . htmlspecialchars( $query, ENT_QUOTES | ENT_HTML5, 'UTF-8' ) . '">Continue</a>';
}

function email_exists( string $email ) {
	foreach ( $GLOBALS['mobishop_users'] as $id => $record ) {
		if ( $record['email'] === $email ) {
			return $id;
		}
	}
	return false;
}

function get_user_by( string $field, $value ) {
	if ( 'login' === $field ) {
		foreach ( $GLOBALS['mobishop_users'] as $id => $record ) {
			if ( ( $record['login'] ?? 'customer-' . $id ) === $value ) return new WP_User( (int) $id, $record );
		}
	}
	if ( 'id' === $field ) {
		$id = (int) $value;
		return isset( $GLOBALS['mobishop_users'][ $id ] )
			? new WP_User( $id, $GLOBALS['mobishop_users'][ $id ] )
			: false;
	}
	return false;
}

function wp_authenticate( string $email, string $password ) {
	$id = email_exists( $email );
	if ( false === $id || $GLOBALS['mobishop_users'][ $id ]['password'] !== $password ) {
		return new WP_Error( 'invalid', 'Invalid credentials.' );
	}
	return get_user_by( 'id', $id );
}

function wc_create_new_customer( string $email, string $username = '', string $password = '' ) {
	unset( $username );
	if ( email_exists( $email ) ) {
		return new WP_Error( 'registration-error-email-exists', 'Email exists.' );
	}
	$id = max( array_keys( $GLOBALS['mobishop_users'] ) ) + 1;
	$GLOBALS['mobishop_users'][ $id ] = array(
		'email'        => $email,
		'password'     => $password,
		'display_name' => $email,
		'roles'        => array( 'customer' ),
		'allcaps'      => array(),
	);
	return $id;
}

function get_user_meta( int $user_id, string $key, bool $single = false ) {
	if ( ! empty( $GLOBALS['mobishop_meta_read_failure'] ) ) {
		$GLOBALS['wpdb']->last_error = 'Simulated database read failure';
		return '';
	}
	if ( ! isset( $GLOBALS['mobishop_user_meta_cache'][ $user_id ] ) ) {
		$GLOBALS['mobishop_user_meta_cache'][ $user_id ] = $GLOBALS['mobishop_user_meta_store'][ $user_id ] ?? array();
	}
	$value = $GLOBALS['mobishop_user_meta_cache'][ $user_id ][ $key ] ?? null;
	if ( null === $value ) {
		return $single ? '' : array();
	}
	return $value;
}

function update_user_meta( int $user_id, string $key, $value ): bool {
	$GLOBALS['mobishop_user_meta_write_calls']++;
	if ( ! empty( $GLOBALS['mobishop_fail_verification_read'] ) ) {
		$GLOBALS['mobishop_meta_read_failure'] = true;
	}
	if ( ! empty( $GLOBALS['mobishop_force_meta_write_failure'] ) ) {
		return false;
	}
	$previous = $GLOBALS['mobishop_user_meta_store'][ $user_id ][ $key ] ?? null;
	if ( $previous === $value ) {
		return false; // WordPress treats an unchanged value as a no-op write.
	}
	$GLOBALS['mobishop_user_meta_store'][ $user_id ][ $key ] = $value;
	$GLOBALS['mobishop_user_meta_cache'][ $user_id ][ $key ] = $value;
	return true;
}

function wp_cache_delete( $key, string $group = '' ): bool {
	if ( 'user_meta' === $group ) {
		unset( $GLOBALS['mobishop_user_meta_cache'][ (int) $key ] );
		if ( isset( $GLOBALS['mobishop_after_cache_delete'] ) ) {
			$hook = $GLOBALS['mobishop_after_cache_delete'];
			unset( $GLOBALS['mobishop_after_cache_delete'] );
			$hook( (int) $key );
		}
	}
	return true;
}

/** Simulates another process writing straight to the "database" row behind the cache. */
function mobishop_simulate_external_meta_write( int $user_id, string $key, $value ): void {
	$GLOBALS['mobishop_user_meta_store'][ $user_id ][ $key ] = $value;
}

function maybe_unserialize( $value ) {
	$decoded = @unserialize( $value, array( 'allowed_classes' => false ) );
	return false === $decoded && 'b:0;' !== $value ? $value : $decoded;
}

/** Database query results bypass the object cache, as real wpdb queries do. */
function mobishop_session_db_rows( int $user_id, string $key ): ?array {
	if ( ! empty( $GLOBALS['mobishop_meta_read_failure'] ) || ! empty( $GLOBALS['mobishop_session_db_read_failure'] ) ) {
		$GLOBALS['wpdb']->last_error = 'Simulated database read failure';
		return null;
	}
	$rows = $GLOBALS['mobishop_user_meta_store'][ $user_id ] ?? array();
	return array_key_exists( $key, $rows )
		? array( array( 'meta_value' => serialize( $rows[ $key ] ) ) )
		: array();
}

class Mobishop_WPDB_Stub {
	public string $usermeta = 'wp_usermeta';
	public string $last_error = '';

	public function prepare( string $query, ...$args ): string {
		return vsprintf( str_replace( array( '%s', '%d' ), array( "'%s'", '%d' ), $query ), $args );
	}

	public function get_var( string $query ) {
		if ( isset( $GLOBALS['mobishop_before_lock'] ) ) {
			$hook = $GLOBALS['mobishop_before_lock'];
			unset( $GLOBALS['mobishop_before_lock'] );
			$hook();
		}
		if ( ! empty( $GLOBALS['mobishop_deny_lock'] ) ) return null;
		if ( ! preg_match( '/GET_LOCK\(\'(.+?)\',\s*(\d+)\)/', $query, $matches ) ) {
			return null;
		}
		$name = $matches[1];
		$GLOBALS['mobishop_lock_calls'][] = $name;
		if ( ! empty( $GLOBALS['mobishop_held_locks'][ $name ] ) ) {
			return '0';
		}
		$GLOBALS['mobishop_held_locks'][ $name ] = true;
		return '1';
	}

	public function get_results( string $query, $output ) {
		if ( ARRAY_A !== $output || ! preg_match( "/^SELECT meta_value FROM wp_usermeta WHERE user_id = ([0-9]+) AND meta_key = '([^']+)' ORDER BY umeta_id ASC LIMIT 1$/", $query, $matches ) ) {
			throw new RuntimeException( 'Unexpected session database read.' );
		}
		return mobishop_session_db_rows( (int) $matches[1], $matches[2] );
	}

	public function query( string $query ) {
		if ( preg_match( '/RELEASE_LOCK\(\'(.+?)\'\)/', $query, $matches ) ) {
			unset( $GLOBALS['mobishop_held_locks'][ $matches[1] ] );
		}
		return 1;
	}
}

$GLOBALS['wpdb'] = new Mobishop_WPDB_Stub();

function user_can( WP_User $user, string $capability ): bool {
	unset( $user, $capability );
	throw new RuntimeException( 'Session resolution must not call capability filters.' );
}

function apply_filters( string $hook, $value, ...$args ) {
	if ( 'mobishop_verified_website_login_url' === $hook && array_key_exists( 'website_login_override', $GLOBALS ) ) return $GLOBALS['website_login_override'];
	return $value;
}

function mobishop_auth_assert( bool $condition, string $message ): void {
	if ( ! $condition ) {
		throw new RuntimeException( $message );
	}
}

require ( getenv('MOBISHOP_CONNECTOR_TEST_ROOT') ?: dirname(__DIR__).'/source' ) . '/api/class-customer-auth-endpoint.php';

$endpoint = new MobiShop_Customer_Auth_Endpoint();
$endpoint->register_routes();
mobishop_auth_assert( 8 === count( $GLOBALS['mobishop_routes'] ), 'All eight auth routes must be registered.' );

$existing = $endpoint->identify( new WP_REST_Request( array( 'email' => 'customer@example.com' ) ) );
mobishop_auth_assert( $existing instanceof WP_REST_Response, 'Identify must return a REST response.' );
mobishop_auth_assert( 'password' === $existing->data['next'], 'Existing email must request its password.' );
mobishop_auth_assert( str_contains( $existing->headers['Cache-Control'], 'no-store' ), 'Auth responses must not be cached.' );

$new = $endpoint->identify( new WP_REST_Request( array( 'email' => 'new@example.com' ) ) );
mobishop_auth_assert( 'create_password' === $new->data['next'], 'New email must request password creation.' );

$login = $endpoint->login(
	new WP_REST_Request(
		array(
			'email'    => 'customer@example.com',
			'password' => 'correct-password',
		)
	)
);
mobishop_auth_assert( $login instanceof WP_REST_Response, 'Valid website credentials must create a mobile session.' );
$token = (string) $login->data['token'];
mobishop_auth_assert( 1 === preg_match( '/^kma1\.7\.[a-f0-9]{64}$/', $token ), 'Session token format must be opaque and strong.' );
$stored_sessions = $GLOBALS['mobishop_user_meta_store'][7]['_mobishop_customer_sessions_v1'];
mobishop_auth_assert( false === str_contains( serialize( $stored_sessions ), $token ), 'Only the session hash may be stored.' );

// Management authentication now maps to a separate shopper. The raw principal
// still cannot be issued a customer token; mapping is exercised by staff tests.
$rawIssuer = new ReflectionMethod($endpoint, 'issue_session_response');
$rawIssuer->setAccessible(true);
$elevated = $rawIssuer->invoke($endpoint, get_user_by('id', 8));
mobishop_auth_assert($elevated instanceof WP_Error, 'Raw elevated account must never receive a customer token.');

$profile = $endpoint->current_customer(
	new WP_REST_Request( array(), array( 'X-MobiShop-Session' => $token ) )
);
mobishop_auth_assert( 'customer@example.com' === $profile->data['user']['email'], 'The session must resolve the Woo customer.' );

$logout = $endpoint->logout(
	new WP_REST_Request( array(), array( 'X-MobiShop-Session' => $token ) )
);
mobishop_auth_assert( true === $logout->data['success'], 'Logout must report success.' );
$revoked = $endpoint->authenticate_route(
	new WP_REST_Request( array(), array( 'X-MobiShop-Session' => $token ) )
);
mobishop_auth_assert( $revoked instanceof WP_Error, 'A logged-out token must be rejected.' );

$registered = $endpoint->register_customer(
	new WP_REST_Request(
		array(
			'email'    => 'new@example.com',
			'password' => 'new-password',
		)
	)
);
mobishop_auth_assert( $registered instanceof WP_REST_Response, 'A new email and password must create a Woo customer.' );
mobishop_auth_assert( false !== email_exists( 'new@example.com' ), 'The new account must exist in the shared website user table.' );

$social_state    = str_repeat( 's', 64 );
$social_verifier = str_repeat( 'v', 64 );
$social_start    = $endpoint->social_start(
	new WP_REST_Request(
		array(
			'provider' => 'google',
			'state'    => $social_state,
			'verifier' => $social_verifier,
		)
	)
);
mobishop_auth_assert( $social_start instanceof WP_REST_Response, 'Google sign-in must use the configured website provider.' );
mobishop_auth_assert( str_contains( $social_start->data['authorize_url'], 'loginSocial=google' ), 'The website Google provider URL must be returned.' );
mobishop_auth_assert( str_starts_with( $GLOBALS['mobishop_social_tracker'], 'mobishop:' ), 'The social flow must include a mobile tracker.' );

NextendSocialLogin::$tracker_data = $GLOBALS['mobishop_social_tracker'];
$endpoint->capture_social_login( 7, 'google' );
$request_id      = substr( NextendSocialLogin::$tracker_data, strlen( 'mobishop:' ) );
$social_callback = $endpoint->social_callback(
	new WP_REST_Request( array( 'request_id' => $request_id ) )
);
mobishop_auth_assert( $social_callback instanceof WP_REST_Response, 'A completed social login must redirect to the app.' );
mobishop_auth_assert( 302 === $social_callback->status, 'The social callback must return a redirect.' );
$app_callback = parse_url( $social_callback->headers['Location'] );
mobishop_auth_assert( 'mobishop-store-app' === ( $app_callback['scheme'] ?? '' ), 'The callback must target the registered app scheme.' );
parse_str( (string) ( $app_callback['query'] ?? '' ), $app_query );
mobishop_auth_assert( $social_state === ( $app_query['state'] ?? '' ), 'The original social state must be returned unchanged.' );

$social_exchange = $endpoint->social_exchange(
	new WP_REST_Request(
		array(
			'code'     => (string) ( $app_query['code'] ?? '' ),
			'state'    => $social_state,
			'verifier' => $social_verifier,
		)
	)
);
mobishop_auth_assert( $social_exchange instanceof WP_REST_Response, 'The one-time social handoff must create a mobile session.' );
mobishop_auth_assert( 'customer@example.com' === $social_exchange->data['user']['email'], 'Social login must use the same Woo customer.' );

$reused_exchange = $endpoint->social_exchange(
	new WP_REST_Request(
		array(
			'code'     => (string) ( $app_query['code'] ?? '' ),
			'state'    => $social_state,
			'verifier' => $social_verifier,
		)
	)
);
mobishop_auth_assert( $reused_exchange instanceof WP_Error, 'A social handoff code must be single-use.' );

fwrite( STDOUT, "Customer auth endpoint contract test passed.\n" );
