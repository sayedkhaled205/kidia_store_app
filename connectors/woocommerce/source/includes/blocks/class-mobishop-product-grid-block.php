<?php
/**
 * Product Grid Home Builder block.
 *
 * @package MobiShop
 */

defined( 'ABSPATH' ) || exit;

if ( class_exists( 'MobiShop_Product_Grid_Block', false ) ) {
	return;
}

final class MobiShop_Product_Grid_Block extends MobiShop_Block {

	public function get_type(): string {
		return 'product_grid';
	}

	public function get_label(): string {
		$schema = require dirname( __DIR__ ) . '/schema/product-grid.php';
		return $schema['title'];
	}

	public function get_icon(): string {
		$schema = require dirname( __DIR__ ) . '/schema/product-grid.php';
		return $schema['icon'];
	}

	public function get_description(): string {
		return __( 'WooCommerce products in a responsive mobile grid.', 'mobi2app-connector' );
	}

	/**
	 * Returns default settings.
	 *
	 * @return array<string, mixed>
	 */
	public function get_default_settings(): array {
		$schema = require dirname( __DIR__ ) . '/schema/product-grid.php';
		return $schema['defaults'];
	}

	/** Compatibility for records saved before Catalog settings were shared.
	 * This is a read contract only, not another element definition or renderer.
	 */
	private function legacy_default_settings(): array {
		return array(
			'title'          => '',
			'subtitle'       => '',
			'source'         => 'latest',
			'limit'          => 8,
			'columns'        => 2,
			'layout'         => 'grid',
			'item_width'     => 168,
			'category_id'    => 0,
			'product_ids'    => '',
			'show_view_all'  => true,
			'view_all_label' => '',
			'action_type'    => '',
			'action_value'   => '',
			'card_style'     => 'outlined',
			'card_outline_color' => sanitize_hex_color( (string) ( class_exists( 'MobiShop_Setup_Wizard' ) ? ( new MobiShop_Setup_Wizard() )->identity()['primary_color'] ?? '' : '' ) ) ?: '#2F806E',
			'card_outline_width' => 1,
			'image_ratio'    => 1,
			'enable_image_swipe' => false,
			'card_radius'    => 20,
			'show_name'      => true,
			'show_price'     => true,
			'show_regular_price' => true,
			'show_badge'     => true,
			'show_rating'    => false,
			'quick_add_enabled' => true,
			'quick_add_icon_variant' => 'bag',
			'quick_add_icon_style' => 'outline',
			'quick_add_icon_size' => 22,
			'quick_add_icon_color' => '#1F2933',
			'quick_add_show_background' => true,
			'quick_add_background_color' => '#FFFFFF',
			'quick_add_background_size' => 40,
			'quick_add_radius' => 24,
			'quick_add_position' => 'bottom_end',
			'show_wishlist' => false,
			'product_wishlist_icon_variant' => 'heart',
			'product_wishlist_icon_style' => 'outline',
			'product_wishlist_icon_size' => 20,
			'product_wishlist_icon_color' => '#1F2933',
			'product_wishlist_show_background' => true,
			'product_wishlist_background_color' => '#FFFFFF',
			'product_wishlist_background_size' => 40,
			'product_wishlist_radius' => 24,
			'product_wishlist_position' => 'top_end',
		);
	}


	public function get_instance_default_settings( array $settings ): array {
		$defaults = array_key_exists( 'products_per_page', $settings ) ? $this->get_default_settings() : $this->legacy_default_settings();
		if ( array_key_exists( 'arrow_placement', $defaults ) && ! array_key_exists( 'arrow_placement', $settings ) ) {
			$defaults['arrow_placement'] = in_array( $settings['arrow_position'] ?? '', array( 'top', 'bottom' ), true ) ? 'outside' : 'inside';
		}
		return $defaults;
	}

