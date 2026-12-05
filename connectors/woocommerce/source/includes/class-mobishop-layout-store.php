<?php
/**
 * Mobile Home Builder layout storage.
 *
 * @package MobiShop
 */

defined( 'ABSPATH' ) || exit;

if ( class_exists( 'MobiShop_Layout_Store', false ) ) {
	return;
}

final class MobiShop_Layout_Store {

	private const OPTION_NAME = 'mobishop_home_layout_v5';

	private const LEGACY_OPTION_NAME = 'mobishop_home_layout_v4';

	private const EXCLUSIONS_OPTION = 'mobishop_home_layout_exclusions_v2';

	/**
	 * Maps block types to their Library option names.
	 *
	 * @var array<string, string>
	 */
	private const LIBRARY_OPTIONS = array(
		'app_header'      => 'mobishop_app_headers',
		'hero_slider'     => 'mobishop_hero_sliders',
		'image_banner'    => 'mobishop_image_banners',
		'product_carousel'=> 'mobishop_product_carousels',
		'brand_carousel'  => 'mobishop_brand_carousels',
		'category_grid'   => 'mobishop_category_grids',
		'product_grid'    => 'mobishop_product_grids',
		'section_header'  => 'mobishop_section_headers',
		'promo_strip'     => 'mobishop_promo_strips',
		'coupon_banner'   => 'mobishop_coupon_banners',
		'countdown'       => 'mobishop_countdowns',
		'video_banner'    => 'mobishop_video_banners',
		'text_block'      => 'mobishop_text_blocks',
		'divider'         => 'mobishop_dividers',
		'spacer'          => 'mobishop_spacers',
		'quick_links'     => 'mobishop_quick_links',
		'banner_grid'     => 'mobishop_banner_grids',
	);

	/**
	 * Returns the synchronized Home Layout.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	public function get_layout(): array {
		$saved_layout = get_option(
			self::OPTION_NAME,
			null
		);

		if ( ! is_array( $saved_layout ) ) {
			$legacy = get_option( self::LEGACY_OPTION_NAME, array() );
			$layout = is_array( $legacy )
				? $this->hydrate_layout( $this->normalize_layout( $legacy ) )
				: array();

			$layout = $this->reorder_layout( $layout );

			$this->save_layout_references( $layout );

			return $layout;
		}

		$normalized_layout = $this->normalize_layout(
			$saved_layout
		);

		$layout = $normalized_layout;

		$layout = $this->reorder_layout(
			$layout
		);

		if (
			count( $saved_layout ) !== count( $normalized_layout )
			||
			$this->layout_requires_repair( $saved_layout )
			||
			$this->get_reference_keys( $normalized_layout )
			!== $this->get_reference_keys( $layout )
		) {
			$this->save_layout_references( $layout );
		}

		return $layout;
	}

	/**
	 * Returns the runtime layout without mutating WordPress options.
	 *
	 * Public REST requests must never perform reconciliation writes. Admin and
	 * activation flows use get_layout(), while API rendering uses this method.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	public function get_runtime_layout(): array {
		$saved_layout = get_option(
			self::OPTION_NAME,
			null
		);

		if ( ! is_array( $saved_layout ) ) {
			$legacy = get_option( self::LEGACY_OPTION_NAME, array() );
			return is_array( $legacy )
				? $this->reorder_layout( $this->hydrate_layout( $this->normalize_layout( $legacy ) ) )
				: array();
		}

		$layout = $this->normalize_layout( $saved_layout );
		foreach ( $layout as &$saved_block ) {
			if ( 'category_grid' !== ( $saved_block['type'] ?? '' ) ) { continue; }
			$current_background = strtoupper( (string) ( $saved_block['settings']['block_background'] ?? '' ) );
			if ( '' === $current_background || in_array( $current_background, array( '#F4F5F5', '#F5F6F7', '#F6F7F8', '#F7F7F7' ), true ) ) {
				$saved_block['settings']['block_background'] = '#FFFFFF';
			}
			$saved_block['settings']['margin_top'] = (int) ( $saved_block['settings']['margin_top'] ?? 0 );
			$saved_block['settings']['margin_bottom'] = (int) ( $saved_block['settings']['margin_bottom'] ?? 0 );
		}
		unset( $saved_block );

		return $this->reorder_layout( $layout );
	}

	/**
	 * Saves and synchronizes the submitted Home Layout.
	 *
	 * @param array<int|string, mixed> $submitted_layout Submitted blocks.
	 *
	 * @return bool
	 */
	public function save_layout(
		array $submitted_layout
	): bool {
		$old_layout = $this->get_saved_layout();

		$new_layout = $this->normalize_layout(
			$submitted_layout
		);

		$new_layout = $this->reorder_layout(
			$new_layout
		);

		$this->update_excluded_references(
			$old_layout,
			$new_layout
		);

		$this->sync_layout_with_libraries(
			$new_layout
		);

		return $this->save_layout_references(
			$new_layout
		);
	}

