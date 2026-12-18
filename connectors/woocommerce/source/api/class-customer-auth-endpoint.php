<?php
/**
 * Secure customer authentication for the native mobile app.
 *
 * @package MobiShop
 */

defined( 'ABSPATH' ) || exit;

require_once __DIR__ . '/class-storefront-admin.php';

final class MobiShop_Customer_Auth_Endpoint {

	private const SESSION_META_KEY = '_mobishop_customer_sessions_v1';
	private const TOKEN_PREFIX     = 'kma1';
	private const MAX_SESSIONS     = 5;
	private const SOCIAL_TTL       = 600;
	private const SOCIAL_CODE_TTL  = 180;
	private const SOCIAL_SCHEME    = 'mobishop-store-app';

	/** Register REST routes and Store API customer authentication. */
	public function register(): void {
		require_once __DIR__ . '/class-native-customer-auth-endpoint.php';
		$native = new MobiShop_Native_Customer_Auth_Endpoint(
			fn( WP_User $user, ?array $owner_proof = null ) => $this->issue_session_response( $user, $owner_proof ),
			fn( WP_User $user ): bool => $this->is_allowed_customer( $user ),
			null, array( 'MobiShop_Storefront_Admin', 'resolve' )
		);
		$native->register();
		require_once __DIR__ . '/class-website-auth-endpoint.php';
		$website = new MobiShop_Website_Auth_Endpoint(
			fn( WP_User $user ) => $this->issue_verified_session( $user ),
			fn( WP_User $user ): bool => $this->is_allowed_customer( $user ) || MobiShop_Storefront_Admin::accepts( $user )
		);
		$website->register();
		add_action( 'wp_set_password', array( $this, 'password_was_set' ), 10, 3 );
		add_action( 'after_password_reset', array( $this, 'password_was_reset' ), 10, 1 );
		add_action( 'profile_update', array( $this, 'password_profile_updated' ), 10, 2 );
		add_action(
			'rest_api_init',
			array( $this, 'register_routes' )
		);
		add_filter(
			'determine_current_user',
			array( $this, 'determine_current_user' ),
			20
		);
		add_action(
			'nsl_login',
			array( $this, 'capture_social_login' ),
			10,
			2
		);
	}

	public function password_was_set( string $password, int $user_id, $old_user = null ): void {
		// WordPress also uses this hook to upgrade an unchanged password hash.
		if ( $old_user instanceof WP_User && ! empty( $old_user->user_pass ) && wp_check_password( $password, $old_user->user_pass, $user_id ) ) return;
		$this->invalidate_password_sessions( $user_id );
	}

	public function password_was_reset( WP_User $user ): void {
		$this->invalidate_password_sessions( $user->ID );
	}

	public function password_profile_updated( int $user_id, WP_User $old_user ): void {
		wp_cache_delete( $user_id, 'users' );
		$current = get_user_by( 'id', $user_id );
		if ( $current instanceof WP_User && (string) $current->user_pass !== (string) $old_user->user_pass ) $this->invalidate_password_sessions( $user_id );
	}

	private function invalidate_password_sessions( int $user_id ): void {
		$result = $this->mutate_sessions( $user_id, static function ( array $sessions ) use ( $user_id ): array {
			$version = bin2hex( random_bytes( 32 ) );
			update_user_meta( $user_id, '_mobishop_auth_generation_v1', $version );
			wp_cache_delete( $user_id, 'user_meta' );
			if ( get_user_meta( $user_id, '_mobishop_auth_generation_v1', true ) !== $version ) throw new RuntimeException( 'Could not revoke prior sign-in credentials.' );
			return array();
		} );
		if ( is_wp_error( $result ) ) throw new RuntimeException( 'Could not revoke prior sign-in sessions.' );
		// The owner lock is released before taking the distinct shopping-profile lock.
		// Resolve only an existing, verified alias; a reset must never create one.
		$alias = get_user_by( 'login', 'mobishop_shop_' . get_current_blog_id() . '_' . $user_id );
		if ( $alias instanceof WP_User && $alias->ID !== $user_id && MobiShop_Storefront_Admin::data_owner_id( $alias->ID ) === $user_id ) {
			$this->invalidate_password_sessions( $alias->ID );
		}
	}

	/** Register the progressive email/password customer flow. */
	public function register_routes(): void {
		register_rest_route(
			'mobishop/v1',
			'/auth/identify',
			array(
				'methods'             => WP_REST_Server::CREATABLE,
				'callback'            => array( $this, 'identify' ),
				'permission_callback' => '__return_true',
				'args'                => array(
					'email' => $this->email_argument(),
				),
			)
		);

		register_rest_route(
			'mobishop/v1',
			'/auth/login',
			array(
				'methods'             => WP_REST_Server::CREATABLE,
				'callback'            => array( $this, 'login' ),
				'permission_callback' => '__return_true',
				'args'                => array(
					'email'    => $this->email_argument(),
					'password' => $this->password_argument(),
				),
			)
		);

		register_rest_route(
			'mobishop/v1',
			'/auth/register',
			array(
				'methods'             => WP_REST_Server::CREATABLE,
				'callback'            => array( $this, 'register_customer' ),
				'permission_callback' => '__return_true',
				'args'                => array(
					'email'    => $this->email_argument(),
					'password' => $this->password_argument(),
				),
			)
		);

		register_rest_route(
			'mobishop/v1',
			'/auth/social/start',
			array(
				'methods'             => WP_REST_Server::CREATABLE,
				'callback'            => array( $this, 'social_start' ),
				'permission_callback' => '__return_true',
				'args'                => array(
					'provider' => $this->social_provider_argument(),
					'state'    => $this->social_secret_argument(),
					'verifier' => $this->social_secret_argument(),
				),
			)
		);

		register_rest_route(
			'mobishop/v1',
			'/auth/social/callback',
			array(
				'methods'             => WP_REST_Server::READABLE,
				'callback'            => array( $this, 'social_callback' ),
				'permission_callback' => '__return_true',
				'args'                => array(
					'request_id' => $this->social_secret_argument(),
				),
			)
		);

		register_rest_route(
			'mobishop/v1',
			'/auth/social/exchange',
			array(
				'methods'             => WP_REST_Server::CREATABLE,
				'callback'            => array( $this, 'social_exchange' ),
				'permission_callback' => '__return_true',
				'args'                => array(
					'code'     => $this->social_secret_argument(),
					'state'    => $this->social_secret_argument(),
					'verifier' => $this->social_secret_argument(),
				),
			)
		);

		register_rest_route(
			'mobishop/v1',
			'/auth/me',
			array(
				'methods'             => WP_REST_Server::READABLE,
				'callback'            => array( $this, 'current_customer' ),
				'permission_callback' => array( $this, 'authenticate_route' ),
			)
		);

		register_rest_route(
			'mobishop/v1',
			'/auth/logout',
			array(
				'methods'             => WP_REST_Server::CREATABLE,
				'callback'            => array( $this, 'logout' ),
				'permission_callback' => array( $this, 'authenticate_route' ),
			)
		);
	}