	/** Keep the previous numeric types, defaults and bounds until explicit migration. */
	private function sanitize_legacy_appearance( array $settings ): array {
		$card_style = sanitize_key( (string) ( $settings['card_style'] ?? 'outlined' ) );
		return array(
			'columns'        => max( 1, min( 4, absint( $settings['columns'] ?? 2 ) ) ),
			'card_style'     => in_array( $card_style, array( 'outlined', 'elevated', 'minimal', 'no_shadow' ), true ) ? $card_style : 'outlined',
			'card_outline_color' => sanitize_hex_color( (string) ( $settings['card_outline_color'] ?? '' ) ) ?: $this->get_default_settings()['card_outline_color'],
			'card_outline_width' => max( 0, min( 6, (float) ( $settings['card_outline_width'] ?? 1 ) ) ),
			'image_ratio'    => max( 0.6, min( 1.8, (float) ( $settings['image_ratio'] ?? 1 ) ) ),
			'enable_image_swipe' => ! empty( $settings['enable_image_swipe'] ),
			'card_radius'    => max( 0, min( 40, absint( $settings['card_radius'] ?? 20 ) ) ),
			'show_name'      => ! empty( $settings['show_name'] ),
			'show_price'     => ! empty( $settings['show_price'] ),
			'show_regular_price' => ! empty( $settings['show_regular_price'] ),
			'show_badge'     => ! empty( $settings['show_badge'] ),
			'show_rating'    => ! empty( $settings['show_rating'] ),
			'quick_add_enabled' => ! empty( $settings['quick_add_enabled'] ),
			'quick_add_icon_variant' => in_array( sanitize_key( (string) ( $settings['quick_add_icon_variant'] ?? 'bag' ) ), array( 'bag', 'cart', 'basket' ), true ) ? sanitize_key( (string) ( $settings['quick_add_icon_variant'] ?? 'bag' ) ) : 'bag',
			'quick_add_icon_style' => in_array( sanitize_key( (string) ( $settings['quick_add_icon_style'] ?? 'outline' ) ), array( 'outline', 'filled', 'rounded' ), true ) ? sanitize_key( (string) ( $settings['quick_add_icon_style'] ?? 'outline' ) ) : 'outline',
			'quick_add_icon_size' => max( 10, min( 36, absint( $settings['quick_add_icon_size'] ?? 22 ) ) ),
			'quick_add_icon_color' => sanitize_hex_color( (string) ( $settings['quick_add_icon_color'] ?? '#1F2933' ) ) ?: '#1F2933',
			'quick_add_show_background' => ! empty( $settings['quick_add_show_background'] ),
			'quick_add_background_color' => sanitize_hex_color( (string) ( $settings['quick_add_background_color'] ?? '#FFFFFF' ) ) ?: '#FFFFFF',
			'quick_add_background_size' => max( 10, min( 64, absint( $settings['quick_add_background_size'] ?? 40 ) ) ),
			'quick_add_radius' => max( 0, min( 40, absint( $settings['quick_add_radius'] ?? 24 ) ) ),
			'quick_add_position' => in_array( sanitize_key( (string) ( $settings['quick_add_position'] ?? 'bottom_end' ) ), array( 'top_start', 'top_end', 'bottom_start', 'bottom_end' ), true ) ? sanitize_key( (string) ( $settings['quick_add_position'] ?? 'bottom_end' ) ) : 'bottom_end',
			'show_wishlist' => ! empty( $settings['show_wishlist'] ),
			'product_wishlist_icon_variant' => in_array( sanitize_key( (string) ( $settings['product_wishlist_icon_variant'] ?? 'heart' ) ), array( 'heart', 'rounded', 'bookmark' ), true ) ? sanitize_key( (string) ( $settings['product_wishlist_icon_variant'] ?? 'heart' ) ) : 'heart',
			'product_wishlist_icon_style' => in_array( sanitize_key( (string) ( $settings['product_wishlist_icon_style'] ?? 'outline' ) ), array( 'outline', 'filled' ), true ) ? sanitize_key( (string) ( $settings['product_wishlist_icon_style'] ?? 'outline' ) ) : 'outline',
			'product_wishlist_icon_size' => max( 10, min( 36, absint( $settings['product_wishlist_icon_size'] ?? 20 ) ) ),
			'product_wishlist_icon_color' => sanitize_hex_color( (string) ( $settings['product_wishlist_icon_color'] ?? '#1F2933' ) ) ?: '#1F2933',
			'product_wishlist_show_background' => ! empty( $settings['product_wishlist_show_background'] ),
			'product_wishlist_background_color' => sanitize_hex_color( (string) ( $settings['product_wishlist_background_color'] ?? '#FFFFFF' ) ) ?: '#FFFFFF',
			'product_wishlist_background_size' => max( 20, min( 64, absint( $settings['product_wishlist_background_size'] ?? 40 ) ) ),
			'product_wishlist_radius' => max( 0, min( 40, absint( $settings['product_wishlist_radius'] ?? 24 ) ) ),
			'product_wishlist_position' => in_array( sanitize_key( (string) ( $settings['product_wishlist_position'] ?? 'top_end' ) ), array( 'top_start', 'top_end', 'bottom_start', 'bottom_end' ), true ) ? sanitize_key( (string) ( $settings['product_wishlist_position'] ?? 'top_end' ) ) : 'top_end',
		);
	}