	/**
	 * Decodes the flat JSON payload posted by Home Builder.
	 *
	 * A flat payload is intentionally used because some hosting security layers
	 * strip deeply nested blocks[...] form fields before WordPress receives them.
	 *
	 * @param mixed  $payload  Raw request payload.
	 * @param string $encoding Payload encoding.
	 *
	 * @return array<int|string,mixed>
	 */
	public static function decode_submission( $payload, string $encoding = '' ): array {
		if ( ! is_string( $payload ) || '' === trim( $payload ) ) {
			return array();
		}

		if ( 'base64' === $encoding ) {
			$decoded_payload = base64_decode( $payload, true );
			if ( false === $decoded_payload ) {
				return array();
			}
			$payload = $decoded_payload;
		}

		$decoded = json_decode( $payload, true );

		return is_array( $decoded ) ? $decoded : array();
	}

	/**
	 * Returns default Home Page blocks.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	public function get_default_layout(): array {
		$layout = $this->create_default_layout();

		$this->sync_layout_with_libraries(
			$layout
		);

		return $layout;
	}

	/** PatPat-inspired MobiShop content order used by fresh stores and the preset action. */
	public function get_mobishop_patpat_layout(): array {
		$types = array( 'image_banner', 'category_grid', 'promo_strip', 'countdown', 'product_carousel', 'banner_grid', 'product_carousel', 'brand_carousel', 'product_grid' );
		$names = array( 'MobiShop Main Offer', 'Shop by Category', 'MobiShop Benefits', 'Flash Sale', 'New Arrivals', 'Seasonal Collections', 'Best Sellers', 'Our Brands', 'More for Kids' );
		$existing = $this->get_layout();
		$pool = array();
		foreach ( $existing as $saved_block ) {
			if ( isset( $saved_block['type'] ) ) { $pool[ $saved_block['type'] ][] = $saved_block; }
		}
		$layout = array();
		foreach ( $types as $index => $type ) {
			$block = ! empty( $pool[ $type ] ) ? array_shift( $pool[ $type ] ) : MobiShop_Block_Registry::create( $type, $index + 1 );
			if ( null === $block ) { continue; }
			$block['name'] = $names[ $index ]; $block['library_id'] = $block['id']; $block['status'] = 'published'; $block['enabled'] = true; $block['order'] = $index + 1;
			switch ( $type ) {
				case 'app_header':
					$block['settings']['layout'] = 'start'; $block['settings']['height'] = 112; $block['settings']['logo_height'] = 36; $block['settings']['show_search'] = true; $block['settings']['search_style'] = 'bar'; $block['settings']['search_height'] = 42; $block['settings']['search_radius'] = 21; $block['settings']['search_background'] = '#F4F5F5'; $block['settings']['search_text_color'] = '#68737D'; $block['settings']['show_cart'] = true; $block['settings']['show_wishlist'] = false; $block['settings']['show_account'] = false; $block['settings']['background_color'] = '#FFFFFF'; $block['settings']['shadow'] = 'none'; $block['settings']['horizontal_padding'] = 16; $block['settings']['icon_gap'] = 10;
					if ( empty( $block['settings']['logo_url'] ) && function_exists( 'get_theme_mod' ) && function_exists( 'wp_get_attachment_image_url' ) ) { $logo_id = absint( get_theme_mod( 'custom_logo' ) ); if ( $logo_id ) { $block['settings']['logo_url'] = (string) wp_get_attachment_image_url( $logo_id, 'full' ); } }
					if ( empty( $block['settings']['title'] ) ) { $block['settings']['title'] = 'MobiShop'; }
					break;
				case 'image_banner':
					$block['settings']['aspect_ratio'] = 1; $block['settings']['border_radius'] = 18; $block['settings']['button_label'] = __( 'SHOP NOW', 'mobi2app-connector' );
					if ( empty( $block['settings']['image_url'] ) && ! empty( $pool['hero_slider'][0]['settings']['items'][0]['image_url'] ) ) { $block['settings']['image_url'] = $pool['hero_slider'][0]['settings']['items'][0]['image_url']; }
					break;
				case 'quick_links':
					$block['settings']['title'] = ''; $block['settings']['layout'] = 'grid'; $block['settings']['columns'] = 4; $block['settings']['image_shape'] = 'circle'; $block['settings']['item_size'] = 76; $block['settings']['gap'] = 14; $block['settings']['label_size'] = 13;
					break;
				case 'category_grid':
					$block['settings']['title'] = ''; $block['settings']['columns'] = 3; $block['settings']['limit'] = 5; $block['settings']['show_names'] = true; $block['settings']['layout'] = 'grid'; $block['settings']['items_alignment'] = 'right'; $block['settings']['image_shape'] = 'circle'; $block['settings']['image_size'] = 86; $block['settings']['gap'] = 16; $block['settings']['label_size'] = 14; $block['settings']['block_background'] = '#FFFFFF';
					break;
				case 'promo_strip':
					$block['settings']['text'] = __( 'New Mobi2App Connector for WooCommerce offers every day', 'mobi2app-connector' ); $block['settings']['background_color'] = '#EAF6F2'; $block['settings']['text_color'] = '#1F6F61';
					break;
				case 'countdown':
					$block['settings']['title'] = __( 'Flash sale', 'mobi2app-connector' ); $block['settings']['ends_at'] = gmdate( 'Y-m-d\TH:i', time() + ( 3 * ( defined( 'DAY_IN_SECONDS' ) ? DAY_IN_SECONDS : 86400 ) ) );
					break;
				case 'banner_grid':
					$block['settings']['title'] = __( 'Seasonal collections', 'mobi2app-connector' ); $block['settings']['columns'] = 2; $block['settings']['gap'] = 10; $block['settings']['border_radius'] = 16; $block['settings']['image_fit'] = 'cover';
					break;
				case 'brand_carousel':
					$block['settings']['title'] = __( 'Our brands', 'mobi2app-connector' ); $block['settings']['item_width'] = 82;
					break;
			}
			if ( in_array( $type, array( 'product_carousel', 'product_grid' ), true ) ) {
				$block['settings']['source'] = 'on_sale';
				if ( 4 === $index ) { $block['settings']['source'] = 'latest'; }
				if ( 6 === $index ) { $block['settings']['source'] = 'featured'; }
				$block['settings']['title'] = 4 === $index ? __( 'New arrivals', 'mobi2app-connector' ) : ( 6 === $index ? __( 'Best sellers', 'mobi2app-connector' ) : __( 'More for kids', 'mobi2app-connector' ) );
				$block['settings']['columns'] = 2; $block['settings']['limit'] = 10; $block['settings']['card_style'] = 'minimal'; $block['settings']['image_ratio'] = 0.82; $block['settings']['card_radius'] = 14; $block['settings']['show_wishlist'] = true; $block['settings']['show_rating'] = true; $block['settings']['show_view_all'] = true;
			}
			$layout[] = $block;
		}
		return $layout;
	}