	/** Return whether the next screen should sign in or create a password. */
	public function identify( WP_REST_Request $request ) {
		$secure = $this->require_https();
		if ( is_wp_error( $secure ) ) {
			return $secure;
		}

		$email   = $this->request_email( $request );
		$limited = $this->rate_limit( 'identify-ip', '', 60, 10 * MINUTE_IN_SECONDS );
		if ( is_wp_error( $limited ) ) {
			return $limited;
		}
		$limited = $this->rate_limit( 'identify-email', $email, 8, 10 * MINUTE_IN_SECONDS );
		if ( is_wp_error( $limited ) ) {
			return $limited;
		}

		return $this->no_store_response(
			array(
				'email' => $email,
				'next'  => email_exists( $email ) ? 'password' : 'create_password',
			)
		);
	}

	/** Authenticate an existing WooCommerce customer and issue an opaque token. */
	public function login( WP_REST_Request $request ) {
		$secure = $this->require_https();
		if ( is_wp_error( $secure ) ) {
			return $secure;
		}

		$email   = $this->request_email( $request );
		$limited = $this->rate_limit( 'login', $email, 10, 15 * MINUTE_IN_SECONDS );
		if ( is_wp_error( $limited ) ) {
			return $limited;
		}

		$user = wp_authenticate(
			$email,
			(string) $request->get_param( 'password' )
		);
		if ( $user instanceof WP_User ) {
			wp_cache_delete( $user->ID, 'users' );
			$user = get_user_by( 'id', $user->ID );
			if ( ! $user instanceof WP_User || ! wp_check_password( (string) $request->get_param( 'password' ), $user->user_pass, $user->ID ) ) return $this->unauthorized_error();
		}
		if ( is_wp_error( $user ) || ! $user instanceof WP_User || ( ! $this->is_allowed_customer( $user ) && ! MobiShop_Storefront_Admin::accepts( $user ) ) ) {
			return new WP_Error(
				'mobishop_auth_invalid_credentials',
				__( 'The email address or password is incorrect.', 'mobi2app-connector' ),
				array( 'status' => 401 )
			);
		}

		return $this->issue_verified_session( $user );
	}

	/** Create the same WooCommerce customer account used by the website. */
	public function register_customer( WP_REST_Request $request ) {
		$secure = $this->require_https();
		if ( is_wp_error( $secure ) ) {
			return $secure;
		}

		$email    = $this->request_email( $request );
		$password = (string) $request->get_param( 'password' );
		$limited  = $this->rate_limit( 'register', $email, 5, HOUR_IN_SECONDS );
		if ( is_wp_error( $limited ) ) {
			return $limited;
		}

		if ( email_exists( $email ) ) {
			return new WP_Error(
				'mobishop_auth_account_exists',
				__( 'An account already exists for this email address.', 'mobi2app-connector' ),
				array( 'status' => 409 )
			);
		}
		if ( strlen( $password ) < 8 || strlen( $password ) > 4096 ) {
			return new WP_Error(
				'mobishop_auth_weak_password',
				__( 'Use a password containing at least 8 characters.', 'mobi2app-connector' ),
				array( 'status' => 400 )
			);
		}
		if ( ! function_exists( 'wc_create_new_customer' ) ) {
			return new WP_Error(
				'mobishop_auth_woocommerce_unavailable',
				__( 'WooCommerce customer registration is unavailable.', 'mobi2app-connector' ),
				array( 'status' => 503 )
			);
		}

		$user_id = wc_create_new_customer( $email, '', $password );
		if ( is_wp_error( $user_id ) ) {
			$status = 'registration-error-email-exists' === $user_id->get_error_code() ? 409 : 400;
			return new WP_Error(
				'mobishop_auth_registration_failed',
				wp_strip_all_tags( $user_id->get_error_message() ),
				array( 'status' => $status )
			);
		}

		$user = get_user_by( 'id', (int) $user_id );
		if ( ! $user instanceof WP_User || ! $this->is_allowed_customer( $user ) ) {
			return new WP_Error(
				'mobishop_auth_registration_failed',
				__( 'The customer account could not be loaded.', 'mobi2app-connector' ),
				array( 'status' => 500 )
			);
		}
		if ( class_exists( 'MobiShop_Analytics' ) ) {
			MobiShop_Analytics::mark_mobile_registration( $user->ID );
		}

		return $this->issue_session_response( $user );
	}

	/** Start the website's Nextend Google or Facebook flow. */
	public function social_start( WP_REST_Request $request ) {
		$secure = $this->require_https();
		if ( is_wp_error( $secure ) ) {
			return $secure;
		}

		$provider = sanitize_key( (string) $request->get_param( 'provider' ) );
		$state    = trim( (string) $request->get_param( 'state' ) );
		$verifier = trim( (string) $request->get_param( 'verifier' ) );
		$limited  = $this->rate_limit( 'social-start', $provider, 20, 10 * MINUTE_IN_SECONDS );
		if ( is_wp_error( $limited ) ) {
			return $limited;
		}

		$request_id = $this->random_secret( 32 );
		if ( '' === $request_id ) {
			return new WP_Error(
				'mobishop_auth_social_start_failed',
				__( 'A secure social sign-in request could not be created.', 'mobi2app-connector' ),
				array( 'status' => 500 )
			);
		}

		$callback_url = add_query_arg(
			'request_id',
			$request_id,
			rest_url( 'mobishop/v1/auth/social/callback' )
		);
		$authorize_url = $this->render_social_authorize_url(
			$provider,
			$callback_url,
			$request_id
		);
		if ( is_wp_error( $authorize_url ) ) {
			return $authorize_url;
		}

		set_transient(
			$this->social_key( 'request', $request_id ),
			array(
				'provider'      => $provider,
				'state'         => $state,
				'state_hash'    => $this->social_secret_hash( $state ),
				'verifier_hash' => $this->social_secret_hash( $verifier ),
				'created'       => time(),
			),
			self::SOCIAL_TTL
		);

		return $this->no_store_response(
			array(
				'authorize_url' => $authorize_url,
				'expires_in'    => self::SOCIAL_TTL,
			)
		);
	}

