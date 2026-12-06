<?php
/**
 * Managed Push device registry, delivery and analytics.
 *
 * Every application receives an isolated Firebase project during the MobiShop
 * build. Provider credentials stay on the platform and never enter WordPress.
 *
 * @package MobiShop
 */

defined( 'ABSPATH' ) || exit;

final class MobiShop_Push_Service {

	private const LEGACY_SETTINGS_OPTION = 'mobishop_push_provider_settings';
	private const DEVICES_OPTION  = 'mobishop_push_devices_v1';
	private const METRICS_OPTION  = 'mobishop_push_metrics_v1';
	private const AUTOMATION_LOG  = 'mobishop_push_automation_log_v1';
	private const PROJECT_CACHE   = 'mobishop_firebase_project_status_v1';
	private const CLIENT_CONFIG_CACHE = 'mobishop_firebase_client_config_v2_';

	public function register(): void {
		add_action( 'rest_api_init', array( $this, 'register_routes' ) );
		add_action( 'admin_init', array( $this, 'delete_legacy_credentials' ) );
		add_action( 'mobishop_trigger_push_automation', array( $this, 'trigger_automation' ), 10, 2 );
		add_action( 'mobishop_dispatch_automation_push', array( $this, 'dispatch_automation' ), 10, 2 );
		add_action( 'mobishop_scan_push_automations', array( $this, 'scan_automations' ) );
		add_action( 'user_register', array( $this, 'trigger_welcome' ) );
		add_action( 'transition_post_status', array( $this, 'trigger_new_product' ), 10, 3 );
		add_action( 'woocommerce_product_set_stock_status', array( $this, 'trigger_restock' ), 10, 3 );
		add_action( 'woocommerce_order_status_processing', array( $this, 'suppress_after_purchase' ) );
		add_action( 'woocommerce_order_status_completed', array( $this, 'suppress_after_purchase' ) );
		if ( ! wp_next_scheduled( 'mobishop_scan_push_automations' ) ) {
			wp_schedule_event( time() + 5 * MINUTE_IN_SECONDS, 'hourly', 'mobishop_scan_push_automations' );
		}
	}

	/** @return array<string,mixed> Public settings embedded in every exported application. */
	public static function client_configuration( string $platform = 'android' ): array {
		$status = self::connection_status();
		$firebase_options = ! empty( $status['connected'] ) ? self::firebase_client_options( $platform ) : array();
		return array(
			'enabled'              => ! empty( $status['license_active'] ),
			'mode'                 => 'managed',
			'applicationReference' => self::application_reference(),
			'provisionOnBuild'     => true,
			'serverConnected'      => ! empty( $status['license_active'] ),
			'clientReady'          => ! empty( $firebase_options ),
			'requiresNativeSetup'  => false,
			'firebaseOptions'      => $firebase_options,
			'configUrl'            => rest_url( 'mobishop/v1/push/config' ),
			'registrationUrl'      => rest_url( 'mobishop/v1/push/devices' ),
			'eventsUrl'            => rest_url( 'mobishop/v1/push/events' ),
			'openActionContract'   => 'destination + destination_id + action_url',
		);
	}

	/** @return array<string,string> Public Firebase values required by the mobile SDK. */
	private static function firebase_client_options( string $platform = 'android' ): array {
		if ( ! in_array( $platform, array( 'android', 'ios' ), true ) ) {
			return array();
		}
		$cache_key = self::CLIENT_CONFIG_CACHE . $platform;
		$cached = get_transient( $cache_key );
		if ( is_array( $cached ) ) {
			return $cached;
		}

		$contents = ( new MobiShop_License_Manager() )->firebase_config_file( $platform );
		if ( is_wp_error( $contents ) ) {
			return array();
		}
		if ( 'ios' === $platform ) {
			$options = self::ios_firebase_options( $contents );
		} else {
			$config = json_decode( $contents, true );
			$project = is_array( $config['project_info'] ?? null ) ? $config['project_info'] : array();
			$client = is_array( $config['client'][0] ?? null ) ? $config['client'][0] : array();
			$client_info = is_array( $client['client_info'] ?? null ) ? $client['client_info'] : array();
			$api_key = is_array( $client['api_key'][0] ?? null ) ? $client['api_key'][0] : array();
			$options = array_filter(
				array(
					'apiKey'            => sanitize_text_field( (string) ( $api_key['current_key'] ?? '' ) ),
					'appId'             => sanitize_text_field( (string) ( $client_info['mobilesdk_app_id'] ?? '' ) ),
					'messagingSenderId' => sanitize_text_field( (string) ( $project['project_number'] ?? '' ) ),
					'projectId'         => sanitize_text_field( (string) ( $project['project_id'] ?? '' ) ),
					'storageBucket'     => sanitize_text_field( (string) ( $project['storage_bucket'] ?? '' ) ),
				),
				static fn ( string $value ): bool => '' !== $value
			);
		}
		foreach ( array( 'apiKey', 'appId', 'messagingSenderId', 'projectId' ) as $required ) {
			if ( empty( $options[ $required ] ) ) {
				return array();
			}
		}
		if ( false === strpos( $options['appId'], ':' . $platform . ':' ) ) {
			return array();
		}

		set_transient( $cache_key, $options, 10 * MINUTE_IN_SECONDS );
		return $options;
	}