	/**
	 * Builds default Home Page blocks without writing Library options.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	private function create_default_layout(): array {
		$types = array( 'image_banner', 'category_grid', 'promo_strip', 'countdown', 'product_carousel', 'banner_grid', 'product_carousel', 'brand_carousel', 'product_grid' );

		$layout = array();

		foreach ( $types as $index => $type ) {
			$block = MobiShop_Block_Registry::create(
				$type,
				$index + 1
			);

			if ( null === $block ) {
				continue;
			}

			$block['name'] = $this->get_unique_default_name(
				$type,
				$layout
			);

			$block['library_id'] = $block['id'];
			$block['status']     = 'draft';
			if ( 'quick_links' === $type ) {
				$block['settings'] = array_merge( $block['settings'], array( 'title' => '', 'layout' => 'grid', 'columns' => 4, 'image_shape' => 'circle', 'item_size' => 76, 'gap' => 14, 'label_size' => 13 ) );
			} elseif ( 'image_banner' === $type ) {
				$block['settings'] = array_merge( $block['settings'], array( 'aspect_ratio' => 1, 'border_radius' => 18, 'button_label' => __( 'SHOP NOW', 'mobi2app-connector' ) ) );
			} elseif ( 'category_grid' === $type ) {
				$block['settings'] = array_merge( $block['settings'], array( 'title' => '', 'columns' => 3, 'limit' => 5, 'layout' => 'grid', 'items_alignment' => 'right', 'image_shape' => 'circle', 'image_size' => 86, 'gap' => 16, 'label_size' => 14, 'block_background' => '#FFFFFF' ) );
			}

			$layout[] = $block;
		}

		return $layout;
	}

	/**
	 * Returns the raw saved layout.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	private function get_saved_layout(): array {
		$layout = get_option(
			self::OPTION_NAME,
			array()
		);

		if ( ! is_array( $layout ) ) {
			return array();
		}

		return $this->normalize_layout(
			$layout
		);
	}

	/**
	 * Normalizes all layout blocks.
	 *
	 * @param array<int|string, mixed> $layout Raw layout.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	private function normalize_layout(
		array $layout
	): array {
		$normalized      = array();
		$seen_ids        = array();
		$seen_references = array();

		foreach ( array_values( $layout ) as $index => $raw_block ) {
			if ( ! is_array( $raw_block ) ) {
				continue;
			}

			$type = isset( $raw_block['type'] )
				? sanitize_key(
					(string) $raw_block['type']
				)
				: '';

			if (
				empty( $type )
				|| ! MobiShop_Block_Registry::exists( $type )
			) {
				continue;
			}

			$id = isset( $raw_block['id'] )
				? sanitize_key(
					(string) $raw_block['id']
				)
				: '';

			if ( empty( $id ) ) {
				$id = MobiShop_Block_Registry::generate_id(
					$type
				);
			}

			$library_id = isset( $raw_block['library_id'] )
				? sanitize_key(
					(string) $raw_block['library_id']
				)
				: $id;

			if ( empty( $library_id ) ) {
				$library_id = $id;
			}

			$reference_key = $type . ':' . $library_id;

			if (
				isset( $seen_ids[ $id ] )
				|| isset( $seen_references[ $reference_key ] )
			) {
				continue;
			}

			$seen_ids[ $id ]                    = true;
			$seen_references[ $reference_key ] = true;

			$name = isset( $raw_block['name'] )
				? sanitize_text_field(
					(string) $raw_block['name']
				)
				: '';

			if ( empty( $name ) ) {
				$name = $this->get_default_name(
					$type
				);
			}

			$settings = isset( $raw_block['settings'] )
				&& is_array( $raw_block['settings'] )
					? $this->sanitize_settings(
						$raw_block['settings']
					)
					: array();

			$settings = wp_parse_args(
				$settings,
				MobiShop_Block_Registry::defaults(
					$type, $settings
				)
			);

			if ( 'product_grid' === $type ) {
				// Unused selectors have no "0" option after the editor applies
				// a receipt. Its next save sends an empty string instead.
				$inactive = empty( $raw_block['enabled'] ) || 'published' !== ( $raw_block['status'] ?? 'draft' );
				$source   = $raw_block['settings']['source'] ?? $settings['source'] ?? null;
				$selector_free_sources = array( 'latest', 'featured', 'on_sale', 'best_selling', 'top_rated', 'manual', 'random' );
				if ( '' === ( $raw_block['settings']['category_id'] ?? null )
					&& ( $inactive || 'brand' === $source || in_array( $source, $selector_free_sources, true ) ) ) {
					$settings['category_id'] = 0;
				}
				if ( '' === ( $raw_block['settings']['brand_id'] ?? null )
					&& ( $inactive || 'category' === $source || in_array( $source, $selector_free_sources, true ) ) ) {
					$settings['brand_id'] = 0;
				}
			}

			$normalized[] = array(
				'id'         => $id,
				'library_id' => $library_id,
				'source_library_id' => isset( $raw_block['source_library_id'] )
					? sanitize_key( (string) $raw_block['source_library_id'] )
					: '',
				'create_intent' => ! empty( $raw_block['create_intent'] ),
				'type'       => $type,
				'name'       => $name,
				'enabled'    => ! empty( $raw_block['enabled'] ),
				'status'     => 'published' === ( $raw_block['status'] ?? 'draft' )
					? 'published'
					: 'draft',
				'order'      => $index + 1,
				'settings'   => $settings,
			);
		}

		return $normalized;
	}

	/**
	 * Hydrates layout blocks from their Library records.
	 *
	 * @param array<int, array<string, mixed>> $layout Layout.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	private function hydrate_layout(
		array $layout
	): array {
		$hydrated = array();

		foreach ( $layout as $block ) {
			$type = (string) $block['type'];

			$library_id = isset( $block['library_id'] )
				? (string) $block['library_id']
				: (string) $block['id'];

			$library_item = $this->find_library_item(
				$type,
				$library_id
			);

			if ( null === $library_item ) {
				continue;
			}

			$block['name'] = isset( $library_item['name'] )
				? sanitize_text_field(
					(string) $library_item['name']
				)
				: $block['name'];

			$block['enabled'] = ! isset( $library_item['enabled'] )
				|| ! empty( $library_item['enabled'] );
			$block['status'] = $this->normalize_status(
				$library_item['status'] ?? null,
				'published'
			);

			$library_settings =
				isset( $library_item['settings'] )
				&& is_array( $library_item['settings'] )
					? $library_item['settings']
					: array();

			$block['settings'] = wp_parse_args(
				$this->sanitize_settings(
					$library_settings
				),
				MobiShop_Block_Registry::defaults(
					$type, $library_settings
				)
			);

			$hydrated[] = $block;
		}

		return $hydrated;
	}

	/**
	 * Appends Library items not yet present in Home Builder.
	 *
	 * @param array<int, array<string, mixed>> $layout Layout.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	private function append_missing_library_items(
		array $layout
	): array {
		$existing = array();
		$excluded = array_fill_keys(
			$this->get_excluded_reference_keys(),
			true
		);

		foreach ( $layout as $block ) {
			$key = (string) $block['type']
				. ':'
				. (string) (
					$block['library_id']
					?? $block['id']
				);

			$existing[ $key ] = true;
		}

		foreach ( self::LIBRARY_OPTIONS as $type => $option_name ) {
			$items = get_option(
				$option_name,
				array()
			);

			if ( ! is_array( $items ) ) {
				continue;
			}

			foreach ( $items as $item ) {
				if (
					! is_array( $item )
					|| empty( $item['id'] )
				) {
					continue;
				}

				$library_id = sanitize_key(
					(string) $item['id']
				);

				$key = $type . ':' . $library_id;

				if (
					isset( $existing[ $key ] )
					|| isset( $excluded[ $key ] )
				) {
					continue;
				}

				$settings = isset( $item['settings'] )
					&& is_array( $item['settings'] )
						? $this->sanitize_settings(
							$item['settings']
						)
						: array();

				$layout[] = array(
					'id'         => $library_id,
					'library_id' => $library_id,
					'type'       => $type,
					'name'       => ! empty( $item['name'] )
						? sanitize_text_field(
							(string) $item['name']
						)
						: $this->get_default_name( $type ),
					'enabled'    => ! isset( $item['enabled'] )
						|| ! empty( $item['enabled'] ),
					'status'     => $this->normalize_status(
						$item['status'] ?? null,
						'published'
					),
					'order'      => count( $layout ) + 1,
					'settings'   => wp_parse_args(
						$settings,
						MobiShop_Block_Registry::defaults(
							$type, $settings
						)
					),
				);

				$existing[ $key ] = true;
			}
		}

		return $layout;
	}

	/**
	 * Synchronizes Home Builder blocks with Library options.
	 *
	 * @param array<int, array<string, mixed>> $layout Layout.
	 *
	 * @return void
	 */
	private function sync_layout_with_libraries(
		array $layout
	): void {
		$grouped = array();

		foreach ( $layout as $block ) {
			$type = (string) $block['type'];

			if ( ! isset( self::LIBRARY_OPTIONS[ $type ] ) ) {
				continue;
			}

			if ( ! isset( $grouped[ $type ] ) ) {
				$grouped[ $type ] = $this->get_library_items(
					$type
				);
			}

			$library_id = isset( $block['library_id'] )
				? sanitize_key(
					(string) $block['library_id']
				)
				: sanitize_key(
					(string) $block['id']
				);

			$found = false;

			foreach ( $grouped[ $type ] as &$item ) {
				if (
					empty( $item['id'] )
					|| sanitize_key(
						(string) $item['id']
					) !== $library_id
				) {
					continue;
				}

				$item['name'] = sanitize_text_field(
					(string) $block['name']
				);

				$item['enabled'] =
					! empty( $block['enabled'] );

				$item['status'] = $this->normalize_status(
					$block['status'] ?? null,
					'published'
				);

				$item['settings'] = $this->sanitize_settings(
					(array) $block['settings']
				);

				$item['updated_at'] = current_time(
					'mysql',
					true
				);

				$found = true;

				break;
			}

			unset( $item );

			if ( $found ) {
				continue;
			}

			$grouped[ $type ][] = array(
				'id'         => $library_id,
				'name'       => sanitize_text_field(
					(string) $block['name']
				),
				'enabled'    => ! empty( $block['enabled'] ),
				'status'     => $this->normalize_status(
					$block['status'] ?? null,
					'published'
				),
				'created_at' => current_time(
					'mysql',
					true
				),
				'updated_at' => current_time(
					'mysql',
					true
				),
				'settings'   => $this->sanitize_settings(
					(array) $block['settings']
				),
			);
		}

		foreach ( $grouped as $type => $items ) {
			update_option(
				self::LIBRARY_OPTIONS[ $type ],
				array_values( $items ),
				false
			);
		}
	}