	/** Capture the authenticated WordPress user before Nextend redirects. */
	public function capture_social_login( $user_id, $provider = null ): void {
		if ( ! class_exists( 'NextendSocialLogin', false ) || ! is_callable( array( 'NextendSocialLogin', 'getTrackerData' ) ) ) {
			return;
		}

		$tracker = (string) NextendSocialLogin::getTrackerData();
		if ( ! preg_match( '/^mobishop:([A-Za-z0-9_-]{43,128})$/', $tracker, $matches ) ) {
			return;
		}

		$request_id = $matches[1];
		$request_key = $this->social_key( 'request', $request_id );
		$pending     = get_transient( $request_key );
		$user        = get_user_by( 'id', (int) $user_id );
		if ( ! is_array( $pending ) || ! $user instanceof WP_User || ( ! $this->is_allowed_customer( $user ) && ! MobiShop_Storefront_Admin::accepts( $user ) ) ) {
			return;
		}
		$provider_id = is_object( $provider ) && is_callable( array( $provider, 'getId' ) )
			? sanitize_key( (string) $provider->getId() )
			: ( is_string( $provider ) ? sanitize_key( $provider ) : '' );
		if ( '' !== $provider_id && $provider_id !== (string) ( $pending['provider'] ?? '' ) ) {
			return;
		}
		if ( isset( $pending['code'] ) && $this->is_social_secret( (string) $pending['code'] ) ) {
			return;
		}

		$code = $this->random_secret( 32 );
		if ( '' === $code ) {
			return;
		}

		set_transient(
			$this->social_key( 'code', $code ),
			array(
				'user_id'       => $user->ID,
				'generation'    => (string) get_user_meta( $user->ID, '_mobishop_auth_generation_v1', true ),
				'request_id'    => $request_id,
				'state_hash'    => (string) ( $pending['state_hash'] ?? '' ),
				'verifier_hash' => (string) ( $pending['verifier_hash'] ?? '' ),
			),
			self::SOCIAL_CODE_TTL
		);
		$pending['code']    = $code;
		$pending['user_id'] = $user->ID;
		set_transient( $request_key, $pending, self::SOCIAL_CODE_TTL );
	}

	/** Redirect the completed browser flow back to the installed mobile app. */
	public function social_callback( WP_REST_Request $request ) {
		$secure = $this->require_https();
		if ( is_wp_error( $secure ) ) {
			return $secure;
		}

		$request_id = trim( (string) $request->get_param( 'request_id' ) );
		$pending    = get_transient( $this->social_key( 'request', $request_id ) );
		$code       = is_array( $pending ) ? (string) ( $pending['code'] ?? '' ) : '';
		$state      = is_array( $pending ) ? (string) ( $pending['state'] ?? '' ) : '';
		if ( ! $this->is_social_secret( $code ) || ! $this->is_social_secret( $state ) ) {
			return new WP_Error(
				'mobishop_auth_social_not_completed',
				__( 'Social sign-in was not completed or has expired.', 'mobi2app-connector' ),
				array( 'status' => 400 )
			);
		}

		$app_url = sprintf(
			'%s://auth/social-callback?code=%s&state=%s',
			self::SOCIAL_SCHEME,
			rawurlencode( $code ),
			rawurlencode( $state )
		);
		$response = new WP_REST_Response( null, 302 );
		$response->header( 'Location', $app_url );
		$response->header( 'Cache-Control', 'no-store, no-cache, must-revalidate, max-age=0' );
		$response->header( 'Pragma', 'no-cache' );
		$response->header( 'Referrer-Policy', 'no-referrer' );
		return $response;
	}

	/** Exchange the one-time browser handoff for a normal mobile session. */
	public function social_exchange( WP_REST_Request $request ) {
		$secure = $this->require_https();
		if ( is_wp_error( $secure ) ) {
			return $secure;
		}

		$code     = trim( (string) $request->get_param( 'code' ) );
		$state    = trim( (string) $request->get_param( 'state' ) );
		$verifier = trim( (string) $request->get_param( 'verifier' ) );
		$limited  = $this->rate_limit( 'social-exchange', substr( $code, 0, 16 ), 15, 10 * MINUTE_IN_SECONDS );
		if ( is_wp_error( $limited ) ) {
			return $limited;
		}

		$code_key = $this->social_key( 'code', $code );
		$handoff  = get_transient( $code_key );
		if ( ! is_array( $handoff ) ||
			! hash_equals( (string) ( $handoff['state_hash'] ?? '' ), $this->social_secret_hash( $state ) ) ||
			! hash_equals( (string) ( $handoff['verifier_hash'] ?? '' ), $this->social_secret_hash( $verifier ) ) ) {
			return new WP_Error(
				'mobishop_auth_social_invalid_handoff',
				__( 'The social sign-in request is invalid or expired.', 'mobi2app-connector' ),
				array( 'status' => 401 )
			);
		}

		$user = get_user_by( 'id', (int) ( $handoff['user_id'] ?? 0 ) );
		if ( ! $user instanceof WP_User || ( ! $this->is_allowed_customer( $user ) && ! MobiShop_Storefront_Admin::accepts( $user ) ) ) {
			return $this->unauthorized_error();
		}
		if ( (string) ( $handoff['generation'] ?? '' ) !== (string) get_user_meta( $user->ID, '_mobishop_auth_generation_v1', true ) ) return $this->unauthorized_error();

		// Only the atomic deletion winner may redeem this immutable handoff.
		if ( ! delete_transient( $code_key ) ) {
			return new WP_Error(
				'mobishop_auth_social_invalid_handoff',
				__( 'The social sign-in request is invalid or expired.', 'mobi2app-connector' ),
				array( 'status' => 401 )
			);
		}
		$request_id = (string) ( $handoff['request_id'] ?? '' );
		if ( $this->is_social_secret( $request_id ) ) {
			delete_transient( $this->social_key( 'request', $request_id ) );
		}
		return $this->issue_verified_session( $user );
	}