	/**
	 * Sanitizes block settings.
	 *
	 * @param array<string, mixed> $settings Raw settings.
	 *
	 * @return array<string, mixed>
	 */
	public function sanitize_settings( array $settings ): array {
		require_once dirname( __DIR__ ) . '/class-mobishop-page-layout-store.php';
		$allowed_sources = array(
			'latest',
			'featured',
			'on_sale',
			'best_selling',
			'top_rated',
			'random',
			'category',
			'brand',
			'manual',
		);

		$source = sanitize_key( (string) ( $settings['source'] ?? 'latest' ) );

		if ( 'sale' === $source ) { $source = 'on_sale'; }

		if ( ! in_array( $source, $allowed_sources, true ) ) {
			$source = 'latest';
		}

		$allowed_actions = array(
			'',
			'product',
			'category',
			'collection',
			'brand',
			'brands',
			'search',
			'external',
		);

		$action_type = sanitize_key( (string) ( $settings['action_type'] ?? '' ) );

		if ( ! in_array( $action_type, $allowed_actions, true ) ) {
			$action_type = '';
		}

		$action_value = 'external' === $action_type
			? esc_url_raw( (string) ( $settings['action_value'] ?? '' ) )
			: sanitize_text_field( (string) ( $settings['action_value'] ?? '' ) );

		$product_ids = array_values(
			array_unique(
				array_filter(
					array_map(
						'absint',
						preg_split(
							'/[\s,]+/',
							(string) ( $settings['product_ids'] ?? '' )
						)
					)
				)
			)
		);
		$catalog_settings = array_key_exists( 'products_per_page', $settings )
			? MobiShop_Page_Layout_Store::sanitize_catalog_product_grid_settings( $settings )
			: $this->sanitize_legacy_appearance( $settings );

		$navigation_keys = array( 'show_arrows', 'arrow_style', 'arrow_position', 'arrow_placement', 'arrow_size', 'arrow_color', 'arrow_background' );
		// Legacy records without navigation retain their exact read-only contract.
		$navigation = array_key_exists( 'products_per_page', $settings ) || array_intersect_key( $settings, array_flip( $navigation_keys ) )
			? array(
			'show_arrows'    => ! empty( $settings['show_arrows'] ),
			'arrow_style'    => in_array( $settings['arrow_style'] ?? '', array( 'circle', 'rounded', 'plain' ), true ) ? $settings['arrow_style'] : 'circle',
			'arrow_position' => in_array( $settings['arrow_position'] ?? '', array( 'sides', 'top', 'bottom' ), true ) ? $settings['arrow_position'] : 'sides',
			'arrow_placement' => in_array( $settings['arrow_placement'] ?? '', array( 'inside', 'outside' ), true ) ? $settings['arrow_placement'] : ( in_array( $settings['arrow_position'] ?? '', array( 'top', 'bottom' ), true ) ? 'outside' : 'inside' ),
			'arrow_size'     => max( 16, min( 36, (float) ( $settings['arrow_size'] ?? 22 ) ) ),
			'arrow_color'    => sanitize_hex_color( $settings['arrow_color'] ?? '' ) ?: '#1F2933',
			'arrow_background' => sanitize_hex_color( $settings['arrow_background'] ?? '' ) ?: '#FFFFFF',
			) : array();

		$brand_settings = array();
		if ( 'brand' === $source ) {
			$raw_brand = $settings['brand_id'] ?? 0;
			$brand_settings['brand_id'] = ( is_int( $raw_brand ) && $raw_brand > 0 )
				|| ( is_string( $raw_brand ) && preg_match( '/^[1-9][0-9]*$/D', $raw_brand ) && (string) (int) $raw_brand === $raw_brand )
				? (int) $raw_brand : 0;
		}
		$view_all = array();
		foreach ( array( 'view_all_position' => array( 'bottom', 'top' ), 'view_all_alignment' => array( 'center', 'start', 'end' ), 'view_all_style' => array( 'text', 'filled', 'outlined' ), 'view_all_shape' => array( 'pill', 'rectangle', 'rounded' ) ) as $key => $allowed ) {
			if ( array_key_exists( $key, $settings ) ) { $view_all[ $key ] = in_array( $settings[ $key ], $allowed, true ) ? $settings[ $key ] : $allowed[0]; }
		}
		return array_merge( $catalog_settings, $navigation, $this->arrow_gap_settings( $settings ), $brand_settings, $view_all, array(
			'title'          => sanitize_text_field( (string) ( $settings['title'] ?? '' ) ),
			'subtitle'       => sanitize_textarea_field( (string) ( $settings['subtitle'] ?? '' ) ),
			'source'         => $source,
			'limit'          => 'all' === ( $settings['limit'] ?? '' ) ? 'all' : max( 1, min( 50, absint( $settings['limit'] ?? 8 ) ) ),
			'layout'         => in_array( $settings['layout'] ?? 'grid', array( 'grid', 'carousel' ), true ) ? ( $settings['layout'] ?? 'grid' ) : 'grid',
			'item_width'     => max( 110, min( 260, (float) ( $settings['item_width'] ?? 168 ) ) ),
			'category_id'    => absint( $settings['category_id'] ?? 0 ),
			'product_ids'    => implode( ',', $product_ids ),
			'show_view_all'  => ! empty( $settings['show_view_all'] ),
			'view_all_label' => sanitize_text_field( (string) ( $settings['view_all_label'] ?? '' ) ),
			'action_type'    => $action_type,
			'action_value'   => $action_value,
		) );
	}