	/**
	 * Tracks Library records intentionally removed from this Home Layout.
	 *
	 * Removing a placement must never destroy its reusable Library record.
	 * A later "Add existing" save removes the exclusion automatically.
	 *
	 * @param array<int, array<string, mixed>> $old_layout Old layout.
	 * @param array<int, array<string, mixed>> $new_layout New layout.
	 *
	 * @return void
	 */
	private function update_excluded_references(
		array $old_layout,
		array $new_layout
	): void {
		$excluded = array_fill_keys(
			$this->get_excluded_reference_keys(),
			true
		);
		$new_keys = array();

		foreach ( $new_layout as $block ) {
			$key = (string) $block['type']
				. ':'
				. (string) (
					$block['library_id']
					?? $block['id']
				);

			$new_keys[ $key ] = true;
			unset( $excluded[ $key ] );
		}

		foreach ( $old_layout as $block ) {
			$type = (string) $block['type'];

			if ( ! isset( self::LIBRARY_OPTIONS[ $type ] ) ) {
				continue;
			}

			$library_id = (string) (
				$block['library_id']
					?? $block['id']
			);

			$key = $type . ':' . $library_id;

			if ( isset( $new_keys[ $key ] ) ) {
				continue;
			}

			$excluded[ $key ] = true;
		}

		update_option(
			self::EXCLUSIONS_OPTION,
			array_keys( $excluded ),
			false
		);
	}

