<?php
/** Quick Links schema. @package MobiShop */
defined( 'ABSPATH' ) || exit;

return array(
	'title'       => __( 'Quick Links', 'mobishop' ),
	'description' => __( 'Flexible image shortcuts in a row or grid.', 'mobishop' ),
	'icon'        => 'dashicons-admin-links',
	'defaults'    => array(
		'title' => '', 'subtitle' => '', 'layout' => 'carousel', 'columns' => 4,
		'image_shape' => 'circle', 'item_size' => 76, 'gap' => 12, 'show_labels' => true,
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
		'label_color' => '#1F2933', 'label_size' => 13, 'items' => array(),
	),
	'fields'      => array(
		array( 'key' => 'layout', 'type' => 'select', 'default' => 'carousel' ),
		array( 'key' => 'show_arrows', 'type' => 'checkbox', 'default' => false ),
		array( 'key' => 'arrow_style', 'type' => 'select', 'default' => 'circle' ),
		array( 'key' => 'arrow_position', 'type' => 'select', 'default' => 'sides', 'options' => array( 'sides' => __( 'At the sides', 'mobishop' ), 'top' => __( 'Above images', 'mobishop' ), 'bottom' => __( 'Below images', 'mobishop' ) ) ),
		array( 'key' => 'arrow_placement', 'type' => 'select', 'default' => 'inside', 'options' => array( 'inside' => __( 'Inside card', 'mobishop' ), 'outside' => __( 'Outside card', 'mobishop' ) ) ),
		array( 'key' => 'arrow_gap', 'label' => __( 'Arrow spacing', 'mobishop' ), 'type' => 'number', 'default' => '', 'min' => 0, 'max' => 24, 'step' => 'any' ),
		array( 'key' => 'arrow_size', 'type' => 'number', 'default' => 22 ),
		array( 'key' => 'arrow_color', 'type' => 'color', 'default' => '#1F2933' ),
		array( 'key' => 'arrow_background', 'type' => 'color', 'default' => '#FFFFFF' ),
		array( 'key' => 'show_dots', 'type' => 'checkbox', 'default' => false ),
		array( 'key' => 'auto_play', 'type' => 'checkbox', 'default' => false ),
		array( 'key' => 'interval_ms', 'type' => 'number', 'default' => 4500 ),
		array( 'key' => 'loop', 'type' => 'checkbox', 'default' => true ),
		array( 'key' => 'items', 'type' => 'repeater', 'default' => array() ),
	),
);