	/** Parse only public SDK values; never load a plist's external DTD or entities. */
	private static function ios_firebase_options( string $contents ): array {
		if ( ! function_exists( 'simplexml_load_string' ) || false !== stripos( $contents, '<!ENTITY' ) ) {
			return array();
		}
		$previous = libxml_use_internal_errors( true );
		try {
			$plist = simplexml_load_string( $contents, 'SimpleXMLElement', LIBXML_NONET );
			if ( false === $plist || 'plist' !== $plist->getName() || ! isset( $plist->dict ) ) {
				return array();
			}
			$names = array( 'API_KEY' => 'apiKey', 'GOOGLE_APP_ID' => 'appId', 'GCM_SENDER_ID' => 'messagingSenderId', 'PROJECT_ID' => 'projectId', 'STORAGE_BUCKET' => 'storageBucket', 'BUNDLE_ID' => 'iosBundleId' );
			$options = array();
			$key = '';
			foreach ( $plist->dict->children() as $node ) {
				if ( 'key' === $node->getName() ) {
					$key = (string) $node;
					continue;
				}
				if ( 'string' === $node->getName() && isset( $names[ $key ] ) ) {
					$options[ $names[ $key ] ] = sanitize_text_field( (string) $node );
				}
				$key = '';
			}
			return array_filter( $options );
		} finally {
			libxml_clear_errors();
			libxml_use_internal_errors( $previous );
		}
	}

	/** @return array<string,mixed> */
	public static function connection_status(): array {
		// Keep the existing response field for older apps, but a verified store
		// notification connection also enables Push independently of a build plan.
		$license_active = ( class_exists( 'MobiShop_Store_Notifications' ) && MobiShop_Store_Notifications::connection() )
			|| ( class_exists( 'MobiShop_License_Manager' ) && ( new MobiShop_License_Manager() )->is_active() );
		$project = $license_active ? self::project_status() : array();
		$project_state = sanitize_key( (string) ( $project['status'] ?? 'not_started' ) );
		$connected = $license_active && 'ready' === $project_state && ! empty( $project['messaging_ready'] );
		return array(
			'connected'      => $connected,
			'license_active' => $license_active,
			'mode'           => 'managed',
			'project_status' => $project_state,
			'project_id'     => sanitize_text_field( (string) ( $project['google_project_id'] ?? '' ) ),
			'android_ready'  => ! empty( $project['android']['config_ready'] ),
			'ios_ready'      => ! empty( $project['ios']['config_ready'] ),
			'messaging_ready'=> ! empty( $project['messaging_ready'] ),
			'error'          => is_array( $project['error'] ?? null ) ? $project['error'] : null,
			'label'          => $connected
				? __( 'Push ready', 'mobi2app-connector' )
				: ( ! $license_active
					? __( 'License required', 'mobi2app-connector' )
					: ( 'processing' === $project_state ? __( 'Firebase is being prepared', 'mobi2app-connector' ) : __( 'Firebase setup required', 'mobi2app-connector' ) ) ),
			'reason'         => $connected
				? __( 'Android, iOS and Cloud Messaging are connected to this application.', 'mobi2app-connector' )
				: ( $license_active
					? __( 'Prepare the private Firebase project once. Later builds and messages reuse the same isolated project.', 'mobi2app-connector' )
					: __( 'Activate the Mobi2App Connector for WooCommerce license, then build the application to enable Push.', 'mobi2app-connector' ) ),
			'devices'        => count( self::devices() ),
		);
	}

	/** @return array<string,mixed> */
	public static function project_status( bool $force = false ): array {
		if ( ! $force ) {
			$cached = get_transient( self::PROJECT_CACHE );
			if ( is_array( $cached ) ) {
				return $cached;
			}
		}
		$response = ( new MobiShop_License_Manager() )->firebase_service_request( 'project' );
		if ( is_wp_error( $response ) ) {
			$status = array(
				'status' => 'firebase_project_not_found' === $response->get_error_code() ? 'not_started' : 'unavailable',
				'error'  => array( 'code' => $response->get_error_code(), 'message' => $response->get_error_message() ),
			);
			set_transient( self::PROJECT_CACHE, $status, 30 );
			return $status;
		}
		$status = is_array( $response['firebase_project'] ?? null ) ? $response['firebase_project'] : array();
		set_transient( self::PROJECT_CACHE, $status, 60 );
		return $status;
	}

	/** @return array<string,mixed>|WP_Error */
	public static function provision_project() {
		$identity = ( new MobiShop_Setup_Wizard() )->identity();
		$slug = sanitize_title( (string) ( $identity['app_name'] ?? get_bloginfo( 'name' ) ) );
		$slug = '' !== $slug ? $slug : 'store';
		$package_key = preg_replace( '/[^a-z0-9_]/', '_', strtolower( $slug ) );
		$package_key = trim( (string) $package_key, '_' );
		$package_key = '' !== $package_key ? $package_key : 'store';
		$package_key = preg_match( '/^[a-z]/', $package_key ) ? $package_key : 'store_' . $package_key;
		$response = ( new MobiShop_License_Manager() )->firebase_service_request(
			'project',
			'POST',
			array(
				'app_name'        => sanitize_text_field( (string) ( $identity['app_name'] ?? get_bloginfo( 'name' ) ) ),
				'android_package' => 'app.mobishop.' . $package_key,
				'ios_bundle_id'   => 'app.mobishop.' . str_replace( '_', '', $package_key ),
			)
		);
		delete_transient( self::PROJECT_CACHE );
		delete_transient( self::CLIENT_CONFIG_CACHE . 'android' );
		delete_transient( self::CLIENT_CONFIG_CACHE . 'ios' );
		return $response;
	}