	/**
	 * Returns sanitized placement exclusions.
	 *
	 * @return array<int,string>
	 */
	private function get_excluded_reference_keys(): array {
		$raw = get_option(
			self::EXCLUSIONS_OPTION,
			array()
		);

		if ( ! is_array( $raw ) ) {
			return array();
		}

		$keys = array();

		foreach ( $raw as $value ) {
			$parts = explode( ':', (string) $value, 2 );

			if ( 2 !== count( $parts ) ) {
				continue;
			}

			$type       = sanitize_key( $parts[0] );
			$library_id = sanitize_key( $parts[1] );

			if (
				empty( $library_id )
				|| ! isset( self::LIBRARY_OPTIONS[ $type ] )
			) {
				continue;
			}

			$keys[ $type . ':' . $library_id ] = true;
		}

		return array_keys( $keys );
	}

	/**
	 * Saves compact layout references.
	 *
	 * @param array<int, array<string, mixed>> $layout Layout.
	 *
	 * @return bool
	 */
	private function save_layout_references(
		array $layout
	): bool {
		$references = array();

		foreach ( $layout as $index => $block ) {
			$references[] = array(
				'id'         => sanitize_key(
					(string) $block['id']
				),
				'library_id' => sanitize_key(
					(string) (
						$block['library_id']
							?? $block['id']
					)
				),
				'type'       => sanitize_key(
					(string) $block['type']
				),
				'name'       => sanitize_text_field(
					(string) $block['name']
				),
				'enabled'    => ! empty( $block['enabled'] ),
				'status'     => 'published' === ( $block['status'] ?? 'draft' )
					? 'published'
					: 'draft',
				'order'      => $index + 1,
				'settings'   => isset( $block['settings'] ) && is_array( $block['settings'] )
					? $this->sanitize_settings( $block['settings'] )
					: array(),
			);
		}

		return update_option(
			self::OPTION_NAME,
			$references,
			false
		);
	}

