<?php
/** Shared builder UI for application content pages. */
defined( 'ABSPATH' ) || exit;

require_once dirname( __DIR__ ) . '/partials/page-builder-fields.php';

$definition_map = array();
foreach ( $element_definitions as $definition ) {
	$definition_map[ $definition['id'] ] = $definition;
}
?>
<?php
$flutter_preview_product_id = 1;
if ( 'product' === $page && function_exists( 'wc_get_products' ) ) {
	$flutter_preview_products = wc_get_products( array( 'status' => 'publish', 'limit' => 1, 'return' => 'ids' ) );
	if ( ! empty( $flutter_preview_products[0] ) ) {
		$flutter_preview_product_id = absint( $flutter_preview_products[0] );
	}
}
?>
<div class="wrap mobishop-page-builder" data-page="<?php echo esc_attr( $page ); ?>">
	<?php if ( isset( $_GET['restored'] ) ) : ?><div class="notice notice-success is-dismissible"><p><?php esc_html_e( 'Page settings restored to defaults.', 'mobishop' ); ?></p></div><?php elseif ( isset( $_GET['updated'] ) ) : ?><div class="notice notice-success is-dismissible"><p><?php esc_html_e( 'Page layout saved successfully.', 'mobishop' ); ?></p></div><?php endif; ?>
	<div class="mobishop-page-workspace">
		<aside class="mobishop-page-preview">
			<div class="mobishop-page-phone"><div class="mobishop-page-phone__screen">
				<?php if ( file_exists( MOBISHOP_PATH . 'admin/flutter-preview/index.html' ) ) : ?>
					<iframe id="mobishop-flutter-preview" class="mobishop-flutter-preview" title="<?php echo esc_attr__( 'Flutter mobile preview', 'mobishop' ); ?>" src="<?php echo esc_url( add_query_arg( array( 'page' => $page, 'product' => $flutter_preview_product_id, 'v' => MOBISHOP_VERSION ), MOBISHOP_URL . 'admin/flutter-preview/index.html' ) ); ?>"></iframe>
					<div id="mobishop-page-live-preview" class="mobishop-legacy-preview-fallback" hidden></div>
				<?php else : ?>
					<div id="mobishop-page-live-preview"></div>
				<?php endif; ?>
			</div></div>
		</aside>
		<form class="mobishop-page-editor" method="post" action="<?php echo esc_url( admin_url( 'admin-post.php' ) ); ?>">
			<input type="hidden" name="action" value="mobishop_save_page_builder"><input type="hidden" name="builder_page" value="<?php echo esc_attr( $page ); ?>">
			<?php wp_nonce_field( 'mobishop_save_page_builder', 'mobishop_page_builder_nonce' ); ?>
			<?php
			$mobishop_toolbar_title = $page_label;
			$mobishop_toolbar_save_label = __( 'Save Page Layout', 'mobishop' );
			$mobishop_toolbar_show_add = 'wishlist' === $page;
			$mobishop_toolbar_show_restore = true;
			$mobishop_toolbar_page_toggle = true;
			$mobishop_toolbar_page_enabled = ! empty( $layout['enabled'] );
			include MOBISHOP_PATH . 'admin/pages/builder-toolbar.php';
			?>
			<div class="mobishop-builder-cards-scroll" data-mobishop-builder-cards-scroll>
				<section class="mobishop-page-card mobishop-page-settings-card">
					<div class="mobishop-page-card__header">
						<div class="mobishop-page-card__identity"><span class="dashicons dashicons-admin-appearance"></span><strong><?php esc_html_e( 'Page Settings', 'mobishop' ); ?></strong></div>
						<label class="mobishop-page-card__header-color"><span><?php esc_html_e( 'Page background color', 'mobishop' ); ?></span><input type="color" name="layout[settings][page_background_color]" value="<?php echo esc_attr( sanitize_hex_color( (string) ( $layout['settings']['page_background_color'] ?? '' ) ) ?: '#FFFFFF' ); ?>"></label>
					</div>
					<div class="mobishop-page-card__body">
						<div class="mobishop-field-grid">
							<label><span><?php esc_html_e( 'Application font', 'mobishop' ); ?></span><select name="layout[settings][font_family]"><option value="system" <?php selected( (string) ( $layout['settings']['font_family'] ?? 'system' ), 'system' ); ?>><?php esc_html_e( 'System font', 'mobishop' ); ?></option><option value="poppins" <?php selected( (string) ( $layout['settings']['font_family'] ?? 'system' ), 'poppins' ); ?>>Poppins</option><option value="roboto" <?php selected( (string) ( $layout['settings']['font_family'] ?? '' ), 'roboto' ); ?>>Roboto</option><option value="noto_sans_arabic" <?php selected( (string) ( $layout['settings']['font_family'] ?? '' ), 'noto_sans_arabic' ); ?>>Noto Sans Arabic</option><option value="serif" <?php selected( (string) ( $layout['settings']['font_family'] ?? '' ), 'serif' ); ?>>Serif</option><option value="monospace" <?php selected( (string) ( $layout['settings']['font_family'] ?? '' ), 'monospace' ); ?>>Monospace</option></select></label>
							<label><span><?php esc_html_e( 'Content side padding', 'mobishop' ); ?></span><input type="number" min="0" max="40" name="layout[settings][content_horizontal_padding]" value="<?php echo esc_attr( (string) absint( $layout['settings']['content_horizontal_padding'] ?? 20 ) ); ?>"></label>
						</div>
					</div>
				</section>

			<?php if ( 'wishlist' === $page ) : ?>
				<section class="mobishop-page-card is-open mobishop-wishlist-access-mode">
					<div class="mobishop-page-card__header"><div class="mobishop-page-card__identity"><span class="dashicons dashicons-heart"></span><strong><?php esc_html_e( 'Wishlist access mode', 'mobishop' ); ?></strong></div></div>
					<div class="mobishop-page-card__body">
						<div class="mobishop-category-navigation-modes mobishop-wishlist-access-options">
							<label class="mobishop-wishlist-access-option" data-wishlist-access-mode="guest"><input type="radio" name="layout[settings][wishlist_access_mode]" value="guest" <?php checked( (string) ( $layout['settings']['wishlist_access_mode'] ?? 'sign_in_required' ), 'guest' ); ?>><span><b><?php esc_html_e( 'Guest wishlist', 'mobishop' ); ?></b><small><?php esc_html_e( 'Allow adding products without signing in.', 'mobishop' ); ?></small><i class="dashicons dashicons-unlock"></i></span></label>
							<label class="mobishop-wishlist-access-option" data-wishlist-access-mode="sign_in_required"><input type="radio" name="layout[settings][wishlist_access_mode]" value="sign_in_required" <?php checked( (string) ( $layout['settings']['wishlist_access_mode'] ?? 'sign_in_required' ), 'sign_in_required' ); ?>><span><b><?php esc_html_e( 'Sign in required', 'mobishop' ); ?></b><small><?php esc_html_e( 'Show the sign-in wishlist page for signed-out customers.', 'mobishop' ); ?></small><i class="dashicons dashicons-lock"></i></span></label>
						</div>
						<div class="mobishop-wishlist-preview-heading">
							<strong><?php esc_html_e( 'Preview and edit a wishlist state', 'mobishop' ); ?></strong>
							<small><?php esc_html_e( 'Each state keeps its own settings. Choose one to show its element directly below.', 'mobishop' ); ?></small>
						</div>
						<div class="mobishop-category-navigation-modes mobishop-wishlist-preview-modes">
							<label class="mobishop-wishlist-preview-option" data-wishlist-preview-state="sign_in"><input type="radio" name="layout[settings][wishlist_preview_state]" value="sign_in" <?php checked( (string) ( $layout['settings']['wishlist_preview_state'] ?? 'products' ), 'sign_in' ); ?>><span><b><?php esc_html_e( 'Sign-in Wishlist', 'mobishop' ); ?></b><small><?php esc_html_e( 'Edit the page shown to signed-out customers.', 'mobishop' ); ?></small><i class="dashicons dashicons-lock"></i></span></label>
							<label class="mobishop-wishlist-preview-option" data-wishlist-preview-state="empty"><input type="radio" name="layout[settings][wishlist_preview_state]" value="empty" <?php checked( (string) ( $layout['settings']['wishlist_preview_state'] ?? 'products' ), 'empty' ); ?>><span><b><?php esc_html_e( 'Empty Wishlist Settings', 'mobishop' ); ?></b><small><?php esc_html_e( 'Edit and preview the screen shown before products are saved.', 'mobishop' ); ?></small><i class="dashicons dashicons-heart"></i></span></label>
							<label class="mobishop-wishlist-preview-option" data-wishlist-preview-state="products"><input type="radio" name="layout[settings][wishlist_preview_state]" value="products" <?php checked( (string) ( $layout['settings']['wishlist_preview_state'] ?? 'products' ), 'products' ); ?>><span><b><?php esc_html_e( 'Product Wishlist', 'mobishop' ); ?></b><small><?php esc_html_e( 'Edit and preview the wishlist when saved products exist.', 'mobishop' ); ?></small><i class="dashicons dashicons-grid-view"></i></span></label>
						</div>
					</div>
				</section>
			<?php endif; ?>
			<?php $chrome_layout = $layout; $chrome_part = 'header'; $chrome_page = $page; $chrome_name_prefix = 'layout[header]'; include MOBISHOP_PATH . 'admin/pages/fixed-chrome-card.php'; ?>

			<?php if ( 'wishlist' === $page ) : ?>
				<?php
				$wishlist_state_map = array(
					'sign_in_state' => 'sign_in',
					'sign_in_recommendations' => 'sign_in',
					'empty_state' => 'empty',
					'empty_recommendations' => 'empty',
					'wishlist_grid' => 'products',
					'products_recommendations' => 'products',
				);
				?>
			<?php endif; ?>

			<div id="mobishop-page-elements" class="mobishop-page-elements">
			<?php foreach ( $layout['elements'] as $index => $element ) :
				$element_type = sanitize_key( (string) ( $element['type'] ?? $element['id'] ?? '' ) );
				$element_id = sanitize_key( (string) ( $element['id'] ?? $element_type ) );
				$definition = $definition_map[ $element_type ] ?? null;
				if ( ! is_array( $definition ) ) { continue; }
				?>
				<section class="mobishop-page-card" data-element="<?php echo esc_attr( $element_type ); ?>" data-instance-id="<?php echo esc_attr( $element_id ); ?>"<?php if ( 'wishlist' === $page && isset( $wishlist_state_map[ $element_type ] ) ) : ?> data-wishlist-state="<?php echo esc_attr( $wishlist_state_map[ $element_type ] ); ?>"<?php endif; ?> draggable="false">
					<input class="mobishop-page-element-id" type="hidden" name="layout[elements][<?php echo esc_attr( (string) $index ); ?>][id]" value="<?php echo esc_attr( $element_id ); ?>">
					<input type="hidden" name="layout[elements][<?php echo esc_attr( (string) $index ); ?>][type]" value="<?php echo esc_attr( $element_type ); ?>">
					<div class="mobishop-page-card__header"><div class="mobishop-page-card__identity"><span class="dashicons dashicons-move mobishop-page-drag"></span><span class="dashicons <?php echo esc_attr( $definition['icon'] ); ?>"></span><strong><?php echo esc_html( $definition['label'] ); ?></strong></div><div class="mobishop-card-actions"><?php if ( 'wishlist' === $page && str_ends_with( $element_type, '_recommendations' ) ) : ?><button type="button" class="button mobishop-recommendation-copy mobishop-card-action mobishop-card-action--primary"><span class="dashicons dashicons-admin-page"></span><?php esc_html_e( 'Copy', 'mobishop' ); ?></button><button type="button" class="button mobishop-recommendation-paste mobishop-card-action mobishop-card-action--secondary"><span class="dashicons dashicons-clipboard"></span><?php esc_html_e( 'Paste', 'mobishop' ); ?></button><?php elseif ( 'wishlist' === $page ) : ?><button type="button" class="button mobishop-page-duplicate mobishop-card-action mobishop-card-action--primary"><span class="dashicons dashicons-admin-page"></span><?php esc_html_e( 'Duplicate', 'mobishop' ); ?></button><button type="button" class="button mobishop-page-remove mobishop-card-action mobishop-card-action--secondary" <?php echo $element_id === $element_type ? 'hidden' : ''; ?>><span class="dashicons dashicons-trash"></span><?php esc_html_e( 'Remove', 'mobishop' ); ?></button><?php else : ?><span class="mobishop-card-action-placeholder mobishop-card-action--primary" aria-hidden="true"></span><span class="mobishop-card-action-placeholder mobishop-card-action--secondary" aria-hidden="true"></span><?php endif; ?><button type="button" class="button mobishop-page-expand mobishop-card-action mobishop-card-action--expand"><span class="dashicons dashicons-arrow-down-alt2"></span></button><label class="mobishop-builder-switch mobishop-builder-switch--card mobishop-card-action mobishop-card-action--toggle"><input type="hidden" name="layout[elements][<?php echo esc_attr( (string) $index ); ?>][enabled]" value="0"><input type="checkbox" name="layout[elements][<?php echo esc_attr( (string) $index ); ?>][enabled]" value="1" <?php checked( ! empty( $element['enabled'] ) ); ?>><span class="mobishop-builder-switch__track"></span><span class="mobishop-builder-switch__state"></span></label></div></div>
					<div class="mobishop-page-card__body" hidden><div class="mobishop-page-fields"><?php
						mobishop_render_page_fields( 'layout[elements][' . $index . ']', $definition['fields'], $element['settings'] );
					?></div></div>
				</section>
			<?php endforeach; ?>
			</div>

			<?php $chrome_layout = $layout; $chrome_part = 'footer'; $chrome_page = $page; $chrome_name_prefix = 'layout[footer]'; include MOBISHOP_PATH . 'admin/pages/fixed-chrome-card.php'; ?>
			</div>
		</form>
	</div>
	<?php if ( 'wishlist' === $page ) : ?>
		<div id="mobishop-wishlist-element-picker" class="mobishop-wishlist-element-picker" hidden aria-hidden="true">
			<div class="mobishop-wishlist-element-picker__overlay" data-mobishop-close-wishlist-picker></div>
			<div class="mobishop-wishlist-element-picker__panel" role="dialog" aria-modal="true" aria-labelledby="mobishop-wishlist-element-picker-title">
				<header class="mobishop-wishlist-element-picker__header">
					<div>
						<h2 id="mobishop-wishlist-element-picker-title"><?php esc_html_e( 'Add Element', 'mobishop' ); ?></h2>
						<p><?php esc_html_e( 'Choose an element to add below the currently selected wishlist state.', 'mobishop' ); ?></p>
					</div>
					<button type="button" class="button-link mobishop-wishlist-element-picker__close" data-mobishop-close-wishlist-picker aria-label="<?php esc_attr_e( 'Close', 'mobishop' ); ?>"><span class="dashicons dashicons-no-alt"></span></button>
				</header>
				<div class="mobishop-wishlist-element-picker__grid">
					<?php foreach ( $element_definitions as $wishlist_definition ) : ?>
						<?php $wishlist_definition_state = $wishlist_state_map[ $wishlist_definition['id'] ] ?? ''; ?>
						<?php if ( $wishlist_definition_state ) : ?>
							<button type="button" class="mobishop-wishlist-element-choice" data-wishlist-add-type="<?php echo esc_attr( $wishlist_definition['id'] ); ?>" data-wishlist-state="<?php echo esc_attr( $wishlist_definition_state ); ?>">
								<span class="dashicons <?php echo esc_attr( $wishlist_definition['icon'] ); ?>"></span>
								<strong><?php echo esc_html( $wishlist_definition['label'] ); ?></strong>
							</button>
						<?php endif; ?>
					<?php endforeach; ?>
				</div>
			</div>
		</div>
	<?php endif; ?>
</div>