	/** @return array<string,mixed>|WP_Error */
	public static function validate_connection() {
		return ( new MobiShop_License_Manager() )->firebase_service_request(
			'messages',
			'POST',
			array(
				'target_type'  => 'topic',
				'target'       => 'mobishop-connection-check',
				'title'        => 'MobiShop Push test',
				'body'         => 'Firebase connection validation',
				'data'         => array( 'source' => 'mobishop', 'type' => 'connection_check' ),
				'validate_only' => true,
			)
		);
	}

	/** Removes credentials saved by plugin versions that exposed provider setup. */
	public function delete_legacy_credentials(): void {
		if ( false !== get_option( self::LEGACY_SETTINGS_OPTION, false ) ) {
			delete_option( self::LEGACY_SETTINGS_OPTION );
		}
	}

	public function register_routes(): void {
		register_rest_route(
			'mobishop/v1',
			'/push/config',
			array(
				'methods'             => WP_REST_Server::READABLE,
				'callback'            => array( $this, 'public_configuration' ),
				'args'                => array( 'platform' => array( 'type' => 'string', 'enum' => array( 'android', 'ios' ), 'default' => 'android' ) ),
				'permission_callback' => '__return_true',
			)
		);
		register_rest_route(
			'mobishop/v1',
			'/push/devices',
			array(
				'methods'             => WP_REST_Server::CREATABLE,
				'callback'            => array( $this, 'register_device' ),
				'permission_callback' => '__return_true',
			)
		);
		register_rest_route(
			'mobishop/v1',
			'/push/events',
			array(
				'methods'             => WP_REST_Server::CREATABLE,
				'callback'            => array( $this, 'record_event' ),
				'permission_callback' => '__return_true',
			)
		);
	}

	public function public_configuration( WP_REST_Request $request ): WP_REST_Response {
		return rest_ensure_response( self::client_configuration( (string) ( $request->get_param( 'platform' ) ?? 'android' ) ) );
	}

	public function register_device( WP_REST_Request $request ) {
		if ( null !== $request->get_param( 'binding_version' ) ) {
			return $this->register_binding( $request );
		}
		$token = trim( sanitize_text_field( (string) $request->get_param( 'token' ) ) );
		if ( strlen( $token ) < 16 || strlen( $token ) > 4096 ) {
			return new WP_Error( 'mobishop_push_token_invalid', __( 'A valid device token is required.', 'mobi2app-connector' ), array( 'status' => 400 ) );
		}
		$platform = sanitize_key( (string) $request->get_param( 'platform' ) );
		$platform = in_array( $platform, array( 'android', 'ios', 'web' ), true ) ? $platform : 'android';
		$key = hash( 'sha256', $token );
		$client_id = sanitize_text_field( (string) $request->get_param( 'client_id' ) );
		// Old clients never provided verified native-session ownership.
		$user_id = 0;
		try {
		$devices = self::mutate_customer_option( self::DEVICES_OPTION, static function ( array $devices ) use ( $token, $key, $platform, $client_id, $request, $user_id ): array {
		if ( ! self::retain_customer( $user_id ) ) throw new RuntimeException( 'Customer unavailable' );
		if ( ! empty( $devices[ $key ]['installation_id'] ) ) throw new RuntimeException( 'Protected registration' );
		// Keep historical registrations, but target only the latest token per installation.
		foreach ( $devices as $old_key => &$old_device ) {
			if ( empty( $old_device['installation_id'] ) && '' !== $client_id && $old_key !== $key && $client_id === ( $old_device['client_id'] ?? '' ) && $platform === ( $old_device['platform'] ?? '' ) ) {
				$old_device['enabled'] = false;
				$old_device['disabled_reason'] = 'token_rotated';
			}
		}
		unset( $old_device );
		$devices[ $key ] = array(
			'token'       => $token,
			'platform'    => $platform,
			'user_id'     => $user_id,
			'client_id'   => $client_id,
			'locale'      => sanitize_key( (string) $request->get_param( 'locale' ) ),
			'enabled'     => true,
			'test'        => rest_sanitize_boolean( $request->get_param( 'test' ) ),
			'updated_at'  => time(),
		);
		// Never evict revision tombstones or protected registrations via the legacy API.
		$protected = array_filter( $devices, static fn( $row ) => ! empty( $row['installation_id'] ) );
		$legacy = array_filter( $devices, static fn( $row ) => empty( $row['installation_id'] ) );
		return $protected + array_slice( $legacy, -5000, null, true );
		} );
		} catch ( Throwable $error ) { return new WP_Error( 'mobishop_push_registration_unavailable', 'Device registration is temporarily unavailable.', array( 'status' => 503 ) ); }
		update_option( 'mobishop_push_registered_devices', count( $devices ), false );
		return rest_ensure_response( array( 'registered' => true, 'device_id' => $key ) );
	}