	/**
	 * Resolves saved product settings into the Flutter API contract.
	 *
	 * @param array<string, mixed> $settings Saved settings.
	 *
	 * @return array<string, mixed>|null
	 */
	public function build_api_data( array $settings ): ?array {
		$settings = $this->sanitize_settings(
			wp_parse_args( $settings, $this->get_instance_default_settings( $settings ) )
		);

		if ( ! function_exists( 'wc_get_products' ) ) {
			return null;
		}
		if ( 'brand' === $settings['source'] && null === $this->selected_brand( $settings ) ) {
			return null;
		}

		$products        = $this->query_products( $settings );
		$items           = array();
		$currency_code   = function_exists( 'get_woocommerce_currency' )
			? get_woocommerce_currency()
			: '';
		$currency_symbol = function_exists( 'get_woocommerce_currency_symbol' )
			? get_woocommerce_currency_symbol( $currency_code )
			: '';

		foreach ( $products as $product ) {
			if ( ! $product instanceof WC_Product ) {
				continue;
			}

			$image_url = $this->get_product_image_url( $product );
			$price     = trim( (string) $product->get_price() );
			$name      = sanitize_text_field(
				wp_specialchars_decode( (string) $product->get_name(), ENT_QUOTES )
			);

			// These fields are mandatory in the Flutter product item contract.
			if ( '' === $image_url || '' === $price || '' === $name || '' === $currency_code || '' === $currency_symbol ) {
				continue;
			}

			$regular_price = trim( (string) $product->get_regular_price() );
			$rating = is_callable( array( $product, 'get_average_rating' ) ) ? (float) $product->get_average_rating() : 0.0;
			$review_count = is_callable( array( $product, 'get_review_count' ) ) ? absint( $product->get_review_count() ) : 0;
			$discount = is_numeric( $regular_price ) && is_numeric( $price ) && (float) $regular_price > (float) $price && 0 < (float) $regular_price
				? (int) round( ( ( (float) $regular_price - (float) $price ) / (float) $regular_price ) * 100 )
				: 0;

			$items[] = array(
				'id'              => (int) $product->get_id(),
				'name'            => $name,
				'image_url'       => $image_url,
				'image_urls'      => $this->get_product_image_urls( $product ),
				'price'           => $price,
				'regular_price'   => '' === $regular_price ? null : $regular_price,
				'currency_code'   => sanitize_text_field( (string) $currency_code ),
				'currency_symbol' => sanitize_text_field( (string) $currency_symbol ),
				'in_stock'        => $product->is_in_stock(),
				'badge'           => $product->is_on_sale()
					? __( 'Sale', 'mobi2app-connector' )
					: null,
				'rating'           => $rating,
				'review_count'     => $review_count,
				'discount_percent' => $discount,
				'action'          => $this->build_action( 'product', (string) $product->get_id() ),
			);
		}

		return array_merge( array(
			'title'           => $settings['title'],
			'subtitle'        => $settings['subtitle'],
			'items'           => $items,
		), array_key_exists( 'products_per_page', $settings )
				? array( 'catalog_settings' => MobiShop_Page_Layout_Store::sanitize_catalog_product_grid_settings( $settings ) )
				: array(), array(
			'limit'           => $settings['limit'],
			'source'          => $settings['source'],
		), 'brand' === $settings['source'] ? array( 'catalog_query' => array(
				'kind' => 'products', 'mode' => 'brand', 'brand_id' => $settings['brand_id'],
				'limit' => 'all' === $settings['limit'] ? 20 : $settings['limit'], 'sort' => 'newest',
			) ) : array(), array(
			'category_id'     => $settings['category_id'],
			'product_ids'     => $settings['product_ids'],
			'columns'         => $settings['columns'],
			'layout'          => $settings['layout'],
			'item_width'      => $settings['item_width'],
		), array_intersect_key( $settings, array_flip( array( 'show_arrows', 'arrow_style', 'arrow_position', 'arrow_placement', 'arrow_gap', 'arrow_size', 'arrow_color', 'arrow_background' ) ) ), array(
			'show_view_all'   => $settings['show_view_all'],
			'view_all_label'  => $settings['view_all_label'],
		), array_intersect_key( $settings, array_flip( array( 'view_all_position', 'view_all_alignment', 'view_all_style', 'view_all_shape' ) ) ), array(
			'view_all_action' => $this->get_view_all_action( $settings ),
			'card_style'      => $settings['card_style'],
			'card_outline_color' => $settings['card_outline_color'],
			'card_outline_width' => $settings['card_outline_width'],
			'image_ratio'     => $settings['image_ratio'],
			'enable_image_swipe' => $settings['enable_image_swipe'],
			'card_radius'     => $settings['card_radius'],
			'show_name'       => $settings['show_name'],
			'show_price'      => $settings['show_price'],
			'show_regular_price' => $settings['show_regular_price'],
			'show_badge'      => $settings['show_badge'],
			'show_rating'     => $settings['show_rating'],
			'quick_add_enabled' => $settings['quick_add_enabled'],
			'quick_add_icon_variant' => $settings['quick_add_icon_variant'],
			'quick_add_icon_style' => $settings['quick_add_icon_style'],
			'quick_add_icon_size' => $settings['quick_add_icon_size'],
			'quick_add_icon_color' => $settings['quick_add_icon_color'],
			'quick_add_show_background' => $settings['quick_add_show_background'],
			'quick_add_background_color' => $settings['quick_add_background_color'],
			'quick_add_background_size' => $settings['quick_add_background_size'],
			'quick_add_radius' => $settings['quick_add_radius'],
			'quick_add_position' => $settings['quick_add_position'],
			'show_wishlist' => $settings['show_wishlist'],
			'product_wishlist_icon_variant' => $settings['product_wishlist_icon_variant'],
			'product_wishlist_icon_style' => $settings['product_wishlist_icon_style'],
			'product_wishlist_icon_size' => $settings['product_wishlist_icon_size'],
			'product_wishlist_icon_color' => $settings['product_wishlist_icon_color'],
			'product_wishlist_show_background' => $settings['product_wishlist_show_background'],
			'product_wishlist_background_color' => $settings['product_wishlist_background_color'],
			'product_wishlist_background_size' => $settings['product_wishlist_background_size'],
			'product_wishlist_radius' => $settings['product_wishlist_radius'],
			'product_wishlist_position' => $settings['product_wishlist_position'],
		) );
	}