	/** Return the profile attached to a valid mobile session. */
	public function current_customer( WP_REST_Request $request ) {
		$user = $this->user_from_request( $request );
		if ( ! $user instanceof WP_User ) {
			return $this->unauthorized_error();
		}

		return $this->no_store_response(
			array( 'user' => $this->customer_payload( $user ) )
		);
	}

	/** Revoke only the mobile session used for this request. */
	public function logout( WP_REST_Request $request ) {
		$context = $this->session_context_from_request( $request );
		if ( is_wp_error( $context ) ) {
			return $context;
		}

		$result = $this->mutate_sessions(
			$context['user_id'],
			static function ( array $current ) use ( $context ): array {
				return array_values(
					array_filter(
						$current,
						static fn( array $session ): bool => ! hash_equals( $context['session_hash'], (string) $session['hash'] )
					)
				);
			}
		);
		if ( is_wp_error( $result ) ) {
			return $result;
		}

		// Preserve optional integrations' callback contract after verified revocation.
		// Keep other devices and replacement accounts bound to their own sessions.
		if ( is_callable( array( 'MobiShop_Push_Service', 'unbind_session' ) ) ) {
			$result = MobiShop_Push_Service::unbind_session( $context['user_id'], $context['session_hash'], static fn() => true );
			if ( is_wp_error( $result ) ) {
				return $result;
			}
		}

		return $this->no_store_response( array( 'success' => true ) );
	}

	/** Validated internal context; never expose the session hash as a credential. */
	public function session_context_from_request( WP_REST_Request $request ) {
		$secure = $this->require_https();
		if ( is_wp_error( $secure ) ) {
			return $secure;
		}
		$user = $this->user_from_request( $request );
		if ( ! $user instanceof WP_User ) {
			return $this->unauthorized_error();
		}
		$target = $this->token_hash( $this->token_from_request( $request ) );
		foreach ( $this->sessions_for( $user->ID ) as $session ) {
			if ( (int) $session['expires'] > time() && hash_equals( $target, (string) $session['hash'] ) ) {
				return array(
					'user_id'       => $user->ID,
					'session_hash'  => $target,
					'session_scope' => $this->scope_for_session( $target ),
					'expires'       => (int) $session['expires'],
				);
			}
		}
		return $this->unauthorized_error();
	}

	/** Non-secret, domain-separated opaque scope, stable for this session only. */
	private function scope_for_session( string $session_hash ): string {
		return 'mss1_' . hash_hmac( 'sha256', 'mobishop-push-session-scope-v1|' . $session_hash, wp_salt( 'auth' ) );
	}

	/** Internal push operation: user-session lease always precedes the device lease. */
	public function with_live_push_session( array $binding, callable $operation ) {
		$user_id = (int) ( $binding['user_id'] ?? 0 );
		$hash = (string) ( $binding['session_hash'] ?? '' );
		if ( $user_id <= 0 || ! preg_match( '/^[a-f0-9]{64}$/', $hash ) ) return $this->unauthorized_error();
		$outcome = $this->unauthorized_error();
		$guard = $this->mutate_sessions( $user_id, function ( array $current ) use ( $user_id, $hash, $operation, &$outcome ): array {
			if ( $this->user_for_session_hash( $user_id, $hash, $current ) instanceof WP_User ) {
				$outcome = $operation();
			}
			return $current;
		} );
		return is_wp_error( $guard ) ? $guard : $outcome;
	}

	/**
	 * Verifies the exact session used for this request is fresh, then atomically
	 * marks a connector-defined deletion pending and revokes every session for the
	 * user inside the same per-user lock used by login/logout. A concurrent login
	 * already queued on that lock is re-checked by {@see issue_session_response()}
	 * once it finally runs, so it can never resurrect a session after this request
	 * has committed.
	 *
	 * @param callable $mark_pending fn( int $user_id ): bool Persists the deletion
	 *                                intent and reliably schedules its worker. Must
	 *                                be fail-closed: returning false aborts before
	 *                                any session is revoked.
	 * @return array|WP_Error array( 'user_id' => int ) on success.
	 */
	public function begin_self_deletion( WP_REST_Request $request, int $max_age_seconds, callable $mark_pending, bool $revoke = true ) {
		$secure = $this->require_https();
		if ( is_wp_error( $secure ) ) {
			return $secure;
		}
		$user = $this->user_from_request( $request );
		if ( ! $user instanceof WP_User ) {
			return $this->unauthorized_error();
		}

		$target  = $this->token_hash( $this->token_from_request( $request ) );
		$user_id = $user->ID;
		$outcome = 'not_found';
		$result  = $this->mutate_sessions(
			$user_id,
			function ( array $current ) use ( $target, $max_age_seconds, $user_id, $mark_pending, $revoke, &$outcome ): array {
				$now = time();
				$fresh_user = get_user_by( 'id', $user_id );
				if ( ! $fresh_user instanceof WP_User || ! $this->is_allowed_customer( $fresh_user ) || ! $this->is_customer_ready( $fresh_user ) ) {
					return $current;
				}
				foreach ( $current as $session ) {
					if ( (int) $session['expires'] <= $now || ! hash_equals( $target, (string) $session['hash'] ) ) {
						continue;
					}
					$created = (int) $session['created'];
					if ( $created > $now || $created <= 0 || ( $now - $created ) > $max_age_seconds ) {
						$outcome = 'stale';
						return $current;
					}
					if ( ! $mark_pending( $user_id ) ) {
						$outcome = 'mark_failed';
						return $current;
					}
					$outcome = 'success';
					return $revoke ? array() : $current;
				}
				return $current;
			}
		);
		if ( is_wp_error( $result ) ) {
			return $result;
		}
		if ( 'mark_failed' === $outcome ) {
			return $this->session_store_error();
		}
		if ( 'stale' === $outcome ) {
			return new WP_Error(
				'mobishop_account_deletion_reauth',
				__( 'Sign in again to confirm this request.', 'mobi2app-connector' ),
				array( 'status' => 403 )
			);
		}
		if ( 'not_found' === $outcome ) {
			return $this->unauthorized_error();
		}
		return array( 'user_id' => $user_id );
	}

	/** Permission callback for token-protected mobile endpoints. */
	public function authenticate_route( WP_REST_Request $request ) {
		return $this->user_from_request( $request ) instanceof WP_User
			? true
			: $this->unauthorized_error();
	}