	/** Bind only a verified session; the installation proof can only manage this device. */
	private function register_binding( WP_REST_Request $request ) {
		$id = (string) $request->get_param( 'installation_id' );
		$proof = (string) $request->get_param( 'installation_proof' );
		$revision = filter_var( $request->get_param( 'revision' ), FILTER_VALIDATE_INT );
		$operation = (string) $request->get_param( 'operation' );
		$token = trim( (string) $request->get_param( 'token' ) );
		$platform = (string) $request->get_param( 'platform' );
		$client = (string) $request->get_param( 'client_id' );
		if ( 2 !== (int) $request->get_param( 'binding_version' ) || ! preg_match( '/^[a-f0-9]{32}$/', $id ) || ! preg_match( '/^[a-f0-9]{64}$/', $proof ) || false === $revision || $revision < 1 || $revision > 9007199254740991 || ! in_array( $operation, array( 'register', 'detach' ), true ) || ! in_array( $platform, array( 'android', 'ios' ), true ) || ( 'register' === $operation && ( strlen( $token ) < 16 || strlen( $token ) > 4096 || ! preg_match( '/^[a-zA-Z0-9_-]{8,160}$/', $client ) ) ) ) {
			return new WP_Error( 'mobishop_push_binding_invalid', 'Invalid device binding.', array( 'status' => 400 ) );
		}
		$context = array( 'user_id' => 0, 'session_hash' => '', 'session_scope' => '', 'expires' => 0 );
		$credential = trim( (string) $request->get_header( 'X-MobiShop-Session' ) );
		$has_credential = '' !== $credential || '' !== trim( (string) $request->get_header( 'Authorization' ) );
		if ( $has_credential ) {
			if ( ! class_exists( 'MobiShop_Customer_Auth_Endpoint' ) ) return new WP_Error( 'mobishop_push_auth_unavailable', 'Authentication unavailable.', array( 'status' => 503 ) );
			$context = ( new MobiShop_Customer_Auth_Endpoint() )->session_context_from_request( $request );
			if ( is_wp_error( $context ) ) return $context;
		}
		if ( 'detach' === $operation && $has_credential ) return new WP_Error( 'mobishop_push_binding_invalid', 'Detach uses installation proof only.', array( 'status' => 400 ) );
		$apply = static function () use ( $request, $id, $proof, $revision, $operation, $token, $platform, $client, $context ) {
			$result = null;
			try {
				self::mutate_customer_option( self::DEVICES_OPTION, static function ( array $rows ) use ( $request, $id, $proof, $revision, $operation, $token, $platform, $client, $context, &$result ): array {
					$meta_key = 'binding_' . $id;
					$meta = $rows[ $meta_key ] ?? null;
					$proof_hash = hash( 'sha256', $proof );
					$device_key = 'register' === $operation ? hash( 'sha256', $token ) : '';
					$request_hash = hash( 'sha256', wp_json_encode( array( $operation, $device_key, $client, $platform, $context['session_hash'], (string) $request->get_param( 'locale' ), rest_sanitize_boolean( $request->get_param( 'test' ) ) ) ) );
					if ( is_array( $meta ) && ! hash_equals( (string) $meta['proof_hash'], $proof_hash ) ) {
						$result = new WP_Error( 'mobishop_push_proof_invalid', 'Device proof does not match.', array( 'status' => 403 ) ); return $rows;
					}
					if ( is_array( $meta ) && ( $revision < (int) $meta['revision'] || ( $revision === (int) $meta['revision'] && ! hash_equals( (string) $meta['request_hash'], $request_hash ) ) ) ) {
						$result = new WP_Error( 'mobishop_push_revision_stale', 'A newer device operation exists.', array( 'status' => 409 ) ); return $rows;
					}
					if ( ! is_array( $meta ) && count( array_filter( array_keys( $rows ), static fn( $key ) => 0 === strpos( (string) $key, 'binding_' ) ) ) >= 5000 ) throw new RuntimeException( 'Registry capacity reached' );
					// Bound storage without dropping a proof or revision that rejects delayed requests.
					if ( '' !== $device_key && ! isset( $rows[ $device_key ] ) && count( array_filter( $rows, static fn( $row ) => ! empty( $row['token'] ) ) ) >= 5000 ) throw new RuntimeException( 'Registry capacity reached' );
					if ( '' !== $device_key && ! empty( $rows[ $device_key ]['installation_id'] ) && $rows[ $device_key ]['installation_id'] !== $id ) {
						$result = new WP_Error( 'mobishop_push_token_owned', 'Token already belongs to an installation.', array( 'status' => 409 ) ); return $rows;
					}
					if ( is_array( $meta ) && $revision === (int) $meta['revision'] ) {
						$result = array( 'registered' => 'register' === $operation, 'binding_version' => 2, 'revision' => $revision, 'session_scope' => $context['session_scope'] ); return $rows;
					}
					foreach ( $rows as &$row ) {
						if ( ( $row['installation_id'] ?? '' ) === $id && ! empty( $row['token'] ) ) { $row['enabled'] = false; $row['disabled_reason'] = 'binding_replaced'; }
					}
					unset( $row );
					// user_id stays zero on the tombstone: deleting a customer cannot erase operation ordering.
					$rows[ $meta_key ] = array( 'installation_id' => $id, 'proof_hash' => $proof_hash, 'revision' => $revision, 'request_hash' => $request_hash, 'device_key' => $device_key, 'enabled' => false, 'user_id' => 0 );
					if ( '' !== $device_key ) {
						$rows[ $device_key ] = array( 'token' => $token, 'platform' => $platform, 'client_id' => $client, 'user_id' => $context['user_id'], 'session_hash' => $context['session_hash'], 'session_scope' => $context['session_scope'], 'session_expires' => $context['expires'], 'installation_id' => $id, 'binding_revision' => $revision, 'locale' => sanitize_key( (string) $request->get_param( 'locale' ) ), 'test' => rest_sanitize_boolean( $request->get_param( 'test' ) ), 'enabled' => true, 'updated_at' => time() );
					}
					$result = array( 'registered' => 'register' === $operation, 'binding_version' => 2, 'revision' => $revision, 'session_scope' => $context['session_scope'] );
					return $rows;
				} );
			} catch ( Throwable $error ) { return new WP_Error( 'mobishop_push_registration_unavailable', 'Device registration is temporarily unavailable.', array( 'status' => 503 ) ); }
			return is_wp_error( $result ) ? $result : rest_ensure_response( $result );
		};
		return $context['user_id'] > 0 ? ( new MobiShop_Customer_Auth_Endpoint() )->with_live_push_session( $context, $apply ) : $apply();
	}

