<?php
/**
 * Quick Links Home Builder block.
 *
 * @package MobiShop
 */

defined( 'ABSPATH' ) || exit;

if ( class_exists( 'MobiShop_Quick_Links_Block', false ) ) {
	return;
}

/** Displays manually curated image shortcuts in a grid or horizontal row. */
final class MobiShop_Quick_Links_Block extends MobiShop_Block {

	public function get_type(): string {
		return 'quick_links';
	}

	public function get_label(): string {
		return __( 'Quick Links', 'mobi2app-connector' );
	}

	public function get_icon(): string {
		return 'dashicons-admin-links';
	}

	public function get_description(): string {
		return __( 'Image or icon shortcuts for categories, collections, searches, products, brands, or URLs.', 'mobi2app-connector' );
	}

	/** @return array<string,mixed> */
	public function get_default_settings(): array {
		return array(
			'title'       => '',
			'subtitle'    => '',
			'layout'      => 'carousel',
			'columns'     => 4,
			'image_shape' => 'circle',
			'item_size'   => 76,
			'gap'         => 12,
			'show_labels' => true,
			'label_color' => '#1F2933',
			'label_size'  => 13,
			'show_arrows' => false,
			'arrow_style' => 'circle',
			'arrow_position' => 'sides',
			'arrow_placement' => 'inside',
			'arrow_gap' => '',
			'arrow_size' => 22,
			'arrow_color' => '#1F2933',
			'arrow_background' => '#FFFFFF',
			'show_dots' => false,
			'auto_play' => false,
			'interval_ms' => 4500,
			'loop' => true,
			'items'       => array(),
		);
	}

	public function get_instance_default_settings( array $settings ): array {
		$defaults = $this->get_default_settings();
		if ( ! array_key_exists( 'arrow_placement', $settings ) ) {
			$defaults['arrow_placement'] = in_array( $settings['arrow_position'] ?? '', array( 'top', 'bottom' ), true ) ? 'outside' : 'inside';
		}
		return $defaults;
	}