	/** Resolve the verified token owner without trusting a WordPress cookie. */
	public function customer_id_from_request( WP_REST_Request $request ): int {
		$user = $this->user_from_request( $request );
		return $user instanceof WP_User ? (int) $user->ID : 0;
	}

	/**
	 * Authenticate mobile tokens only for customer-facing REST namespaces.
	 *
	 * This lets Woo Store API associate checkout orders with the customer while
	 * never turning the token into a wp-admin or arbitrary REST credential.
	 *
	 * @param int|false $user_id Previously authenticated user id.
	 * @return int|false
	 */
	public function determine_current_user( $user_id ) {
		if ( ! empty( $user_id ) || ! defined( 'REST_REQUEST' ) || ! REST_REQUEST || ! $this->is_mobile_rest_request() ) {
			return $user_id;
		}

		$token = $this->token_from_server();
		$user  = $this->user_for_token( $token );
		return $user instanceof WP_User ? $user->ID : $user_id;
	}

	private function issue_verified_session( WP_User $user ) {
		$owner_proof = null;
		if ( MobiShop_Storefront_Admin::accepts( $user ) ) {
			$owner_proof = array( 'id' => $user->ID, 'password' => (string) $user->user_pass,
				'generation' => (string) get_user_meta( $user->ID, '_mobishop_auth_generation_v1', true ) );
			$user = MobiShop_Storefront_Admin::resolve( $user );
			if ( is_wp_error( $user ) ) return $user;
		}
		return $this->issue_session_response( $user, $owner_proof );
	}

	/** Issue a random, revocable, expiring customer session. */
	private function issue_session_response( WP_User $user, ?array $owner_proof = null ) {
		if ( ! $this->is_allowed_customer( $user ) ) return $this->unauthorized_error();
		// Apply the store's required profile step to every session entry point,
		// including the older email and browser social endpoints.
		if ( ! $this->is_customer_ready( $user ) ) {
			return new WP_Error(
				'mobishop_auth_profile_required',
				__( 'Complete the required account information before signing in.', 'mobi2app-connector' ),
				array( 'status' => 403 )
			);
		}
		try {
			$secret = bin2hex( random_bytes( 32 ) );
		} catch ( Throwable $error ) {
			return new WP_Error(
				'mobishop_auth_session_failed',
				__( 'A secure customer session could not be created.', 'mobi2app-connector' ),
				array( 'status' => 500 )
			);
		}

		$token    = self::TOKEN_PREFIX . '.' . $user->ID . '.' . $secret;
		$now      = time();
		$lifetime = (int) apply_filters(
			'mobishop_auth_session_lifetime',
			30 * DAY_IN_SECONDS,
			$user
		);
		$lifetime = max( HOUR_IN_SECONDS, min( 90 * DAY_IN_SECONDS, $lifetime ) );
		$expires     = $now + $lifetime;
		$new_session = array(
			'hash'    => $this->token_hash( $token ),
			'created' => $now,
			'expires' => $expires,
			'generation' => (string) get_user_meta( $user->ID, '_mobishop_auth_generation_v1', true ),
		);
		$blocked = false;
		$credentials_changed = false;
		$result  = $this->mutate_sessions(
			$user->ID,
			static function ( array $current ) use ( $now, $new_session, $user, $owner_proof, &$blocked, &$credentials_changed ): array {
				if ( $owner_proof !== null ) {
					$owner_id = (int) ( $owner_proof['id'] ?? 0 );
					wp_cache_delete( $owner_id, 'users' );
					wp_cache_delete( $owner_id, 'user_meta' );
					$owner = get_user_by( 'id', $owner_id );
					if ( ! MobiShop_Storefront_Admin::accepts( $owner ) || MobiShop_Storefront_Admin::data_owner_id( $user->ID ) !== $owner_id
						|| (string) $owner->user_pass !== $owner_proof['password']
						|| (string) get_user_meta( $owner_id, '_mobishop_auth_generation_v1', true ) !== $owner_proof['generation'] ) {
						$credentials_changed = true;
						return $current;
					}
				}
				wp_cache_delete( $user->ID, 'users' );
				wp_cache_delete( $user->ID, 'user_meta' );
				$fresh = get_user_by( 'id', $user->ID );
				if ( ! $fresh instanceof WP_User || (string) $fresh->user_pass !== (string) $user->user_pass
					|| (string) get_user_meta( $user->ID, '_mobishop_auth_generation_v1', true ) !== $new_session['generation'] ) {
					$credentials_changed = true;
					return $current;
				}
				// Re-checked inside the same per-user lock a pending deletion uses to
				// revoke sessions, so a login already queued for this lock cannot
				// resurrect a session for a user whose deletion just committed.
				if ( class_exists( 'MobiShop_Customer_Account_Deletion' ) && MobiShop_Customer_Account_Deletion::is_pending( $user->ID ) ) {
					$blocked = true;
					return $current;
				}
				$pruned     = array_values(
					array_filter(
						$current,
						static fn( array $session ): bool => (int) $session['expires'] > $now
					)
				);
				$pruned     = array_slice( $pruned, -( self::MAX_SESSIONS - 1 ) );
				$pruned[]   = $new_session;
				return $pruned;
			}
		);
		if ( is_wp_error( $result ) ) {
			return $result;
		}
		if ( $credentials_changed ) return $this->unauthorized_error();
		if ( $blocked ) {
			return new WP_Error(
				'mobishop_auth_account_deletion_pending',
				__( 'This account can no longer sign in.', 'mobi2app-connector' ),
				array( 'status' => 403 )
			);
		}
		if ( class_exists( 'MobiShop_Analytics' ) ) {
			MobiShop_Analytics::mark_mobile_customer( $user->ID );
		}

		return $this->no_store_response(
			array(
				'token'      => $token,
				'expires_at' => gmdate( 'c', $expires ),
				'session_scope' => $this->scope_for_session( $this->token_hash( $token ) ),
				'user'       => $this->customer_payload( $user ),
			)
		);
	}

	/** Resolve and validate a token without storing the raw value. */
	private function user_for_token( string $token ): ?WP_User {
		if ( ! preg_match( '/^' . self::TOKEN_PREFIX . '\.([1-9][0-9]*)\.([a-f0-9]{64})$/', $token, $matches ) ) {
			return null;
		}
		$user_id = (int) $matches[1];
		$target  = $this->token_hash( $token );
		wp_cache_delete( $user_id, 'user_meta' );
		return $this->user_for_session_hash( $user_id, $target, $this->sessions_for( $user_id ) );
	}