	/** Called after auth revocation; a late A logout must never detach B. */
	public static function unbind_session( int $user_id, string $session_hash, callable $after ) {
		try {
			self::mutate_customer_option( self::DEVICES_OPTION, static function ( array $rows ) use ( $user_id, $session_hash ): array {
				foreach ( $rows as &$row ) {
					if ( $user_id === (int) ( $row['user_id'] ?? 0 ) && hash_equals( $session_hash, (string) ( $row['session_hash'] ?? '' ) ) ) { $row['enabled'] = false; $row['disabled_reason'] = 'session_revoked'; }
				}
				unset( $row ); return $rows;
			} );
			return $after();
		} catch ( Throwable $error ) { return new WP_Error( 'mobishop_push_unbind_unavailable', 'Device cleanup is temporarily unavailable.', array( 'status' => 503 ) ); }
	}

	private static function eligible_device( array $device ): bool {
		if ( empty( $device['enabled'] ) || empty( $device['token'] ) ) return false;
		$check = static function () use ( $device ): bool {
			$valid = false;
			try {
				self::mutate_customer_option( self::DEVICES_OPTION, static function ( array $rows ) use ( $device, &$valid ): array {
					$current = $rows[ hash( 'sha256', $device['token'] ) ] ?? null;
					$valid = is_array( $current ) && ! empty( $current['enabled'] ) && $current === $device;
					return $rows;
				} );
			} catch ( Throwable $error ) { return false; }
			return $valid;
		};
		if ( empty( $device['installation_id'] ) || (int) ( $device['user_id'] ?? 0 ) <= 0 ) return $check();
		if ( ! class_exists( 'MobiShop_Customer_Auth_Endpoint' ) ) return false;
		return true === ( new MobiShop_Customer_Auth_Endpoint() )->with_live_push_session( $device, $check );
	}

	public function record_event( WP_REST_Request $request ) {
		return MobiShop_Push_Analytics::record( $request );
	}

	/** @return array<string,mixed> */
	public static function dispatch( array $payload ): array {
		$status = self::connection_status();
		$payload['sent_at'] = time();
		if ( ! $status['connected'] ) {
			$payload['status'] = empty( $status['license_active'] ) ? 'license_required' : 'build_required';
			$payload['delivery'] = array( 'mode' => 'managed', 'sent' => 0, 'failed' => 0, 'errors' => array( (string) $status['reason'] ) );
			return $payload;
		}
		$devices = array_values( array_filter( self::devices(), static fn( $device ) => self::eligible_device( $device ) ) );
		$target_user_id = absint( $payload['target_user_id'] ?? 0 );
		$target_client_id = sanitize_text_field( (string) ( $payload['target_client_id'] ?? '' ) );
		if ( $target_user_id > 0 ) {
			$devices = array_values( array_filter( $devices, static fn( $device ) => ! empty( $device['installation_id'] ) && $target_user_id === absint( $device['user_id'] ?? 0 ) ) );
		} elseif ( '' !== $target_client_id ) {
			$devices = array_values( array_filter( $devices, static fn( $device ) => $target_client_id === (string) ( $device['client_id'] ?? '' ) ) );
		}
		$devices = self::audience_devices( $devices, $payload );
		if ( empty( $devices ) ) {
			$payload['status'] = 'no_devices';
			$payload['delivery'] = array( 'mode' => 'managed', 'sent' => 0, 'failed' => 0, 'errors' => array() );
			return $payload;
		}
		if ( class_exists( 'MobiShop_Push_Analytics' ) ) {
			try { MobiShop_Push_Analytics::begin( $payload, $devices ); } catch ( Throwable $error ) { /* Reporting is optional. */ }
		}
		$result = self::dispatch_managed( $payload, $devices );
		$payload['delivery'] = $result;
		$payload['status'] = $result['sent'] > 0 ? 'sent' : 'failed';
		if ( class_exists( 'MobiShop_Push_Analytics' ) ) {
			try { MobiShop_Push_Analytics::finish( $payload ); } catch ( Throwable $error ) { /* Preserve delivery outcome. */ }
		}
		$metrics = get_option( self::METRICS_OPTION, array() );
		$metrics = is_array( $metrics ) ? $metrics : array();
		$metrics[ (string) ( $payload['id'] ?? wp_generate_uuid4() ) ] = array(
			'sent'       => absint( $result['sent'] ),
			'delivered'  => 0,
			'opened'     => 0,
			'converted'  => 0,
			'updated_at' => time(),
		);
		update_option( self::METRICS_OPTION, array_slice( $metrics, -1000, null, true ), false );
		return $payload;
	}