	/**
	 * Renders settings for the legacy Home Builder form.
	 *
	 * @param int                  $index    Block index.
	 * @param array<string, mixed> $settings Saved settings.
	 *
	 * @return void
	 */
	public function render_settings( int $index, array $settings ): void {
		require_once dirname( __DIR__, 2 ) . '/admin/partials/page-builder-fields.php';
		$schema = require dirname( __DIR__ ) . '/schema/product-grid.php';
		$settings['arrow_placement'] = $settings['arrow_placement'] ?? ( in_array( $settings['arrow_position'] ?? '', array( 'top', 'bottom' ), true ) ? 'outside' : 'inside' );
		$settings = $this->sanitize_settings( wp_parse_args( $settings, $schema['defaults'] ) );
		$catalog_fields = MobiShop_Page_Layout_Store::catalog_product_grid_fields( false );
		$catalog_keys = array_column( $catalog_fields, 'key' );
		$section_fields = array_values( array_filter( $schema['fields'], static fn ( array $field ): bool => ! in_array( $field['key'], $catalog_keys, true ) ) );
		$name_prefix = 'blocks[' . $index . ']';
		mobishop_render_page_fields( $name_prefix, $section_fields, $settings, 'mobishop-builder-field' );
		mobishop_render_page_fields( $name_prefix, $catalog_fields, $settings, 'mobishop-builder-field' );
	}