	/**
	 * Returns stable keys for reference-change detection.
	 *
	 * @param array<int,array<string,mixed>> $layout Layout.
	 *
	 * @return array<int,string>
	 */
	private function get_reference_keys( array $layout ): array {
		$keys = array();

		foreach ( $layout as $block ) {
			$keys[] = (string) $block['type']
				. ':'
				. (string) $block['id']
				. ':'
				. (string) ( $block['library_id'] ?? $block['id'] );
		}

		return $keys;
	}

	/**
	 * Detects malformed saved references that need one-time repair.
	 *
	 * @param array<int|string,mixed> $layout Raw saved layout.
	 *
	 * @return bool
	 */
	private function layout_requires_repair( array $layout ): bool {
		foreach ( $layout as $block ) {
			if (
				! is_array( $block )
				|| empty( $block['id'] )
				|| empty( $block['library_id'] )
				|| empty( $block['type'] )
			) {
				return true;
			}
		}

		return false;
	}

	/**
	 * Normalizes publishing status with an explicit legacy fallback.
	 *
	 * @param mixed  $value    Raw status.
	 * @param string $fallback Fallback status.
	 *
	 * @return string
	 */
	private function normalize_status( $value, string $fallback ): string {
		$status = sanitize_key( (string) $value );

		return in_array( $status, array( 'draft', 'published' ), true )
			? $status
			: $fallback;
	}