	/** Share the complete session policy with internal push eligibility checks. */
	private function user_for_session_hash( int $user_id, string $target, array $sessions ): ?WP_User {
		$now     = time();
		$matched = false;

		foreach ( $sessions as $session ) {
			if ( (int) $session['expires'] <= $now ) {
				continue;
			}
			if ( hash_equals( (string) $session['hash'], $target )
				&& (string) ( $session['generation'] ?? '' ) === (string) get_user_meta( $user_id, '_mobishop_auth_generation_v1', true ) ) {
				$matched = true;
				break;
			}
		}
		if ( ! $matched ) {
			return null;
		}

		$user = get_user_by( 'id', $user_id );
		if ( ! $user instanceof WP_User || ! $this->is_allowed_customer( $user ) || ! $this->is_customer_ready( $user ) ) {
			return null;
		}
		// Defense-in-depth: the pending user's sessions are already revoked by the
		// same locked transaction that sets this flag, but a pending user must
		// never authenticate even if a stale session row somehow survives.
		if ( class_exists( 'MobiShop_Customer_Account_Deletion' ) && MobiShop_Customer_Account_Deletion::is_pending( $user_id ) ) {
			return null;
		}
		return $user;
	}

	/** Readiness filters must inspect the supplied user, without resolving the current user again. */
	private function is_customer_ready( WP_User $user ): bool {
		if ( class_exists( 'MobiShop_Customer_Account_Deletion' ) && MobiShop_Customer_Account_Deletion::is_pending( $user->ID ) ) return false;
		return (bool) apply_filters( 'mobishop_auth_customer_ready', ! get_user_meta( $user->ID, 'kidia_phone_setup_required', true ), $user );
	}

	/** Authenticate from authoritative metadata; stale caches cannot prove a session. */
	private function sessions_for( int $user_id ): array {
		$sessions = $this->uncached_sessions( $user_id );
		return is_wp_error( $sessions ) ? array() : $sessions;
	}

	private function normalize_sessions( $stored ): array {
		$sessions = array();
		if ( ! is_array( $stored ) ) {
			return $sessions;
		}
		foreach ( $stored as $session ) {
			if ( ! is_array( $session ) ) {
				continue;
			}
			$hash    = isset( $session['hash'] ) ? (string) $session['hash'] : '';
			$created = isset( $session['created'] ) ? (int) $session['created'] : 0;
			$expires = isset( $session['expires'] ) ? (int) $session['expires'] : 0;
			if ( ! preg_match( '/^[a-f0-9]{64}$/', $hash ) || $created <= 0 || $expires <= $created ) {
				continue;
			}
			$sessions[] = array(
				'hash'    => $hash,
				'created' => $created,
				'expires' => $expires,
				'generation' => is_string( $session['generation'] ?? null ) ? $session['generation'] : '',
			);
		}
		return array_slice( $sessions, -self::MAX_SESSIONS );
	}

	/** Read the authoritative row without relying on the shared metadata cache. */
	private function uncached_sessions( int $user_id ) {
		global $wpdb;
		$wpdb->last_error = '';
		$rows = $wpdb->get_results(
			$wpdb->prepare(
				"SELECT meta_value FROM {$wpdb->usermeta} WHERE user_id = %d AND meta_key = %s ORDER BY umeta_id ASC LIMIT 1",
				$user_id,
				self::SESSION_META_KEY
			),
			ARRAY_A
		);
		if ( ! is_array( $rows ) || '' !== $wpdb->last_error ) {
			return $this->session_store_error();
		}
		return $this->normalize_sessions( $rows ? maybe_unserialize( $rows[0]['meta_value'] ) : array() );
	}

	/**
	 * Serialize session reads/writes for one user behind a MySQL advisory lock so a
	 * concurrent login, logout or token-lookup cleanup can never resurrect a session
	 * another request already revoked, or drop one another request just issued.
	 *
	 * @param callable $mutator Receives the fresh, locked session list and returns the
	 *                           list to persist.
	 * @return array|WP_Error The persisted session list, or a WP_Error if the lock or
	 *                        the write could not be obtained/verified.
	 */
	private function mutate_sessions( int $user_id, callable $mutator ) {
		global $wpdb;
		if ( ! isset( $wpdb ) || ! is_object( $wpdb ) ) {
			return $this->session_store_error();
		}

		$lock_name = $this->session_lock_name( $user_id );
		$acquired  = (string) $wpdb->get_var( $wpdb->prepare( 'SELECT GET_LOCK(%s, %d)', $lock_name, 3 ) );
		if ( '1' !== $acquired ) {
			return $this->session_store_error();
		}

		try {
			// Unlocked readers can refill a shared cache with old data even after
			// deletion. Neither mutation input nor verification may trust that cache.
			wp_cache_delete( $user_id, 'user_meta' );
			$current = $this->uncached_sessions( $user_id );
			if ( is_wp_error( $current ) ) {
				return $current;
			}
			$sessions = array_values( $mutator( $current ) );
			if ( $sessions === $current ) {
				return $sessions;
			}

			update_user_meta( $user_id, self::SESSION_META_KEY, $sessions );
			// update_user_meta()/update_metadata() returns false both on failure and on a
			// no-op write, so only a verified re-read can tell those apart.
			wp_cache_delete( $user_id, 'user_meta' );
			$verified = $this->uncached_sessions( $user_id );
			if ( is_wp_error( $verified ) || $verified !== $sessions ) {
				return $this->session_store_error();
			}
			return $sessions;
		} finally {
			$wpdb->query( $wpdb->prepare( 'SELECT RELEASE_LOCK(%s)', $lock_name ) );
		}
	}

	/** MySQL advisory lock names are capped at 64 characters. */
	private function session_lock_name( int $user_id ): string {
		global $wpdb;
		$table = ( isset( $wpdb->usermeta ) && is_string( $wpdb->usermeta ) ) ? $wpdb->usermeta : 'usermeta';
		return substr( 'mobishop_uml_' . md5( $table . '|' . self::SESSION_META_KEY . '|' . $user_id ), 0, 64 );
	}

	private function session_store_error(): WP_Error {
		return new WP_Error(
			'mobishop_auth_session_unavailable',
			__( 'The customer session store is temporarily unavailable. Please try again.', 'mobi2app-connector' ),
			array( 'status' => 503 )
		);
	}

