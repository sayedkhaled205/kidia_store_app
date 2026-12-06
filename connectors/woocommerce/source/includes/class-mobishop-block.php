<?php
/**
 * Base Home Builder block.
 *
 * @package MobiShop
 */

defined( 'ABSPATH' ) || exit;

if ( class_exists( 'MobiShop_Block', false ) ) {
	return;
}

/**
 * Base class for every Home Builder block.
 */
abstract class MobiShop_Block {

	/**
	 * Unique block type.
	 *
	 * Example: image_banner, product_carousel.
	 *
	 * @return string
	 */
	abstract public function get_type(): string;

	/**
	 * Block display name inside the Builder.
	 *
	 * @return string
	 */
	abstract public function get_label(): string;

	/**
	 * WordPress Dashicon class.
	 *
	 * @return string
	 */
	public function get_icon(): string {
		return 'dashicons-screenoptions';
	}

	/**
	 * Short block description.
	 *
	 * @return string
	 */
	public function get_description(): string {
		return '';
	}

	/**
	 * Returns default block settings.
	 *
	 * @return array<string, mixed>
	 */
	public function get_default_settings(): array {
		return array();
	}

	/**
	 * Defaults for an existing saved instance, before any merge adds new keys.
	 * New instances still use get_default_settings().
	 *
	 * @param array<string, mixed> $settings Raw saved settings.
	 * @return array<string, mixed>
	 */
	public function get_instance_default_settings( array $settings ): array {
		return $this->get_default_settings();
	}

	/**
	 * Sanitizes submitted settings.
	 *
	 * Child blocks may override this method.
	 *
	 * @param array<string, mixed> $settings Submitted settings.
	 *
	 * @return array<string, mixed>
	 */
	public function sanitize_settings(
		array $settings
	): array {
		return $this->sanitize_value_array(
			$settings
		);
	}

	/**
	 * Builds the block data returned by the REST API.
	 *
	 * @param array<string, mixed> $settings Saved settings.
	 *
	 * @return array<string, mixed>|null
	 */
	abstract public function build_api_data(
		array $settings
	): ?array;

	/**
	 * Renders the block settings inside Home Builder.
	 *
	 * @param int                  $index    Block index.
	 * @param array<string, mixed> $settings Saved settings.
	 *
	 * @return void
	 */
	abstract public function render_settings(
		int $index,
		array $settings
	): void;

	/**
	 * Creates a new block instance.
	 *
	 * @param int $order Block order.
	 *
	 * @return array<string, mixed>
	 */
	public function create_instance(
		int $order = 1
	): array {
		return array(
			'id'       => $this->generate_instance_id(),
			'type'     => $this->get_type(),
			'enabled'  => true,
			'order'    => max( 1, $order ),
			'settings' => array_merge(
				$this->get_presentation_defaults(),
				$this->get_default_settings()
			),
		);
	}

	/**
	 * Normalizes a saved block instance.
	 *
	 * @param array<string, mixed> $block Raw saved block.
	 * @param int                  $order Block order.
	 *
	 * @return array<string, mixed>
	 */
	public function normalize_instance(
		array $block,
		int $order
	): array {
		$id = isset( $block['id'] )
			? sanitize_key(
				(string) $block['id']
			)
			: '';

		if ( empty( $id ) ) {
			$id = $this->generate_instance_id();
		}

		$settings = isset( $block['settings'] )
			&& is_array( $block['settings'] )
				? $block['settings']
				: array();

		$settings = array_merge(
			$this->sanitize_presentation_settings( $settings ),
			$this->sanitize_heading_translations( $settings ),
			wp_parse_args(
				$this->sanitize_settings( $settings ),
				$this->get_instance_default_settings( $settings )
			)
		);

		return array(
			'id'       => $id,
			'type'     => $this->get_type(),
			'enabled'  => ! empty( $block['enabled'] ),
			'order'    => max( 1, $order ),
			'settings' => $settings,
		);
	}

