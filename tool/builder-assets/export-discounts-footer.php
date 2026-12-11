<?php
/** Export the canonical optional Discounts item from the shared footer renderer. */
declare(strict_types=1);

$root = dirname(__DIR__, 2);
$argv = [];
ob_start();
require $root . '/mobishop/tests/catalog-product-grid-reuse-test.php';
ob_end_clean();

$chrome_layout = (new MobiShop_Page_Layout_Store())->default_layout('home');
$chrome_part = 'footer';
$chrome_page = 'home';
$header_fields = MobiShop_Page_Layout_Store::header_fields();
$footer_fields = MobiShop_Page_Layout_Store::footer_fields();
require $root . '/mobishop/admin/pages/fixed-chrome-card.php';