	/** Keep elevated WordPress accounts out of the customer token surface. */
	private function is_allowed_customer( WP_User $user ): bool {
		if ( ! MobiShop_Storefront_Admin::valid_session_user( $user ) ) return false;
		// Do not call user_can() while determine_current_user is resolving a
		// mobile token. Capability filters installed by another plugin may ask
		// for the current user again, recursively re-entering this method until
		// PHP-FPM is exhausted and Nginx returns 502. WP_User has already loaded
		// its roles and primitive capabilities, so they are safe to inspect
		// directly here.
		$roles   = array_map( 'sanitize_key', (array) $user->roles );
		$allcaps = is_array( $user->allcaps ?? null ) ? $user->allcaps : array();
		if ( in_array( 'administrator', $roles, true ) ||
			in_array( 'shop_manager', $roles, true ) ||
			! empty( $allcaps['manage_options'] ) ||
			! empty( $allcaps['edit_users'] ) ||
			! empty( $allcaps['manage_woocommerce'] ) ) {
			return false;
		}
		$allowed_roles = (array) apply_filters(
			'mobishop_auth_allowed_roles',
			array( 'customer', 'subscriber' ),
			$user
		);
		return ! empty( array_intersect( array_map( 'sanitize_key', $allowed_roles ), $roles ) );
	}

	/** Small customer profile used by the account header and future pages. */
	private function customer_payload( WP_User $user ): array {
		$profile = array(
			'id'           => $user->ID,
			'email'        => MobiShop_Storefront_Admin::contact_email( $user ) ?: sanitize_email( $user->user_email ),
			'display_name' => sanitize_text_field( $user->display_name ),
			'first_name'   => sanitize_text_field( (string) get_user_meta( $user->ID, 'first_name', true ) ),
			'last_name'    => sanitize_text_field( (string) get_user_meta( $user->ID, 'last_name', true ) ),
		);
		// UI hint only. The deletion endpoint still checks ownership independently.
		if ( str_starts_with( (string) $user->user_login, 'mobishop_shop_' ) ) {
			$owner_id = MobiShop_Storefront_Admin::data_owner_id( $user->ID );
			if ( $owner_id > 0 && $owner_id !== (int) $user->ID ) {
				$profile['self_deletion_protected'] = true;
			}
		}
		return $profile;
	}

	/** Rate limit public auth actions without persisting raw emails or IPs. */
	private function rate_limit( string $action, string $identifier, int $limit, int $window ) {
		$address = isset( $_SERVER['REMOTE_ADDR'] )
			? sanitize_text_field( wp_unslash( $_SERVER['REMOTE_ADDR'] ) )
			: 'unknown';
		$scope = $action . '|' . $address . '|' . strtolower( trim( $identifier ) );
		$key   = 'mobishop_auth_' . substr(
			hash_hmac( 'sha256', $scope, wp_salt( 'auth' ) ),
			0,
			40
		);
		$count = (int) get_transient( $key );
		if ( $count >= $limit ) {
			return new WP_Error(
				'mobishop_auth_rate_limited',
				__( 'Too many attempts. Please wait and try again.', 'mobi2app-connector' ),
				array( 'status' => 429 )
			);
		}
		set_transient( $key, $count + 1, $window );
		return true;
	}

	/** Extract the token from a REST request. */
	private function token_from_request( WP_REST_Request $request ): string {
		$token = trim( (string) $request->get_header( 'x-mobishop-session' ) );
		if ( '' !== $token ) {
			return $this->normalize_token( $token );
		}
		$authorization = trim( (string) $request->get_header( 'authorization' ) );
		return preg_match( '/^Bearer\s+(.+)$/i', $authorization, $matches )
			? $this->normalize_token( $matches[1] )
			: '';
	}

	/** Extract the same header before the REST request object is constructed. */
	private function token_from_server(): string {
		$token = filter_var( wp_unslash( $_SERVER['HTTP_X_MOBISHOP_SESSION'] ?? '' ), FILTER_VALIDATE_REGEXP, array( 'options' => array( 'regexp' => '/\A[\x20-\x7E]{0,512}\z/' ) ) );
		if ( false === $token ) return '';
		if ( '' !== trim( (string) $token ) ) {
			return $this->normalize_token( (string) $token );
		}
		$authorization = isset( $_SERVER['HTTP_AUTHORIZATION'] )
			? filter_var( wp_unslash( $_SERVER['HTTP_AUTHORIZATION'] ), FILTER_VALIDATE_REGEXP, array( 'options' => array( 'regexp' => '/\A[\x20-\x7E]{1,512}\z/' ) ) )
			: filter_var( wp_unslash( $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '' ), FILTER_VALIDATE_REGEXP, array( 'options' => array( 'regexp' => '/\A[\x20-\x7E]{1,512}\z/' ) ) );
		return preg_match( '/^Bearer\s+(.+)$/i', trim( $authorization ), $matches )
			? $this->normalize_token( $matches[1] )
			: '';
	}

	private function normalize_token( string $token ): string {
		$token = trim( $token );
		return strlen( $token ) <= 512 && ! preg_match( '/[\x00-\x1F\x7F]/', $token )
			? $token
			: '';
	}

	private function user_from_request( WP_REST_Request $request ): ?WP_User {
		return $this->user_for_token( $this->token_from_request( $request ) );
	}

	private function token_hash( string $token ): string {
		return hash_hmac( 'sha256', $token, wp_salt( 'auth' ) );
	}

	/** Limit automatic authentication to the plugin and Store API routes. */
	private function is_mobile_rest_request(): bool {
		$route = isset( $GLOBALS['wp']->query_vars['rest_route'] )
			? (string) $GLOBALS['wp']->query_vars['rest_route']
			: '';
		if ( $route !== '' ) {
			return str_starts_with( $route, '/wc/store/' ) || str_starts_with( $route, '/mobishop/v1/' );
		}
		// Accept an origin-form request target only; never an absolute or network URL.
		$uri = filter_var( wp_unslash( $_SERVER['REQUEST_URI'] ?? '' ), FILTER_VALIDATE_REGEXP, array( 'options' => array( 'regexp' => '~\A/(?!/)[^\x00-\x20\x7F\x5C]*\z~' ) ) );
		if ( $uri === false ) return false;
		$path = (string) wp_parse_url( $uri, PHP_URL_PATH );
		$rest_url = rest_url();
		$rest_path = rtrim( (string) wp_parse_url( $rest_url, PHP_URL_PATH ), '/' );
		if ( $rest_path === '' || wp_parse_url( $rest_url, PHP_URL_QUERY ) !== null ) {
			return false;
		}
		return str_starts_with( $path, $rest_path . '/wc/store/' ) || str_starts_with( $path, $rest_path . '/mobishop/v1/' );
	}