	/**
	 * Queries WooCommerce products for the selected source.
	 *
	 * @param array<string, mixed> $settings Sanitized settings.
	 *
	 * @return array<int, WC_Product>
	 */
	private function query_products( array $settings ): array {
		$args = array(
			'status' => 'publish',
			'limit'  => 'all' === $settings['limit'] ? 20 : $settings['limit'],
			'return' => 'objects',
		);

		switch ( $settings['source'] ) {
			case 'featured':
				$args['featured'] = true;
				break;

			case 'on_sale':
				$product_ids = function_exists( 'wc_get_product_ids_on_sale' )
					? array_values( array_unique( array_filter( array_map( 'absint', wc_get_product_ids_on_sale() ) ) ) )
					: array();

				if ( empty( $product_ids ) ) {
					return array();
				}

				$args['include'] = $product_ids;
				break;

			case 'best_selling':
				$args['meta_key'] = 'total_sales';
				$args['orderby']  = 'meta_value_num';
				$args['order']    = 'DESC';
				break;

			case 'top_rated':
				$args['meta_key'] = '_wc_average_rating';
				$args['orderby']  = 'meta_value_num';
				$args['order']    = 'DESC';
				break;

			case 'random':
				$args['orderby'] = 'rand';
				break;

			case 'category':
				$term = get_term( $settings['category_id'], 'product_cat' );

				if ( is_wp_error( $term ) || ! $term instanceof WP_Term ) {
					return array();
				}

				$args['category'] = array( $term->slug );
				break;

			case 'brand':
				$brand = $this->selected_brand( $settings );
				if ( null === $brand ) { return array(); }
				$args['tax_query'] = array( array( 'taxonomy' => $brand['taxonomy'], 'field' => 'term_id', 'terms' => array( $settings['brand_id'] ), 'operator' => 'IN' ) );
				$args['orderby'] = 'date';
				$args['order'] = 'DESC';
				break;

			case 'manual':
				$product_ids = array_values(
					array_filter(
						array_map( 'absint', explode( ',', $settings['product_ids'] ) )
					)
				);

				if ( empty( $product_ids ) ) {
					return array();
				}

				$args['include'] = $product_ids;
				$args['orderby'] = 'include';
				break;

			case 'latest':
			default:
				$args['orderby'] = 'date';
				$args['order']   = 'DESC';
				break;
		}

		$products = wc_get_products( $args );

		if ( ! is_array( $products ) ) {
			return array();
		}

		return array_values(
			array_filter(
				$products,
				static fn ( $product ): bool => $product instanceof WC_Product
			)
		);
	}