	/** @param array<string,mixed> $settings Raw settings. @return array<string,mixed> */
	public function sanitize_settings( array $settings ): array {
		$layout = sanitize_key( (string) ( $settings['layout'] ?? 'carousel' ) );
		$shape  = sanitize_key( (string) ( $settings['image_shape'] ?? 'circle' ) );
		$layout = in_array( $layout, array( 'carousel', 'grid', 'service' ), true ) ? $layout : 'carousel';
		$shape  = in_array( $shape, array( 'circle', 'rounded', 'square' ), true ) ? $shape : 'circle';
		$items  = isset( $settings['items'] ) && is_array( $settings['items'] ) ? $settings['items'] : array();
		$clean  = array();

		foreach ( $items as $item_index => $item ) {
			if ( ! is_array( $item ) ) {
				continue;
			}

			$image_url = $this->sanitize_http_url( $item['image_url'] ?? '' );
			$label     = sanitize_text_field( (string) ( $item['label'] ?? '' ) );

			if ( '' === $image_url || '' === $label ) {
				continue;
			}

			$action_type = sanitize_key( (string) ( $item['action_type'] ?? '' ) );
			if ( ! in_array( $action_type, array( '', 'product', 'category', 'collection', 'brand', 'brands', 'search', 'external' ), true ) ) {
				$action_type = '';
			}
			$item_id = sanitize_key( (string) ( $item['id'] ?? '' ) );
			if ( '' === $item_id ) {
				$item_id = 'quick_link_' . ( absint( $item_index ) + 1 );
			}

			$clean[] = array(
				'id'           => $item_id,
				'image_url'    => $image_url,
				'label'        => $label,
				'subtitle'     => sanitize_text_field( (string) ( $item['subtitle'] ?? '' ) ),
				'action_type'  => $action_type,
				'action_value' => 'external' === $action_type
					? $this->sanitize_http_url( $item['action_value'] ?? '' )
					: sanitize_text_field( (string) ( $item['action_value'] ?? '' ) ),
			);
		}

		return array_merge( $this->arrow_gap_settings( $settings ), array(
			'title'       => sanitize_text_field( (string) ( $settings['title'] ?? '' ) ),
			'subtitle'    => sanitize_textarea_field( (string) ( $settings['subtitle'] ?? '' ) ),
			'layout'      => $layout,
			'columns'     => max( 2, min( 6, absint( $settings['columns'] ?? 4 ) ) ),
			'image_shape' => $shape,
			'item_size'   => max( 48, min( 140, absint( $settings['item_size'] ?? 76 ) ) ),
			'gap'         => max( 0, min( 32, (float) ( $settings['gap'] ?? 12 ) ) ),
			'show_labels' => ! empty( $settings['show_labels'] ),
			'label_color' => sanitize_hex_color( $settings['label_color'] ?? '' ) ?: '#1F2933',
			'label_size'  => max( 10, min( 22, absint( $settings['label_size'] ?? 13 ) ) ),
			'label_weight' => max( 400, min( 700, absint( $settings['label_weight'] ?? 700 ) ) ),
			'show_arrows' => ! empty( $settings['show_arrows'] ),
			'arrow_style' => in_array( $settings['arrow_style'] ?? '', array( 'circle', 'rounded', 'plain' ), true ) ? $settings['arrow_style'] : 'circle',
			'arrow_position' => in_array( $settings['arrow_position'] ?? '', array( 'sides', 'top', 'bottom' ), true ) ? $settings['arrow_position'] : 'sides',
			'arrow_placement' => in_array( $settings['arrow_placement'] ?? '', array( 'inside', 'outside' ), true ) ? $settings['arrow_placement'] : ( in_array( $settings['arrow_position'] ?? '', array( 'top', 'bottom' ), true ) ? 'outside' : 'inside' ),
			'arrow_size' => max( 16, min( 32, (float) ( $settings['arrow_size'] ?? 22 ) ) ),
			'arrow_color' => sanitize_hex_color( $settings['arrow_color'] ?? '' ) ?: '#1F2933',
			'arrow_background' => sanitize_hex_color( $settings['arrow_background'] ?? '' ) ?: '#FFFFFF',
			'show_dots' => ! empty( $settings['show_dots'] ),
			'auto_play' => ! empty( $settings['auto_play'] ),
			'interval_ms' => max( 2000, min( 15000, absint( $settings['interval_ms'] ?? 4500 ) ) ),
			'loop' => array_key_exists( 'loop', $settings ) ? ! empty( $settings['loop'] ) : true,
			'items'       => $clean,
		) );
	}

	/** @param array<string,mixed> $settings Settings. @return array<string,mixed>|null */
	public function build_api_data( array $settings ): ?array {
		$settings['arrow_placement'] = $settings['arrow_placement'] ?? ( in_array( $settings['arrow_position'] ?? '', array( 'top', 'bottom' ), true ) ? 'outside' : 'inside' );
		$settings = $this->sanitize_settings( wp_parse_args( $settings, $this->get_default_settings() ) );

		if ( empty( $settings['items'] ) ) {
			return null;
		}

		$items = array();
		foreach ( $settings['items'] as $item ) {
			$items[] = array(
				'id'        => $item['id'],
				'image_url' => $item['image_url'],
				'label'     => $item['label'],
				'subtitle'  => '' !== $item['subtitle'] ? $item['subtitle'] : null,
				'action'    => $this->build_action( $item['action_type'], $item['action_value'] ),
			);
		}

		return array_merge( $this->arrow_gap_settings( $settings ), array(
			'title'       => $settings['title'],
			'subtitle'    => $settings['subtitle'],
			'layout'      => $settings['layout'],
			'columns'     => $settings['columns'],
			'image_shape' => $settings['image_shape'],
			'item_size'   => $settings['item_size'],
			'gap'         => $settings['gap'],
			'show_labels' => $settings['show_labels'],
			'label_color' => $settings['label_color'],
			'label_size'  => $settings['label_size'],
			'label_weight' => $settings['label_weight'],
			'show_arrows' => $settings['show_arrows'],
			'arrow_style' => $settings['arrow_style'],
			'arrow_position' => $settings['arrow_position'],
			'arrow_placement' => $settings['arrow_placement'],
			'arrow_size' => $settings['arrow_size'],
			'arrow_color' => $settings['arrow_color'],
			'arrow_background' => $settings['arrow_background'],
			'show_dots' => $settings['show_dots'],
			'auto_play' => $settings['auto_play'],
			'interval_ms' => $settings['interval_ms'],
			'loop' => $settings['loop'],
			'items'       => $items,
		) );
	}