	/** Apply audience rules after any explicit user/client target has been narrowed. */
	private static function audience_devices( array $devices, array $payload ): array {
		$audience = (string) ( $payload['audience'] ?? 'all' );
		if ( ! in_array( $audience, array( 'all', 'customers', 'guests', 'segment', 'test' ), true ) ) {
			return array();
		}
		$segment = is_array( $payload['segment'] ?? null ) ? $payload['segment'] : array();
		$customer_metrics = array();
		return array_values( array_filter( $devices, static function ( $device ) use ( $audience, $segment, &$customer_metrics ): bool {
			if ( ! is_array( $device ) || empty( $device['enabled'] ) ) return false;
			$user_id = ! empty( $device['installation_id'] ) ? absint( $device['user_id'] ?? 0 ) : 0;
			if ( 'customers' === $audience ) return $user_id > 0;
			if ( 'guests' === $audience ) return 0 === $user_id;
			if ( 'test' === $audience ) return ! empty( $device['test'] );
			if ( 'all' === $audience ) return true;
			$min_orders = max( 0, (int) ( $segment['min_orders'] ?? 0 ) );
			$min_spent = max( 0.0, (float) ( $segment['min_spent'] ?? 0 ) );
			$inactive_days = max( 0, (int) ( $segment['inactive_days'] ?? 0 ) );
			if ( $min_orders > 0 || $min_spent > 0 ) {
				if ( 0 === $user_id || ! function_exists( 'wc_get_customer_order_count' ) || ! function_exists( 'wc_get_customer_total_spent' ) ) return false;
				if ( ! isset( $customer_metrics[ $user_id ] ) ) {
					$customer_metrics[ $user_id ] = array( (int) wc_get_customer_order_count( $user_id ), (float) wc_get_customer_total_spent( $user_id ) );
				}
				if ( $customer_metrics[ $user_id ][0] < $min_orders || $customer_metrics[ $user_id ][1] < $min_spent ) return false;
			}
			if ( $inactive_days > 0 ) {
				// The most recent known app activity/registration or purchase wins.
				$last_activity = max( absint( $device['last_seen_at'] ?? 0 ), absint( $device['updated_at'] ?? 0 ) );
				if ( $user_id > 0 && function_exists( 'wc_get_customer_last_order' ) ) {
					$order = wc_get_customer_last_order( $user_id );
					$date = $order && method_exists( $order, 'get_date_created' ) ? $order->get_date_created() : null;
					if ( $date && method_exists( $date, 'getTimestamp' ) ) $last_activity = max( $last_activity, $date->getTimestamp() );
				}
				if ( 0 === $last_activity || time() - $last_activity < $inactive_days * DAY_IN_SECONDS ) return false;
			}
			return true;
		} ) );
	}


	/**
	 * Schedules a reviewed automation for a concrete store event.
	 *
	 * App and store integrations can emit:
	 * do_action( 'mobishop_trigger_push_automation', $trigger, $context ).
	 *
	 * @param array<string,mixed> $context Target user/client and destination context.
	 */
	public function trigger_automation( string $trigger, array $context = array() ): void {
		$trigger = sanitize_key( $trigger );
		$automations = get_option( 'mobishop_push_automations', array() );
		$payload = is_array( $automations ) && is_array( $automations[ $trigger ] ?? null )
			? $automations[ $trigger ]
			: null;
		if ( ! is_array( $payload ) || empty( $payload['automation']['enabled'] ) ) {
			return;
		}
		$target_key = absint( $context['target_user_id'] ?? 0 ) > 0
			? 'user:' . absint( $context['target_user_id'] )
			: 'client:' . sanitize_key( (string) ( $context['target_client_id'] ?? 'anonymous' ) );
		try { self::mutate_customer_option( self::AUTOMATION_LOG, function ( array $log ) use ( $trigger, $target_key, $payload, $context ): array {
		if ( ! self::retain_customer( (int) ( $context['target_user_id'] ?? 0 ) ) ) return $log;
		$log_key = $trigger . ':' . $target_key;
		$entry = is_array( $log[ $log_key ] ?? null ) ? $log[ $log_key ] : array( 'count' => 0, 'last' => 0 );
		$cooldown = max( 1, absint( $payload['automation']['cooldown_hours'] ?? 24 ) ) * HOUR_IN_SECONDS;
		$max_sends = max( 1, absint( $payload['automation']['max_sends'] ?? 3 ) );
		if ( absint( $entry['count'] ?? 0 ) >= $max_sends || time() - absint( $entry['last'] ?? 0 ) < $cooldown ) {
			return $log;
		}
		$delay = min( 43200, absint( $payload['automation']['delay_minutes'] ?? 30 ) ) * MINUTE_IN_SECONDS;
		$when = $this->next_allowed_time( time() + $delay, (array) $payload['automation'] );
		$payload = array_merge( $payload, array_intersect_key( $context, array_flip( array( 'target_user_id', 'target_client_id', 'destination_id', 'action_url', 'coupon' ) ) ) );
		$payload['id'] = wp_generate_uuid4();
		$payload['automation_triggered_at'] = time();
		$payload['status'] = 'automation_scheduled';
		wp_schedule_single_event( $when, 'mobishop_dispatch_automation_push', array( $payload, $log_key ) );
		$entry['count'] = absint( $entry['count'] ?? 0 ) + 1;
		$entry['last'] = time();
		$log[ $log_key ] = $entry;
		return array_slice( $log, -5000, null, true );
		} ); } catch ( Throwable $error ) { return; }
	}