	/**
	 * Keeps the Library record as the canonical source for element settings.
	 *
	 * Home Builder owns placement, order, name and enabled state. Existing
	 * element settings and publishing status are edited only in Library Editor,
	 * so saving a compact Builder form can never erase fields it did not render.
	 *
	 * @param array<int,array<string,mixed>> $layout Submitted layout.
	 *
	 * @return array<int,array<string,mixed>>
	 */
	private function preserve_library_state( array $layout ): array {
		$preserved = array();

		foreach ( $layout as $block ) {
			$type       = (string) $block['type'];
			$library_id = (string) ( $block['library_id'] ?? $block['id'] );
			$item       = $this->find_library_item( $type, $library_id );

			if ( null === $item ) {
				$source_id = (string) ( $block['source_library_id'] ?? '' );
				$source    = '' !== $source_id
					? $this->find_library_item( $type, $source_id )
					: null;

				if ( null !== $source ) {
					$source_settings = isset( $source['settings'] )
						&& is_array( $source['settings'] )
							? $source['settings']
							: array();

					$block['settings'] = wp_parse_args(
						$this->sanitize_settings( $source_settings ),
						MobiShop_Block_Registry::defaults( $type, $source_settings )
					);
					$block['status'] = 'draft';
					$preserved[] = $block;
					continue;
				}

				$block['settings'] = MobiShop_Block_Registry::defaults(
					$type
				);
				$block['status'] = 'draft';
				$preserved[] = $block;
				continue;
			}

			$settings = isset( $item['settings'] ) && is_array( $item['settings'] )
				? $this->sanitize_settings( $item['settings'] )
				: array();

			$block['settings'] = wp_parse_args(
				$settings,
				MobiShop_Block_Registry::defaults( $type, $settings )
			);
			$block['status'] = $this->normalize_status(
				$item['status'] ?? null,
				'published'
			);
			$preserved[] = $block;
		}

		return array_values( $preserved );
	}