	/**
	 * Builds the complete REST API block structure.
	 *
	 * @param array<string, mixed> $instance Saved block instance.
	 *
	 * @return array<string, mixed>|null
	 */
	public function build_api_block(
		array $instance
	): ?array {
		if ( empty( $instance['enabled'] ) ) {
			return null;
		}

		$settings = isset( $instance['settings'] )
			&& is_array( $instance['settings'] )
				? $instance['settings']
				: array();

		$data = $this->build_api_data(
			wp_parse_args(
				$settings,
				$this->get_instance_default_settings( $settings )
			)
		);

		if ( null === $data ) {
			return null;
		}

		$data = array_merge( $data, $this->sanitize_heading_translations( $settings ) );

		$presentation = $this->sanitize_presentation_settings( $settings );
		$data['presentation'] = array(
			'margin_top'        => $presentation['margin_top'],
			'margin_bottom'     => $presentation['margin_bottom'],
			'space_up'          => $presentation['space_up'],
			'space_down'        => $presentation['space_down'],
			'margin_horizontal' => $presentation['margin_horizontal'],
			'padding_vertical'   => $presentation['padding_vertical'],
			'padding_horizontal' => $presentation['padding_horizontal'],
			'background_color'  => $presentation['block_background'],
			'block_radius'      => $presentation['block_radius'],
			'content_scale'     => $presentation['content_scale'],
		);

		$id = isset( $instance['id'] )
			? sanitize_key(
				(string) $instance['id']
			)
			: $this->generate_instance_id();

		return array(
			'id'      => $id,
			'type'    => $this->get_type(),
			'enabled' => true,
			'data'    => $data,
		);
	}

	/**
	 * Shared responsive presentation defaults available to every block.
	 *
	 * @return array<string, mixed>
	 */
	public function get_presentation_defaults(): array {
		return array(
			'margin_top'        => 0,
			'margin_bottom'     => 0,
			'space_up'          => 0,
			'space_down'        => 0,
			'margin_horizontal' => 0,
			'padding_vertical'   => 0,
			'padding_horizontal' => 0,
			'block_background'  => '',
			'block_radius'      => 0,
			'content_scale'     => 100,
		);
	}

	/** Keep optional language headings alongside legacy scalar defaults. */
	protected function sanitize_heading_translations( array $settings ): array {
		$result = array();
		foreach ( array( 'title_ar', 'title_en', 'subtitle_ar', 'subtitle_en' ) as $key ) {
			if ( isset( $settings[ $key ] ) && is_string( $settings[ $key ] ) ) {
				$value = sanitize_text_field( $settings[ $key ] );
				if ( function_exists( 'mb_substr' ) ) {
					$value = mb_substr( $value, 0, 2000, 'UTF-8' );
				} elseif ( preg_match( '/^.{0,2000}/us', $value, $match ) ) {
					$value = $match[0];
				} else {
					$value = '';
				}
				$result[ $key ] = $value;
			}
		}
		return $result;
	}

	/** Shared bilingual controls; saved presence preserves intentional empty values. */
	public function render_heading_translations( int $index, array $settings ): void {
		$defaults = $this->get_default_settings();
		$labels = array( 'title' => __( 'Title', 'mobishop' ), 'subtitle' => __( 'Subtitle', 'mobishop' ) );
		foreach ( $labels as $field => $label ) {
			if ( ! array_key_exists( $field, $defaults ) ) {
				continue;
			}
			foreach ( array( 'ar' => __( 'Arabic', 'mobishop' ), 'en' => __( 'English', 'mobishop' ) ) as $locale => $language ) {
				$key = $field . '_' . $locale;
				$name = 'blocks[' . $index . '][settings][' . $key . ']';
				?>
				<div class="mobishop-builder-field">
					<label><?php echo esc_html( $label . ' — ' . $language ); ?>
						<input type="text" maxlength="2000" dir="<?php echo 'ar' === $locale ? 'rtl' : 'ltr'; ?>" name="<?php echo esc_attr( $name ); ?>" data-kidia-heading-saved="<?php echo array_key_exists( $key, $settings ) ? '1' : '0'; ?>" value="<?php echo esc_attr( $settings[ $key ] ?? '' ); ?>">
					</label>
				</div>
				<?php
			}
		}
	}

	/**
	 * Sanitizes the shared responsive presentation settings.
	 *
	 * @param array<string, mixed> $settings Submitted settings.
	 *
	 * @return array<string, mixed>
	 */
	protected function sanitize_presentation_settings( array $settings ): array {
		return array(
			'margin_top'        => min( 80, max( 0, absint( $settings['margin_top'] ?? 0 ) ) ),
			'margin_bottom'     => min( 80, max( 0, absint( $settings['margin_bottom'] ?? 0 ) ) ),
			'space_up'          => min( 80, max( 0, absint( $settings['space_up'] ?? $settings['padding_vertical'] ?? 0 ) ) ),
			'space_down'        => min( 80, max( 0, absint( $settings['space_down'] ?? $settings['padding_vertical'] ?? 0 ) ) ),
			'margin_horizontal' => min( 40, max( 0, absint( $settings['margin_horizontal'] ?? 0 ) ) ),
			'padding_vertical'   => min( 40, max( 0, absint( $settings['padding_vertical'] ?? 0 ) ) ),
			'padding_horizontal' => min( 40, max( 0, absint( $settings['padding_horizontal'] ?? 0 ) ) ),
			'block_background'  => sanitize_hex_color( $settings['block_background'] ?? '' ) ?: '',
			'block_radius'      => min( 50, max( 0, absint( $settings['block_radius'] ?? 0 ) ) ),
			'content_scale'     => min( 120, max( 80, absint( $settings['content_scale'] ?? 100 ) ) ),
		);
	}