	/** @param int $index Block index. @param array<string,mixed> $settings Settings. */
	public function render_settings( int $index, array $settings ): void {
		$settings['arrow_placement'] = $settings['arrow_placement'] ?? ( in_array( $settings['arrow_position'] ?? '', array( 'top', 'bottom' ), true ) ? 'outside' : 'inside' );
		$settings = wp_parse_args( $settings, $this->get_default_settings() );
		$items    = isset( $settings['items'] ) && is_array( $settings['items'] ) ? array_values( $settings['items'] ) : array();
		if ( empty( $items ) ) {
			$items[] = $this->empty_item();
		}
		?>
		<div class="mobishop-builder-grid">
			<div class="mobishop-builder-field"><label><?php esc_html_e( 'Title', 'mobi2app-connector' ); ?></label><input type="text" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][title]" value="<?php echo esc_attr( (string) $settings['title'] ); ?>"></div>
			<div class="mobishop-builder-field"><label><?php esc_html_e( 'Subtitle', 'mobi2app-connector' ); ?></label><input type="text" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][subtitle]" value="<?php echo esc_attr( (string) $settings['subtitle'] ); ?>"></div>
			<div class="mobishop-builder-field"><label><?php esc_html_e( 'Layout', 'mobi2app-connector' ); ?></label><select name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][layout]"><option value="carousel" <?php selected( 'carousel', $settings['layout'] ); ?>><?php esc_html_e( 'Horizontal row', 'mobi2app-connector' ); ?></option><option value="grid" <?php selected( 'grid', $settings['layout'] ); ?>><?php esc_html_e( 'Grid', 'mobi2app-connector' ); ?></option><option value="service" <?php selected( 'service', $settings['layout'] ); ?>><?php esc_html_e( 'Service actions', 'mobi2app-connector' ); ?></option></select></div>
			<div class="mobishop-builder-field"><label><?php esc_html_e( 'Columns', 'mobi2app-connector' ); ?></label><input type="number" min="2" max="6" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][columns]" value="<?php echo esc_attr( (string) $settings['columns'] ); ?>"></div>
			<div class="mobishop-builder-field"><label><?php esc_html_e( 'Image Shape', 'mobi2app-connector' ); ?></label><select name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][image_shape]"><option value="circle" <?php selected( 'circle', $settings['image_shape'] ); ?>><?php esc_html_e( 'Circle', 'mobi2app-connector' ); ?></option><option value="rounded" <?php selected( 'rounded', $settings['image_shape'] ); ?>><?php esc_html_e( 'Rounded', 'mobi2app-connector' ); ?></option><option value="square" <?php selected( 'square', $settings['image_shape'] ); ?>><?php esc_html_e( 'Square', 'mobi2app-connector' ); ?></option></select></div>
			<div class="mobishop-builder-field"><label><?php esc_html_e( 'Image Size', 'mobi2app-connector' ); ?></label><input type="number" min="48" max="140" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][item_size]" value="<?php echo esc_attr( (string) $settings['item_size'] ); ?>"></div>
			<div class="mobishop-builder-field"><label><?php esc_html_e( 'Gap', 'mobi2app-connector' ); ?></label><input type="number" min="0" max="32" step="0.1" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][gap]" value="<?php echo esc_attr( (string) $settings['gap'] ); ?>"></div>
			<div class="mobishop-builder-field"><label><?php esc_html_e( 'Label Size', 'mobi2app-connector' ); ?></label><input type="number" min="10" max="22" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][label_size]" value="<?php echo esc_attr( (string) $settings['label_size'] ); ?>"></div>
            <input type="hidden" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][label_weight]" value="<?php echo esc_attr( (string) $settings['label_weight'] ); ?>">
			<div class="mobishop-builder-field"><label><?php esc_html_e( 'Label Color', 'mobi2app-connector' ); ?></label><input type="color" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][label_color]" value="<?php echo esc_attr( (string) $settings['label_color'] ); ?>"></div>
			<div class="mobishop-builder-field"><label><input type="checkbox" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][show_labels]" value="1" <?php checked( true, ! empty( $settings['show_labels'] ) ); ?>> <?php esc_html_e( 'Show Labels', 'mobi2app-connector' ); ?></label></div>
		</div>
		<div class="mobishop-quick-carousel-controls" data-quick-carousel-controls>
			<h4><?php esc_html_e( 'Row navigation', 'mobi2app-connector' ); ?></h4>
			<p><?php esc_html_e( 'Arrows and automatic scrolling appear when there are more links than visible columns.', 'mobi2app-connector' ); ?></p>
			<div class="mobishop-builder-grid">
				<div class="mobishop-builder-field"><label><input type="checkbox" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][show_arrows]" value="1" <?php checked( true, ! empty( $settings['show_arrows'] ) ); ?>> <?php esc_html_e( 'Show arrows', 'mobi2app-connector' ); ?></label></div>
				<div class="mobishop-builder-field"><label><input type="checkbox" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][show_dots]" value="1" <?php checked( true, ! empty( $settings['show_dots'] ) ); ?>> <?php esc_html_e( 'Show page dots', 'mobi2app-connector' ); ?></label></div>
				<div class="mobishop-builder-field"><label><input type="checkbox" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][auto_play]" value="1" <?php checked( true, ! empty( $settings['auto_play'] ) ); ?>> <?php esc_html_e( 'Auto scroll', 'mobi2app-connector' ); ?></label></div>
				<div class="mobishop-builder-field"><label><input type="checkbox" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][loop]" value="1" <?php checked( true, ! empty( $settings['loop'] ) ); ?>> <?php esc_html_e( 'Loop at the end', 'mobi2app-connector' ); ?></label></div>
				<div class="mobishop-builder-field" data-quick-arrow-field><label><?php esc_html_e( 'Arrow style', 'mobi2app-connector' ); ?></label><select name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][arrow_style]">
				<?php foreach ( array( 'circle' => __( 'Circle', 'mobi2app-connector' ), 'rounded' => __( 'Rounded square', 'mobi2app-connector' ), 'plain' => __( 'Plain', 'mobi2app-connector' ) ) as $value => $label ) : ?>
				<option value="<?php echo esc_attr( $value ); ?>" <?php selected( $value, $settings['arrow_style'] ); ?>><?php echo esc_html( $label ); ?></option>
				<?php endforeach; ?></select></div>
				<div class="mobishop-builder-field" data-quick-arrow-field><label><?php esc_html_e( 'Arrow position', 'mobi2app-connector' ); ?></label><select name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][arrow_position]">
				<?php foreach ( array( 'sides' => __( 'Sides', 'mobi2app-connector' ), 'top' => __( 'Top', 'mobi2app-connector' ), 'bottom' => __( 'Bottom', 'mobi2app-connector' ) ) as $value => $label ) : ?>
				<option value="<?php echo esc_attr( $value ); ?>" <?php selected( $value, $settings['arrow_position'] ); ?>><?php echo esc_html( $label ); ?></option>
				<?php endforeach; ?></select></div>
				<div class="mobishop-builder-field" data-quick-arrow-field><label><?php esc_html_e( 'Arrow placement', 'mobi2app-connector' ); ?></label><select name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][arrow_placement]">
				<?php foreach ( array( 'inside' => __( 'Inside card', 'mobi2app-connector' ), 'outside' => __( 'Outside card', 'mobi2app-connector' ) ) as $value => $label ) : ?>
				<option value="<?php echo esc_attr( $value ); ?>" <?php selected( $value, $settings['arrow_placement'] ); ?>><?php echo esc_html( $label ); ?></option>
				<?php endforeach; ?></select></div>
				<div class="mobishop-builder-field" data-quick-arrow-field><label><?php esc_html_e( 'Arrow spacing', 'mobi2app-connector' ); ?></label><input type="number" min="0" max="24" step="any" placeholder="<?php echo esc_attr( __( 'Auto', 'mobi2app-connector' ) ); ?>" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][arrow_gap]" value="<?php echo esc_attr( (string) ( $settings['arrow_gap'] ?? '' ) ); ?>"></div>
				<div class="mobishop-builder-field" data-quick-arrow-field><label><?php esc_html_e( 'Arrow size', 'mobi2app-connector' ); ?></label><input type="number" required min="16" max="32" step="any" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][arrow_size]" value="<?php echo esc_attr( (string) $settings['arrow_size'] ); ?>"></div>
				<div class="mobishop-builder-field" data-quick-arrow-field><label><?php esc_html_e( 'Arrow and dots color', 'mobi2app-connector' ); ?></label><input type="color"  name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][arrow_color]" value="<?php echo esc_attr( (string) $settings['arrow_color'] ); ?>"></div>
				<div class="mobishop-builder-field" data-quick-arrow-field><label><?php esc_html_e( 'Arrow background', 'mobi2app-connector' ); ?></label><input type="color"  name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][arrow_background]" value="<?php echo esc_attr( (string) $settings['arrow_background'] ); ?>"></div>
				<div class="mobishop-builder-field" data-quick-autoplay-field><label><?php esc_html_e( 'Auto scroll interval (ms)', 'mobi2app-connector' ); ?></label><input type="number" required min="2000" max="15000" step="1" name="blocks[<?php echo esc_attr( (string) $index ); ?>][settings][interval_ms]" value="<?php echo esc_attr( (string) $settings['interval_ms'] ); ?>"></div>
			</div>
			<small><?php esc_html_e( 'Auto scroll pauses while browsing or touching the row and respects reduced motion settings.', 'mobi2app-connector' ); ?></small>
		</div>
		<div class="mobishop-repeatable-items mobishop-quick-link-items">
			<?php foreach ( $items as $item_index => $item ) : $this->render_item( $index, $item_index, $item ); endforeach; ?>
		</div>
		<p><button type="button" class="button mobishop-add-repeatable-item"><?php esc_html_e( 'Add Quick Link', 'mobi2app-connector' ); ?></button></p>
		<script type="text/html" class="tmpl-mobishop-repeatable-item"><?php $this->render_item( $index, '__ITEM_INDEX__', $this->empty_item() ); ?></script>
		<?php
	}

	/** @return array<string,mixed> */
	private function empty_item(): array {
		return array( 'id' => '', 'image_url' => '', 'label' => '', 'subtitle' => '', 'action_type' => '', 'action_value' => '' );
	}

	/** @param int $block_index Block index. @param int|string $item_index Item index. @param array<string,mixed> $item Item. */
	private function render_item( int $block_index, $item_index, array $item ): void {
		$item = wp_parse_args( $item, $this->empty_item() );
		?>
		<div class="mobishop-repeatable-item">
			<div class="mobishop-hero-block-item__header"><strong><?php esc_html_e( 'Quick Link', 'mobi2app-connector' ); ?></strong><button type="button" class="button-link-delete mobishop-remove-repeatable-item"><?php esc_html_e( 'Remove', 'mobi2app-connector' ); ?></button></div>
			<input type="hidden" name="blocks[<?php echo esc_attr( (string) $block_index ); ?>][settings][items][<?php echo esc_attr( (string) $item_index ); ?>][id]" value="<?php echo esc_attr( (string) $item['id'] ); ?>">
			<div class="mobishop-builder-grid">
				<div class="mobishop-builder-field mobishop-builder-field--full mobishop-builder-field--media"><label><?php esc_html_e( 'Image', 'mobi2app-connector' ); ?></label><div class="mobishop-builder-media-field"><input type="url" class="mobishop-media-url" name="blocks[<?php echo esc_attr( (string) $block_index ); ?>][settings][items][<?php echo esc_attr( (string) $item_index ); ?>][image_url]" value="<?php echo esc_attr( (string) $item['image_url'] ); ?>"><button type="button" class="button mobishop-select-media"><?php esc_html_e( 'Select Image', 'mobi2app-connector' ); ?></button></div><img class="mobishop-media-preview" src="<?php echo esc_url( (string) $item['image_url'] ); ?>" alt="" <?php echo empty( $item['image_url'] ) ? 'hidden' : ''; ?>></div>
				<div class="mobishop-builder-field"><label><?php esc_html_e( 'Label', 'mobi2app-connector' ); ?></label><input type="text" name="blocks[<?php echo esc_attr( (string) $block_index ); ?>][settings][items][<?php echo esc_attr( (string) $item_index ); ?>][label]" value="<?php echo esc_attr( (string) $item['label'] ); ?>"></div>
				<div class="mobishop-builder-field"><label><?php esc_html_e( 'Subtitle', 'mobi2app-connector' ); ?></label><input type="text" name="blocks[<?php echo esc_attr( (string) $block_index ); ?>][settings][items][<?php echo esc_attr( (string) $item_index ); ?>][subtitle]" value="<?php echo esc_attr( (string) $item['subtitle'] ); ?>"></div>
				<div class="mobishop-builder-field"><label><?php esc_html_e( 'Action Type', 'mobi2app-connector' ); ?></label><?php $this->render_action_select( $block_index, $item_index, (string) $item['action_type'] ); ?></div>
				<div class="mobishop-builder-field"><label><?php esc_html_e( 'Action Value', 'mobi2app-connector' ); ?></label><input type="text" name="blocks[<?php echo esc_attr( (string) $block_index ); ?>][settings][items][<?php echo esc_attr( (string) $item_index ); ?>][action_value]" value="<?php echo esc_attr( (string) $item['action_value'] ); ?>"></div>
			</div>
		</div>
		<?php
	}

	private function render_action_select( int $block_index, $item_index, string $selected ): void {
		$actions = array( '' => __( 'No Action', 'mobi2app-connector' ), 'category' => __( 'Category', 'mobi2app-connector' ), 'collection' => __( 'Collection', 'mobi2app-connector' ), 'product' => __( 'Product', 'mobi2app-connector' ), 'brand' => __( 'Brand', 'mobi2app-connector' ), 'brands' => __( 'All Brands', 'mobi2app-connector' ), 'search' => __( 'Search', 'mobi2app-connector' ), 'external' => __( 'External URL', 'mobi2app-connector' ) );
		?><select name="blocks[<?php echo esc_attr( (string) $block_index ); ?>][settings][items][<?php echo esc_attr( (string) $item_index ); ?>][action_type]"><?php foreach ( $actions as $value => $label ) : ?><option value="<?php echo esc_attr( $value ); ?>" <?php selected( $value, $selected ); ?>><?php echo esc_html( $label ); ?></option><?php endforeach; ?></select><?php
	}
}
