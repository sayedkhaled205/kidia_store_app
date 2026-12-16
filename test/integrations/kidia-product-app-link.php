<?php
if (PHP_SAPI !== 'cli' || defined('ABSPATH')) exit(1);
define('ABSPATH', __DIR__);
function add_action($name, $callback) {
    if ($name !== 'edit_form_after_title') throw new RuntimeException('Unexpected action');
    $GLOBALS['render'] = $callback;
}
function is_admin() { return $GLOBALS['admin'] ?? true; }
function current_user_can($action, $id) {
    return $action === 'edit_post' && $id === 656217 && ($GLOBALS['allowed'] ?? true);
}
function get_post_meta($id, $key, $single) {
    if ($id !== 656217 || $key !== '_mobishop_hide_mobile' || !$single) throw new RuntimeException('Wrong meta');
    return $GLOBALS['hidden'] ?? '';
}
function home_url($path, $scheme) {
    if (!in_array($path, ['/', '/app/product/656217'], true) || $scheme !== 'https') throw new RuntimeException('Wrong origin');
    return ($GLOBALS['site'] ?? 'https://kidiastore.com') . $path;
}
function esc_attr($value) { return htmlspecialchars($value, ENT_QUOTES, 'UTF-8'); }
function wp_print_inline_script_tag($script) { echo '<script>', $script, '</script>'; }
require dirname(__DIR__, 2) . '/integrations/woocommerce/kidia-product-app-link.php';
function markup($changes = []) {
    $post = (object) ($changes + [
        'ID' => 656217, 'post_type' => 'product', 'post_status' => 'publish', 'post_password' => '',
    ]);
    ob_start();
    ($GLOBALS['render'])($post);
    return ob_get_clean();
}
function verify($condition, $message) {
    if (!$condition) throw new RuntimeException($message);
}
if (($argv[1] ?? '') === 'fixture') {
    echo '<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><form>', markup(), '</form></html>';
    exit;
}
verify(str_contains(markup(), 'https://kidiastore.com/?mobishop_page=%2Fproduct%2F656217'), 'Store URL');
verify(str_contains(markup(), 'https://kidiastore.com/app/product/656217'), 'WhatsApp URL');
$site = 'https://shop.test/kids';
verify(str_contains(markup(), 'https://shop.test/kids/app/product/656217'), 'WhatsApp subdirectory');
verify(str_contains(markup(), 'https://shop.test/kids/?mobishop_page=%2Fproduct%2F656217'), 'Subdirectory');
verify(markup(['ID' => 42]) === '', 'Edit capability must be for this product');
verify(markup(['post_type' => 'page']) === '', 'Other post types');
$allowed = false;
verify(markup() === '', 'Unauthorized user');
$allowed = true;
$admin = false;
verify(markup() === '', 'Public page');
$admin = true;
foreach (['draft', 'auto-draft', 'private', 'pending', 'future', 'trash'] as $status) {
    verify(!str_contains(markup(['post_status' => $status]), '<input'), $status);
}
verify(!str_contains(markup(['post_password' => 'x']), '<input'), 'Password protected');
$hidden = 'yes';
verify(!str_contains(markup(), '<input') && str_contains(markup(), 'مخفي'), 'Hidden in mobile');
echo "PASS product link visibility and URL\n";
