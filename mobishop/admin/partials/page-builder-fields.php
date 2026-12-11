<?php
/** Original page-builder field controls, shared with Home Product Grid. */
defined( 'ABSPATH' ) || exit;

function mobishop_page_field_section( string $key ): string {
	if ( in_array( $key, array( 'margin_top', 'margin_bottom', 'space_up', 'space_down', 'background_color' ), true ) ) { return 'Section Layout Settings'; }
	if ( 0 === strpos( $key, 'show_' ) || in_array( $key, array( 'sticky', 'enabled' ), true ) ) { return 'Visibility & display'; }
	if ( false !== strpos( $key, 'image' ) || false !== strpos( $key, 'logo' ) || false !== strpos( $key, 'thumbnail' ) ) { return 'Images'; }
	if ( false !== strpos( $key, 'search' ) ) { return 'Search'; }
	if ( false !== strpos( $key, 'cart' ) ) { return 'Cart'; }
	if ( false !== strpos( $key, 'wishlist' ) || false !== strpos( $key, 'like' ) ) { return 'Wishlist & like'; }
	if ( false !== strpos( $key, 'account' ) ) { return 'Account'; }
	if ( false !== strpos( $key, 'share' ) ) { return 'Share'; }
	if ( false !== strpos( $key, 'filter' ) || false !== strpos( $key, 'sort' ) ) { return 'Filters & sorting'; }
	if ( in_array( $key, array( 'source', 'category_id', 'manual_product_ids', 'limit', 'products_per_page' ), true ) ) { return 'Products & data'; }
	if ( false !== strpos( $key, 'color' ) || false !== strpos( $key, 'background' ) || false !== strpos( $key, 'shadow' ) || false !== strpos( $key, 'border' ) ) { return 'Colors & appearance'; }
	if ( false !== strpos( $key, 'size' ) || false !== strpos( $key, 'height' ) || false !== strpos( $key, 'width' ) || false !== strpos( $key, 'radius' ) || false !== strpos( $key, 'gap' ) || false !== strpos( $key, 'padding' ) || false !== strpos( $key, 'margin' ) || in_array( $key, array( 'columns', 'aspect_ratio', 'fit' ), true ) ) { return 'Layout & Spacing'; }
	if ( false !== strpos( $key, 'label' ) || false !== strpos( $key, 'title' ) || false !== strpos( $key, 'text' ) || false !== strpos( $key, 'placeholder' ) ) { return 'Text'; }
	return 'General';
}