	/** A missing taxonomy or term never becomes an unfiltered product request. */
	private function selected_brand( array $settings ): ?array {
		if ( ( $settings['brand_id'] ?? 0 ) <= 0 || ! function_exists( 'taxonomy_exists' ) || ! function_exists( 'get_term' ) ) { return null; }
		foreach ( array( 'product_brand', 'pwb-brand', 'yith_product_brand' ) as $taxonomy ) {
			if ( ! taxonomy_exists( $taxonomy ) ) { continue; }
			$term = get_term( $settings['brand_id'], $taxonomy );
			return ! is_wp_error( $term ) && $term instanceof WP_Term ? array( 'taxonomy' => $taxonomy, 'term' => $term ) : null;
		}
		return null;
	}

	/**
	 * Returns the main and gallery thumbnails used by card swiping.
	 *
	 * @return array<int,string>
	 */
	private function get_product_image_urls( WC_Product $product ): array {
		$gallery_ids = method_exists( $product, 'get_gallery_image_ids' )
			? (array) $product->get_gallery_image_ids()
			: array();
		$ids = array_merge( array( $product->get_image_id() ), $gallery_ids );
		$urls = array();
		foreach ( array_unique( array_filter( array_map( 'absint', $ids ) ) ) as $image_id ) {
			$url = esc_url_raw( (string) wp_get_attachment_image_url( $image_id, 'woocommerce_thumbnail' ) );
			if ( '' !== $url ) { $urls[] = $url; }
		}
		return $urls;
	}

	/**
	 * Returns a product thumbnail or the WooCommerce placeholder.
	 *
	 * @param WC_Product $product Product object.
	 *
	 * @return string
	 */
	private function get_product_image_url( WC_Product $product ): string {
		$image_id  = $product->get_image_id();
		$image_url = $image_id
			? wp_get_attachment_image_url( $image_id, 'woocommerce_thumbnail' )
			: '';

		if ( ! $image_url && function_exists( 'wc_placeholder_img_src' ) ) {
			$image_url = wc_placeholder_img_src( 'woocommerce_thumbnail' );
		}

		$image_url = esc_url_raw(
			(string) $image_url,
			array( 'http', 'https' )
		);

		return '' !== (string) wp_parse_url( $image_url, PHP_URL_HOST )
			? $image_url
			: '';
	}

	/**
	 * Builds the explicit or automatic View All action.
	 *
	 * @param array<string, mixed> $settings Sanitized settings.
	 *
	 * @return array<string, string>|null
	 */
	private function get_view_all_action( array $settings ): ?array {
		$action = $this->build_action(
			$settings['action_type'],
			$settings['action_value']
		);

		if ( null !== $action ) {
			return $action;
		}

		if ( 'category' === $settings['source'] && 0 < $settings['category_id'] ) {
			return $this->build_action( 'category', (string) $settings['category_id'] );
		}
		if ( 'brand' === $settings['source'] && 0 < $settings['brand_id'] ) {
			return $this->build_action( 'brand', (string) $settings['brand_id'] );
		}

		return $this->build_action( 'collection', $settings['source'] );
	}
}