	/** @param array<string,mixed> $payload */
	public function dispatch_automation( array $payload, string $log_key = '' ): void {
		unset( $log_key );
		$user_id = absint( $payload['target_user_id'] ?? 0 );
		if ( ! self::retain_customer( $user_id ) ) return;
		if ( $user_id > 0 && ! empty( $payload['automation']['stop_on_purchase'] ) ) {
			$last_purchase = absint( get_user_meta( $user_id, '_mobishop_last_purchase_at', true ) );
			if ( $last_purchase >= absint( $payload['automation_triggered_at'] ?? 0 ) ) {
				return;
			}
		}
		$payload = self::dispatch( $payload );
		self::append_history( $payload );
	}

	public function trigger_welcome( int $user_id ): void {
		$this->trigger_automation( 'welcome', array( 'target_user_id' => $user_id ) );
	}

	/** Finds newly abandoned carts and feeds them into the guarded automation. */
	public function scan_automations(): void {
		$automations = get_option( 'mobishop_push_automations', array() );
		if ( ! is_array( $automations ) || empty( $automations['abandoned_cart']['automation']['enabled'] ) ) {
			return;
		}
		$carts = MobiShop_Analytics::abandoned_carts(
			time() - 30 * DAY_IN_SECONDS,
			time(),
			'all',
			250
		);
		foreach ( $carts as $cart ) {
			$user_id = absint( $cart['user_id'] ?? 0 );
			$client_id = sanitize_text_field( (string) ( $cart['client_id'] ?? '' ) );
			if ( $user_id <= 0 && '' === $client_id ) {
				continue;
			}
			$this->trigger_automation(
				'abandoned_cart',
				array(
					'target_user_id'   => $user_id,
					'target_client_id' => $client_id,
					'destination_id'   => absint( $cart['id'] ?? 0 ),
					'action_url'       => function_exists( 'wc_get_cart_url' ) ? wc_get_cart_url() : home_url( '/' ),
				)
			);
		}
	}

	public function trigger_new_product( string $new_status, string $old_status, WP_Post $post ): void {
		if ( 'product' === $post->post_type && 'publish' === $new_status && 'publish' !== $old_status ) {
			$this->trigger_automation( 'new_product', array( 'destination_id' => $post->ID ) );
		}
	}

	public function trigger_restock( int $product_id, string $stock_status, $product = null ): void {
		unset( $product );
		if ( 'instock' === $stock_status ) {
			$this->trigger_automation( 'restock', array( 'destination_id' => $product_id ) );
		}
	}

	public function suppress_after_purchase( int $order_id ): void {
		$order = function_exists( 'wc_get_order' ) ? wc_get_order( $order_id ) : null;
		if ( $order instanceof WC_Order && $order->get_user_id() > 0 ) {
			update_user_meta( $order->get_user_id(), '_mobishop_last_purchase_at', time() );
		}
	}

	/** @param array<string,mixed> $automation */
	private function next_allowed_time( int $timestamp, array $automation ): int {
		$from = preg_match( '/^\d{2}:\d{2}$/', (string) ( $automation['allowed_from'] ?? '' ) ) ? (string) $automation['allowed_from'] : '00:00';
		$to = preg_match( '/^\d{2}:\d{2}$/', (string) ( $automation['allowed_to'] ?? '' ) ) ? (string) $automation['allowed_to'] : '23:59';
		$current = wp_date( 'H:i', $timestamp );
		if ( $current < $from ) {
			return (int) strtotime( wp_date( 'Y-m-d', $timestamp ) . ' ' . $from . ' ' . wp_timezone_string() );
		}
		if ( $current > $to ) {
			return (int) strtotime( '+1 day ' . $from, $timestamp );
		}
		return $timestamp;
	}

	/** @return array<string,mixed> */
	public static function aggregate_metrics(): array {
		$metrics = get_option( self::METRICS_OPTION, array() );
		$totals = array( 'sent' => 0, 'delivered' => 0, 'opened' => 0, 'converted' => 0 );
		foreach ( is_array( $metrics ) ? $metrics : array() as $row ) {
			foreach ( array_keys( $totals ) as $key ) {
				$totals[ $key ] += absint( $row[ $key ] ?? 0 );
			}
		}
		return $totals;
	}