function mobishop_render_page_fields( string $name_prefix, array $fields, array $settings, string $extra_field_class = '' ): void {
	$groups = array();
	foreach ( $fields as $field ) {
		if ( 'price_prefix' === $field['key'] ) {
			// Preserve the saved contract value without offering a second currency label.
			?><input type="hidden" name="<?php echo esc_attr( $name_prefix . '[settings][price_prefix]' ); ?>" value="<?php echo esc_attr( (string) ( $settings['price_prefix'] ?? $field['default'] ) ); ?>"><?php
			continue;
		}
		$groups[ mobishop_page_field_section( $field['key'] ) ][] = $field;
	}
	foreach ( $groups as $section => $section_fields ) {
		?><div class="mobishop-settings-section-title"><?php echo esc_html( $section ); ?></div><?php
	foreach ( $section_fields as $field ) {
		$key = $field['key'];
		$value = $settings[ $key ] ?? $field['default'];
		$name = $name_prefix . '[settings][' . $key . ']';
		?>
		<div class="mobishop-page-field<?php echo $extra_field_class ? ' ' . esc_attr( $extra_field_class ) : ''; ?><?php echo 'image' === $field['type'] ? ' mobishop-page-field--image' : ''; ?><?php echo 'Section Layout Settings' === $section ? ' mobishop-section-layout-field' : ''; ?>">
			<label><?php echo esc_html( $field['label'] ); ?></label>
			<?php if ( 'checkbox' === $field['type'] ) : ?>
				<label class="mobishop-page-toggle"><input type="hidden" name="<?php echo esc_attr( $name ); ?>" value="0"><input type="checkbox" name="<?php echo esc_attr( $name ); ?>" value="1" <?php checked( ! empty( $value ) ); ?>><span></span><b><?php esc_html_e( 'Show', 'mobishop' ); ?></b></label>
			<?php elseif ( 'product_position' === $field['type'] ) : ?>
				<div class="mobishop-product-position" role="radiogroup" aria-label="<?php echo esc_attr( $field['label'] ); ?>">
					<div class="mobishop-product-position__image" aria-hidden="true"></div>
					<?php foreach ( $field['options'] as $option_value => $option_label ) : ?>
						<label class="is-<?php echo esc_attr( $option_value ); ?>" title="<?php echo esc_attr( $option_label ); ?>"><input type="radio" name="<?php echo esc_attr( $name ); ?>" value="<?php echo esc_attr( $option_value ); ?>" <?php checked( (string) $value, (string) $option_value ); ?>><span></span></label>
					<?php endforeach; ?>
				</div>
			<?php elseif ( 'select' === $field['type'] ) : ?>
				<select name="<?php echo esc_attr( $name ); ?>"><?php foreach ( $field['options'] as $option_value => $option_label ) : ?><option value="<?php echo esc_attr( $option_value ); ?>" <?php selected( (string) $value, (string) $option_value ); ?>><?php echo esc_html( $option_label ); ?></option><?php endforeach; ?></select>
			<?php elseif ( 'color' === $field['type'] ) : ?>
				<input type="color" name="<?php echo esc_attr( $name ); ?>" value="<?php echo esc_attr( sanitize_hex_color( (string) $value ) ?: (string) $field['default'] ); ?>">
			<?php elseif ( 'recommendation_count' === $field['type'] ) : ?>
				<input type="text" name="<?php echo esc_attr( $name ); ?>" value="<?php echo esc_attr( (string) $value ); ?>" pattern="0*[1-9][0-9]*|[aA][lL][lL]" placeholder="<?php esc_attr_e( 'Number or All', 'mobishop' ); ?>" aria-label="<?php echo esc_attr( $field['label'] ); ?>">
				<small><?php esc_html_e( 'Enter a number or All to load more products as customers browse.', 'mobishop' ); ?></small>
			<?php elseif ( 'number' === $field['type'] ) : ?>
				<input type="number" <?php if ( 'arrow_gap' === $key ) : ?>placeholder="<?php echo esc_attr( __( 'Auto', 'mobishop' ) ); ?>"<?php endif; ?> name="<?php echo esc_attr( $name ); ?>" min="<?php echo esc_attr( (string) $field['min'] ); ?>" max="<?php echo esc_attr( (string) $field['max'] ); ?>" step="<?php echo esc_attr( (string) $field['step'] ); ?>" value="<?php echo esc_attr( (string) $value ); ?>">
			<?php elseif ( 'image' === $field['type'] ) : ?>
				<div class="mobishop-page-media"><input class="mobishop-page-media-url" type="url" name="<?php echo esc_attr( $name ); ?>" value="<?php echo esc_attr( (string) $value ); ?>"><button type="button" class="button mobishop-page-media-choose"><?php esc_html_e( 'Choose image', 'mobishop' ); ?></button></div>
				<img class="mobishop-page-media-preview" src="<?php echo esc_url( (string) $value ); ?>" alt="" <?php echo empty( $value ) ? 'hidden' : ''; ?>>
			<?php elseif ( 'tabs' === $field['type'] ) :
				$tabs = json_decode( (string) $value, true );
				$tabs = is_array( $tabs ) ? $tabs : array();
				$tab_targets = array(
					'overview' => __( 'Overview / product information', 'mobishop' ),
					'variations' => __( 'Variations', 'mobishop' ),
					'description' => __( 'Description', 'mobishop' ),
					'reviews' => __( 'Reviews', 'mobishop' ),
					'recommend' => __( 'Related products', 'mobishop' ),
				);
				?>
				<div class="mobishop-product-tabs-editor">
					<input type="hidden" class="mobishop-product-tabs-json" name="<?php echo esc_attr( $name ); ?>" value="<?php echo esc_attr( (string) $value ); ?>">
					<div class="mobishop-product-tabs-rows">
						<?php foreach ( array_slice( $tabs, 0, 10 ) as $tab ) : ?>
							<div class="mobishop-product-tab-row">
								<input type="text" class="mobishop-product-tab-label" value="<?php echo esc_attr( (string) ( $tab['label'] ?? '' ) ); ?>" placeholder="<?php esc_attr_e( 'Tab label', 'mobishop' ); ?>">
								<select class="mobishop-product-tab-target"><?php foreach ( $tab_targets as $target => $target_label ) : ?><option value="<?php echo esc_attr( $target ); ?>" <?php selected( (string) ( $tab['target'] ?? 'overview' ), $target ); ?>><?php echo esc_html( $target_label ); ?></option><?php endforeach; ?></select>
								<label class="mobishop-product-tab-enabled"><input type="checkbox" <?php checked( ! empty( $tab['enabled'] ) ); ?>><?php esc_html_e( 'Show', 'mobishop' ); ?></label>
								<button type="button" class="button mobishop-product-tab-remove" aria-label="<?php esc_attr_e( 'Remove tab', 'mobishop' ); ?>"><span class="dashicons dashicons-trash"></span></button>
							</div>
						<?php endforeach; ?>
					</div>
					<button type="button" class="button mobishop-product-tab-add"><span class="dashicons dashicons-plus-alt2"></span><?php esc_html_e( 'Add tab', 'mobishop' ); ?></button>
				</div>
			<?php else : ?>
				<input type="text" name="<?php echo esc_attr( $name ); ?>" value="<?php echo esc_attr( (string) $value ); ?>">
			<?php endif; ?>
		</div>
		<?php
	}
	}
}