	/** Render Nextend's own provider URL so its configured website app is reused. */
	private function render_social_authorize_url( string $provider, string $callback_url, string $request_id ) {
		if ( ! in_array( $provider, array( 'google', 'facebook' ), true ) || ! shortcode_exists( 'nextend_social_login' ) ) {
			return new WP_Error(
				'mobishop_auth_social_unavailable',
				__( 'Google or Facebook sign-in is not available on this store.', 'mobi2app-connector' ),
				array( 'status' => 503 )
			);
		}

		$shortcode = sprintf(
			'[nextend_social_login provider="%s" redirect="%s" trackerdata="mobishop:%s"]',
			$provider,
			esc_url_raw( $callback_url ),
			$request_id
		);
		$html = do_shortcode( $shortcode );
		if ( ! preg_match( '/<a\b[^>]*\bhref=(["\'])(.*?)\1/i', $html, $matches ) ) {
			return new WP_Error(
				'mobishop_auth_social_unavailable',
				__( 'The selected social sign-in provider is not enabled.', 'mobi2app-connector' ),
				array( 'status' => 503 )
			);
		}

		$authorize_url = html_entity_decode( $matches[2], ENT_QUOTES | ENT_HTML5, 'UTF-8' );
		if ( str_starts_with( $authorize_url, '/' ) ) {
			$authorize_url = home_url( $authorize_url );
		}
		$target = wp_parse_url( $authorize_url );
		$home   = wp_parse_url( home_url( '/' ) );
		if ( ! is_array( $target ) || ! is_array( $home ) || ! $this->same_origin_parts( $target, $home ) ) {
			return new WP_Error(
				'mobishop_auth_social_invalid_url',
				__( 'The social sign-in provider returned an unsafe URL.', 'mobi2app-connector' ),
				array( 'status' => 500 )
			);
		}

		$query = array();
		parse_str( (string) ( $target['query'] ?? '' ), $query );
		if ( $provider !== sanitize_key( (string) ( $query['loginSocial'] ?? '' ) ) ) {
			return new WP_Error(
				'mobishop_auth_social_invalid_url',
				__( 'The social sign-in provider returned an invalid URL.', 'mobi2app-connector' ),
				array( 'status' => 500 )
			);
		}
		return $authorize_url;
	}

	private function same_origin_parts( array $left, array $right ): bool {
		$left_scheme  = strtolower( (string) ( $left['scheme'] ?? '' ) );
		$right_scheme = strtolower( (string) ( $right['scheme'] ?? '' ) );
		$left_host    = strtolower( (string) ( $left['host'] ?? '' ) );
		$right_host   = strtolower( (string) ( $right['host'] ?? '' ) );
		$left_port    = isset( $left['port'] ) ? (int) $left['port'] : ( 'https' === $left_scheme ? 443 : 80 );
		$right_port   = isset( $right['port'] ) ? (int) $right['port'] : ( 'https' === $right_scheme ? 443 : 80 );
		return 'https' === $left_scheme &&
			$left_scheme === $right_scheme &&
			'' !== $left_host &&
			$left_host === $right_host &&
			$left_port === $right_port;
	}

	private function random_secret( int $byte_length ): string {
		try {
			return rtrim( strtr( base64_encode( random_bytes( $byte_length ) ), '+/', '-_' ), '=' );
		} catch ( Throwable $error ) {
			return '';
		}
	}

	private function is_social_secret( string $value ): bool {
		return 1 === preg_match( '/^[A-Za-z0-9_-]{43,128}$/', $value );
	}

	private function social_secret_hash( string $value ): string {
		return hash_hmac( 'sha256', $value, wp_salt( 'auth' ) );
	}

	private function social_key( string $type, string $value ): string {
		return 'mobishop_auth_social_' . sanitize_key( $type ) . '_' . substr(
			hash_hmac( 'sha256', $value, wp_salt( 'auth' ) ),
			0,
			40
		);
	}

	private function request_email( WP_REST_Request $request ): string {
		return strtolower( sanitize_email( (string) $request->get_param( 'email' ) ) );
	}

	private function email_argument(): array {
		return array(
			'required'          => true,
			'type'              => 'string',
			'sanitize_callback' => 'sanitize_email',
			'validate_callback' => static fn( $value ): bool => (bool) is_email( $value ),
		);
	}

	private function password_argument(): array {
		return array(
			'required'          => true,
			'type'              => 'string',
			'validate_callback' => static fn( $value ): bool => is_string( $value ) && strlen( $value ) >= 1 && strlen( $value ) <= 4096,
		);
	}

	private function social_provider_argument(): array {
		return array(
			'required'          => true,
			'type'              => 'string',
			'sanitize_callback' => 'sanitize_key',
			'validate_callback' => static fn( $value ): bool => in_array( sanitize_key( (string) $value ), array( 'google', 'facebook' ), true ),
		);
	}

	private function social_secret_argument(): array {
		return array(
			'required'          => true,
			'type'              => 'string',
			'validate_callback' => static fn( $value ): bool => is_string( $value ) && 1 === preg_match( '/^[A-Za-z0-9_-]{43,128}$/', $value ),
		);
	}

	private function require_https() {
		if ( function_exists( 'wp_is_using_https' ) && wp_is_using_https() ) {
			return true;
		}
		return new WP_Error(
			'mobishop_auth_https_required',
			__( 'Customer authentication requires HTTPS.', 'mobi2app-connector' ),
			array( 'status' => 503 )
		);
	}

	private function unauthorized_error(): WP_Error {
		return new WP_Error(
			'mobishop_auth_unauthorized',
			__( 'The customer session is missing or expired.', 'mobi2app-connector' ),
			array( 'status' => 401 )
		);
	}

	private function no_store_response( array $data, int $status = 200 ): WP_REST_Response {
		$response = new WP_REST_Response( $data, $status );
		$response->header( 'Cache-Control', 'no-store, no-cache, must-revalidate, max-age=0' );
		$response->header( 'Pragma', 'no-cache' );
		return $response;
	}
}