	/**
	 * Returns all records for a Library type.
	 *
	 * @param string $type Block type.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	private function get_library_items(
		string $type
	): array {
		if ( ! isset( self::LIBRARY_OPTIONS[ $type ] ) ) {
			return array();
		}

		$items = get_option(
			self::LIBRARY_OPTIONS[ $type ],
			array()
		);

		if ( ! is_array( $items ) ) {
			return array();
		}

		$valid_items = array();

		foreach ( array_values( $items ) as $item ) {
			if ( ! is_array( $item ) || empty( $item['id'] ) ) {
				continue;
			}

			$item['id'] = sanitize_key( (string) $item['id'] );

			if ( '' === $item['id'] ) {
				continue;
			}

			$valid_items[] = $item;
		}

		return $valid_items;
	}

	/**
	 * Finds one Library record.
	 *
	 * @param string $type       Block type.
	 * @param string $library_id Library item ID.
	 *
	 * @return array<string, mixed>|null
	 */
	private function find_library_item(
		string $type,
		string $library_id
	): ?array {
		foreach ( $this->get_library_items( $type ) as $item ) {
			if (
				! empty( $item['id'] )
				&& sanitize_key(
					(string) $item['id']
				) === sanitize_key( $library_id )
			) {
				return $item;
			}
		}

		return null;
	}

	/**
	 * Reorders layout sequentially.
	 *
	 * @param array<int, array<string, mixed>> $layout Layout.
	 *
	 * @return array<int, array<string, mixed>>
	 */
	private function reorder_layout(
		array $layout
	): array {
		$layout = array_values( $layout );

		foreach ( $layout as $index => &$block ) {
			$block['order'] = $index + 1;
		}

		unset( $block );

		return $layout;
	}

	/**
	 * Returns default block name.
	 *
	 * @param string $type Block type.
	 *
	 * @return string
	 */
	private function get_default_name(
		string $type
	): string {
		$definition = MobiShop_Block_Registry::get(
			$type
		);

		if (
			is_array( $definition )
			&& ! empty( $definition['label'] )
		) {
			return sanitize_text_field(
				(string) $definition['label']
			);
		}

		return ucwords(
			str_replace(
				'_',
				' ',
				$type
			)
		);
	}

	/**
	 * Returns a unique default name.
	 *
	 * @param string                           $type   Block type.
	 * @param array<int, array<string, mixed>> $layout Current layout.
	 *
	 * @return string
	 */
	private function get_unique_default_name(
		string $type,
		array $layout
	): string {
		$base_name = $this->get_default_name(
			$type
		);

		$count = 1;

		foreach ( $layout as $block ) {
			if (
				isset( $block['type'] )
				&& $block['type'] === $type
			) {
				$count++;
			}
		}

		return 1 === $count
			? $base_name
			: $base_name . ' ' . $count;
	}

	/**
	 * Sanitizes nested settings.
	 *
	 * @param array<string|int, mixed> $settings Raw settings.
	 *
	 * @return array<string|int, mixed>
	 */
	private function sanitize_settings(
		array $settings
	): array {
		$sanitized = array();

		foreach ( $settings as $key => $value ) {
			$clean_key = is_string( $key )
				? sanitize_key( $key )
				: absint( $key );

			if ( is_array( $value ) ) {
				$sanitized[ $clean_key ] =
					$this->sanitize_settings(
						$value
					);

				continue;
			}

			if ( is_bool( $value ) ) {
				$sanitized[ $clean_key ] = $value;
				continue;
			}

			if ( is_int( $value ) || is_float( $value ) ) {
				$sanitized[ $clean_key ] = $value;
				continue;
			}

			if ( null === $value ) {
				$sanitized[ $clean_key ] = null;
				continue;
			}

			$string_value = (string) $value;

			if (
				is_string( $clean_key )
				&& false !== strpos( $clean_key, 'url' )
			) {
				$sanitized[ $clean_key ] = esc_url_raw(
					$string_value
				);

				continue;
			}

			if (
				is_string( $clean_key )
				&& in_array(
					$clean_key,
					array(
						'content',
						'description',
						'subtitle',
						'text',
					),
					true
				)
			) {
				$sanitized[ $clean_key ] =
					sanitize_textarea_field(
						$string_value
					);

				continue;
			}

			$sanitized[ $clean_key ] =
				sanitize_text_field(
					$string_value
				);
		}

		return $sanitized;
	}
}
