<?php
/** Home serialization adapter for the canonical Catalog Product Grid element. */
defined( 'ABSPATH' ) || exit;
require_once dirname( __DIR__ ) . '/class-mobishop-page-layout-store.php';

$definition = MobiShop_Page_Layout_Store::product_grid_definition( 'home' );
return array(
	'title'       => $definition['label'],
	'description' => __( 'Display WooCommerce products in a responsive mobile grid.', 'mobi2app-connector' ),
	'icon'        => $definition['icon'],
	'defaults'    => array_column( $definition['fields'], 'default', 'key' ),
	'fields'      => $definition['fields'],
);