	/**
	 * Returns block metadata for the Add Element popup.
	 *
	 * @return array<string, mixed>
	 */
	public function get_definition(): array {
		return array(
			'type'        => $this->get_type(),
			'label'       => $this->get_label(),
			'description' => $this->get_description(),
			'icon'        => $this->get_icon(),
			'duplicable'  => true,
		);
	}

	/**
	 * Generates a unique instance ID.
	 *
	 * @return string
	 */
	protected function generate_instance_id(): string {
		$uuid = function_exists( 'wp_generate_uuid4' )
			? wp_generate_uuid4()
			: uniqid( '', true );

		return sanitize_key(
			$this->get_type()
			. '_'
			. str_replace( '-', '', $uuid )
		);
	}

	/**
	 * Sanitizes nested settings arrays.
	 *
	 * @param array<string|int, mixed> $values Raw values.
	 *
	 * @return array<string|int, mixed>
	 */
	protected function sanitize_value_array(
		array $values
	): array {
		$sanitized = array();

		foreach ( $values as $key => $value ) {
			$clean_key = is_string( $key )
				? sanitize_key( $key )
				: absint( $key );

			if ( is_array( $value ) ) {
				$sanitized[ $clean_key ] =
					$this->sanitize_value_array( $value );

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
				&& (
					str_ends_with( $clean_key, '_url' )
					|| 'url' === $clean_key
				)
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

	/**
	 * Sanitizes an absolute public HTTP(S) URL.
	 *
	 * WordPress' esc_url_raw() removes unsafe protocols, but callers that feed
	 * the result to the mobile app also need an absolute host. Keeping that
	 * validation in the shared block base prevents one block from depending on
	 * an undefined helper and keeps media URLs consistent across builders.
	 *
	 * @param mixed $value Raw URL.
	 *
	 * @return string
	 */
	protected function sanitize_http_url( $value ): string {
		$url = esc_url_raw(
			(string) $value,
			array( 'http', 'https' )
		);

		$scheme = strtolower(
			(string) wp_parse_url( $url, PHP_URL_SCHEME )
		);
		$host = (string) wp_parse_url( $url, PHP_URL_HOST );

		if (
			'' === $host
			|| ! in_array( $scheme, array( 'http', 'https' ), true )
		) {
			return '';
		}

		return $url;
	}

	/**
	 * Builds a Flutter navigation action.
	 *
	 * @param mixed $type  Action type.
	 * @param mixed $value Action value.
	 *
	 * @return array<string, string>|null
	 */
	protected function build_action(
		$type,
		$value
	): ?array {
		$type = sanitize_key(
			(string) $type
		);

		$value = trim(
			(string) $value
		);

		// Screens without an entity ID still need a non-empty Flutter action value.
		if ( '' === $value && in_array( $type, array( 'brands', 'support' ), true ) ) {
			$value = 'brands' === $type ? 'all' : 'support';
		}

		$allowed_types = array(
			'product',
			'category',
			'collection',
			'brand',
			'brands',
			'search',
			'external',
			'support',
		);

		if (
			empty( $type )
			|| empty( $value )
			|| ! in_array(
				$type,
				$allowed_types,
				true
			)
		) {
			return null;
		}

		if ( 'external' === $type ) {
			$value = esc_url_raw(
				$value,
				array( 'http', 'https' )
			);
			$scheme = strtolower(
				(string) wp_parse_url( $value, PHP_URL_SCHEME )
			);
			$host = (string) wp_parse_url( $value, PHP_URL_HOST );

			if (
				empty( $value )
				|| '' === $host
				|| ! in_array( $scheme, array( 'http', 'https' ), true )
			) {
				return null;
			}
		} else {
			$value = sanitize_text_field(
				$value
			);
		}

		return array(
			'type'  => $type,
			'value' => $value,
		);
	}

	/** Optional spacing: blank/invalid input retains the native legacy geometry. */
	protected function arrow_gap_settings( array $settings ): array {
		$value = $settings['arrow_gap'] ?? null;
		if ( ! is_int( $value ) && ! is_float( $value ) && ! ( is_string( $value ) && preg_match( '/^-?(?:\d+(?:\.\d+)?|\.\d+)$/D', $value ) ) ) { return array(); }
		$number = (float) $value;
		return is_finite( $number ) && $number >= 0 && $number <= 24 ? array( 'arrow_gap' => $number ) : array();
	}
}