	/** @return array<string,array<string,mixed>> */
	private static function devices(): array {
		$devices = get_option( self::DEVICES_OPTION, array() );
		return is_array( $devices ) ? array_filter( $devices, static fn( $row ) => is_array( $row ) && ! empty( $row['token'] ) ) : array();
	}

	/** Current installs serialize writers and self-deletion; older standalone integrations retain their API. */
	public static function mutate_customer_option( string $key, callable $mutate ): array {
		if ( class_exists( 'MobiShop_Customer_Account_Deletion' ) ) return MobiShop_Customer_Account_Deletion::mutate_option( $key, $mutate );
		$current = get_option( $key, array() );
		$next = $mutate( is_array( $current ) ? $current : array() );
		update_option( $key, $next, false );
		return $next;
	}
	private static function retain_customer( int $id ): bool {
		return ! class_exists( 'MobiShop_Customer_Account_Deletion' ) || MobiShop_Customer_Account_Deletion::can_retain_user( $id );
	}
	public static function append_history( array $payload ): bool {
		try {
			self::mutate_customer_option( 'mobishop_push_history', static function ( array $history ) use ( $payload ): array {
				if ( ! self::retain_customer( (int) ( $payload['target_user_id'] ?? 0 ) ) ) return $history;
				array_unshift( $history, $payload );
				return array_slice( $history, 0, 100 );
			} );
			return true;
		} catch ( Throwable $error ) { return false; }
	}

	/** Soft-disable only the token Firebase explicitly rejected, preserving history. */
	public static function retire_expired_token( string $token ): void {
		if ( '' === $token ) return;
		$key = hash( 'sha256', $token );
		try { self::mutate_customer_option( self::DEVICES_OPTION, static function ( array $devices ) use ( $key, $token ): array {
			if ( ! isset( $devices[$key] ) || ( $devices[$key]['token'] ?? '' ) !== $token ) return $devices;
			$devices[$key]['enabled'] = false;
			$devices[$key]['disabled_reason'] = 'token_unregistered';
			$devices[$key]['disabled_at'] = time();
			return $devices;
		} ); } catch ( Throwable $error ) { return; }

	}

	/** @return array<string,mixed> */
	private static function dispatch_managed( array $payload, array $devices ): array {
		$sent = 0;
		$errors = array();
		$targets = array_slice( $devices, 0, 500 );
		foreach ( $targets as $device ) {
			// Recheck immediately before handoff; provider-accepted notifications cannot be recalled.
			if ( ! self::eligible_device( $device ) ) continue;
			$response = ( new MobiShop_License_Manager() )->firebase_service_request(
				'messages',
				'POST',
				array_merge( array(
					'target_type' => 'token',
					'target'      => (string) ( $device['token'] ?? '' ),
					'title'       => (string) ( $payload['title'] ?? '' ),
					'body'        => (string) ( $payload['message'] ?? '' ),
					'image_url'   => (string) ( $payload['image_url'] ?? '' ),
					'data'        => array_map( 'strval', self::action_data( $payload ) + array( 'session_scope' => (string) ( $device['session_scope'] ?? '' ) ) ),
				), self::delivery_options( $payload ) )
			);
			if ( is_wp_error( $response ) ) {
				if ( 'push_token_unregistered' === $response->get_error_code() ) {
					self::retire_expired_token( (string) ( $device['token'] ?? '' ) );
				}
				if ( count( $errors ) < 5 ) {
					$errors[] = $response->get_error_message();
				}
			} else {
				++$sent;
			}
		}
		return array(
			'mode'      => 'managed',
			'sent'      => $sent,
			'failed'    => count( $targets ) - $sent,
			'errors'    => $errors,
		);
	}

	/** Carry builder platform controls into the existing licensed FCM transport. */
	private static function delivery_options( array $payload ): array {
		$options = array();
		if ( array_key_exists( 'priority', $payload ) ) $options['priority'] = 'high' === $payload['priority'] ? 'high' : 'normal';
		if ( array_key_exists( 'sound', $payload ) ) $options['sound'] = (bool) $payload['sound'];
		if ( array_key_exists( 'badge', $payload ) ) $options['badge'] = min( 2147483647, absint( $payload['badge'] ) );
		if ( array_key_exists( 'expiry_hours', $payload ) ) $options['expiry_hours'] = max( 1, min( 168, absint( $payload['expiry_hours'] ) ) );
		return $options;
	}

	/** @return array<string,string|int> */
	private static function action_data( array $payload ): array {
		return array(
			'notification_id' => (string) ( $payload['id'] ?? '' ),
			'destination'     => (string) ( $payload['destination'] ?? 'home' ),
			'destination_id'  => (string) ( $payload['destination_id'] ?? '' ),
			'action_url'      => (string) ( $payload['action_url'] ?? '' ),
			'coupon'          => (string) ( $payload['coupon'] ?? '' ),
			'cta_label'       => (string) ( $payload['cta_label'] ?? '' ),
			'action_style'    => (string) ( $payload['action_style'] ?? 'link' ),
		);
	}

	private static function application_reference(): string {
		return 'app_' . substr( hash( 'sha256', strtolower( untrailingslashit( home_url( '/' ) ) ) ), 0, 32 );
	}
}
