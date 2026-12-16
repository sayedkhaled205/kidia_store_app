<?php
if (PHP_SAPI !== 'cli') exit;
define('ABSPATH', __DIR__);
function plugin_dir_url($file) { return './'; }
function taxonomy_exists($name) { return false; }
$hooks = [];
$assets = [];
$product_object = new class {
    public array $meta = [];
    public int $saves = 0;
    public function save_meta_data() { $this->saves++; }
    public function read_meta_data($force) {
        if (!$force) throw new RuntimeException('Expected forced readback');
        if ($GLOBALS['simulate_failure'] ?? false) $this->meta = [];
    }
    public function is_type($type) { return $type === 'variable'; }
    public function get_variation_attributes() { return ['pa_color'=>['red','blue'], 'pa_'.rawurlencode('المقاس')=>['4Y','5Y','6Y']]; }
    public function get_id() { return 77; }
    public function get_meta($key, $single) { return $this->meta[$key] ?? ''; }
    public function update_meta_data($key, $value) { $this->meta[$key] = $value; }
    public function delete_meta_data($key) { unset($this->meta[$key]); }
};
class WC_Admin_Meta_Boxes {
    public static $errors = [];
    public static function add_error($text) { self::$errors[] = $text; }
}
function wp_enqueue_script($name, $url, $deps, $ver, $footer) { $GLOBALS['assets'][] = $url; }
function wp_enqueue_style($name, $url, $deps, $ver) { $GLOBALS['assets'][] = $url; }
function get_current_screen() { return (object)['post_type' => $GLOBALS['screen']]; }
function add_filter($hook, $fn) { $GLOBALS['hooks'][$hook] = $fn; }
function add_action($hook, $fn) { add_filter($hook, $fn); }
function current_user_can($cap, $id = null) { if ($cap === 'manage_product_terms') return $GLOBALS['terms'] ?? true; return ($GLOBALS['allowed'] ?? true) && $cap === 'edit_post' && $id === 77; }
function get_option($name, $default) { return $GLOBALS['options'][$name] ?? $default; }
function update_option($name, $value, $autoload) { $GLOBALS['options'][$name] = $value; }
function wp_json_encode($val, $flags = 0) { return json_encode($val, $flags | JSON_THROW_ON_ERROR); }
function wp_nonce_field($action, $name, $referer) { echo '<input type="hidden" name="'.$name.'" value="'.$action.'">'; }
function wp_verify_nonce($nonce, $action) { return $nonce === $action; }
function wp_create_nonce($action) { return $action; }
function get_post_status($id) { return $GLOBALS['post_status'] ?? 'publish'; }
function get_post_type($id) { return $GLOBALS['post_type'] ?? 'product'; }
function wc_get_product($id) { return $id === 77 ? $GLOBALS['product_object'] : false; }
function do_action($hook, $id) { $GLOBALS['events'][] = [$hook, $id]; }
class Reply extends RuntimeException {
    public function __construct(public int $status, public array $data) { parent::__construct(); }
}
function wp_send_json_success($data) { throw new Reply(200, $data); }
function wp_send_json_error($data, $status) { throw new Reply($status, $data); }
function ajaxChart($payload, $id=77, $nonce='kidia_chart_77') {
    $_POST = [
        'product_id' => $id, '_kidia_chart_nonce' => $nonce,
        '_kidia_chart_edit' => is_array($payload) ? addslashes(json_encode($payload)) : $payload,
        'regular_price' => 1, 'post_title' => 'ignored',
    ];
    try {
        Kidia_Guide_Admin::ajax_save();
        throw new RuntimeException('No AJAX response');
    } catch (Reply $reply) {
        return $reply;
    }
}
function wp_is_post_revision($id) { return $GLOBALS['revision'] ?? false; }
function wp_unslash($v) { return stripslashes($v); }
function esc_attr($text) { return htmlspecialchars($text, ENT_QUOTES, 'UTF-8'); }
function sanitize_text_field($text) { return trim(preg_replace('/\s+/u', ' ', strip_tags($text))); }
$plugin = dirname(__DIR__, 3) . '/integrations/woocommerce/kidia-size-guide';
require $plugin . '/kidia-size-guide.php';
require $plugin . '/admin.php';
function check($condition, $message) {
    if (!$condition) throw new RuntimeException($message);
    $GLOBALS['n'] = ($GLOBALS['n'] ?? 0) + 1;
}
function panel() {
    ob_start();
    Kidia_Guide_Admin::panel();
    $html = ob_get_clean();
    preg_match('/data-kidia-guide="([^"]+)"/u', $html, $matches);
    return [$html, json_decode(html_entity_decode($matches[1], ENT_QUOTES, 'UTF-8'), true, 8, JSON_THROW_ON_ERROR)];
}
function postChart($data = '', $nonce = 'kidia_chart_77') {
    $_POST = [
        '_kidia_chart_nonce' => $nonce,
        '_kidia_chart_edit' => is_array($data) ? addslashes(wp_json_encode($data)) : $data
    ];
    Kidia_Guide_Admin::save($GLOBALS['product_object']);
}
check(kidia_guide_is_size('attribute_pa_المقاس') && kidia_guide_is_color('pa_colour'), 'size/color attributes');
check(kidia_guide_normalize(['unit'=>'in', 'rows'=>[['size'=>'4Y','values'=>['19']]], 'columns'=>['X']]) === [], 'cm only');
check(kidia_guide_cm('۲٥٫۵ - ٢٦،٥') === '25.5–26.5' && kidia_guide_cm('٢٦–٢٥') === '', 'decimal and range');
check(kidia_guide_cm('2.2cm') === '' && kidia_guide_cm('1e10') === '' && kidia_guide_cm('0') === '', 'invalid values');
$screen = 'page';
Kidia_Guide_Admin::assets('post.php');
$screen = 'product';
Kidia_Guide_Admin::assets('edit.php');
check($assets === [], 'assets restricted to product editor');
Kidia_Guide_Admin::assets('post-new.php');
check($assets === ['./admin.css', './admin.js'], 'assets enabled for new products');
check(isset($hooks['wp_ajax_kidia_guide_dimension']) && isset(Kidia_Guide_Admin::tab([])['kidia_size_chart']), 'hooks and tab');
check(isset($hooks['wp_ajax_kidia_guide_save_chart']) && !isset($hooks['wp_ajax_nopriv_kidia_guide_save_chart']), 'logged-in AJAX only');
[$html, $initial] = panel();
check($initial['chart'] === [] && $initial['layout'] === null, 'no chart');
check($initial['sizes'] === ['4Y', '5Y', '6Y'] && count($initial['templates']) >= 7, 'templates and sizes');
if (($argv[1] ?? '') === 'fixture') {
    $options['kidia_guide_column_names'] = ['طول القدم'];
    $product_object->meta['_kidia_size_chart'] = [
        'columns'=>['عرض الكتف', 'عرض الصدر'], 'unit'=>'cm', 'rows'=>[['size'=>'4Y','values'=>['27','32']]]
    ];
    echo '<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><link rel="stylesheet" href="../../../integrations/woocommerce/kidia-size-guide/admin.css">',
        '<style>body{font-family:sans-serif;margin:0}button,input,select{font:inherit}#product_attributes{display:none}</style>',
        '<body><main id="woocommerce-product-data"><div id="product_attributes">',
        '<div class="woocommerce_attribute"><input name="attribute_names[0]" value="pa_المقاس">',
        '<input type="checkbox" name="attribute_variation[0]" checked>',
        '<select multiple name="attribute_values[0][]"><option value="1" selected>4Y</option>',
        '<option value="2" selected>5Y</option><option value="3" selected>6Y</option><option value="4">7Y</option></select></div>',
        '<div class="woocommerce_attribute"><input name="attribute_names[1]" value="pa_color">',
        '<textarea name="attribute_values[1]">Red|Blue</textarea></div></div>',
        '<form>',panel()[0],'</form></main><div id="result"></div><script src="../../../integrations/woocommerce/kidia-size-guide/admin.js"></script><script src="editor.js"></script>';
    return;
}

$edit = [
    'action' => 'edit', 'snapshot' => $initial['snapshot'], 'preset' => 'tshirt',
    'columns'=>['عرض الكتف', 'عرض الصدر', 'طول الكم', 'الطول الكلي'],
    'rows'=>[['size'=>'4Y','values'=>['27','32','','41']], ['size'=>'5Y','values'=>['','','','']]]
];
postChart();
check(!$product_object->meta, 'untouched');
$allowed = false; postChart($edit); $allowed = true;
check(!$product_object->meta, 'permission');
postChart($edit, 'kidia_chart_88');
check(!$product_object->meta, 'nonce scoped to product');
$revision = true; postChart($edit); $revision = false;
check(!$product_object->meta, 'revision');
postChart($edit);
[$html,$state] = panel();
check($state['chart']['rows'] === [['size'=>'4Y','values'=>['27','32','41']]], 'partial visibility');
check($state['layout']['columns'] === $edit['columns'] && $state['layout']['preset']==='tshirt', 'layout restored');
check($state['layout']['sizes'] === ['4Y','5Y'], 'blank size retained');
$before = $product_object->meta;
postChart(['action'=>'clear', 'snapshot'=>$initial['snapshot']]);
check($product_object->meta === $before, 'stale snapshot protected');
$edit['snapshot'] = $state['snapshot'];
foreach (['', '0', '-1', 'x', '25.123', '10000', null, []] as $value) {
    $bad = $edit;
    $bad['rows'][0]['values'][0] = $value;
    postChart($bad);
    if ($value==='') {
        check(kidia_guide_read($product_object)['rows'][0]['values'] === ['32','41'], 'one column removed on purpose');
        $product_object->meta = $before;
    } else check($product_object->meta === $before, 'invalid cell preserves all existing data');
}
foreach (['', 'SIZE', 'المقاس', 'عرض الصدر', str_repeat('س',49)] as $name) {
    $bad = $edit; $bad['columns'][0] = $name; postChart($bad);
    check($product_object->meta === $before, 'bad heading');
}
$bad = $edit; $bad['rows'][0]['size']='5y'; postChart($bad);
check($product_object->meta === $before, 'duplicate size');
$bad['rows'] = []; postChart($bad);
check($product_object->meta === $before, 'no implicit deletion');
$bad['rows'] = array_fill(0,101,['size'=>'','values'=>['','','','']]); postChart($bad);
check($product_object->meta === $before, 'row limit');
postChart('{invalid'); postChart(str_repeat('x', 180001)); postChart();
check($product_object->meta === $before, 'bad payload or no edits');
function codes($name, $operation = 'add', $revision = null) {
    $_POST = ['_kidia_chart_nonce'=>'kidia_chart_77', 'product_id'=>77, 'operation'=>$operation,
        'dimension'=>$name, 'revision'=>$revision ?? panel()[1]['revision']];
    try { Kidia_Guide_Admin::dimension(); } catch (Reply $reply) { return $reply; }
}
$edit['columns'][0] = 'طول القدم';
check(ajaxChart($edit)->status === 409, 'unregistered dimension refused');
$terms = false;
check(codes('طول القدم')->status === 403, 'restricted catalogue updates');
$terms = true;
check(codes('المقاس')->status===400 && codes('123')->status===400, 'invalid names');
check(codes('عرض الصدر')->status===409 && codes('عرض الصدر','remove')->status===409, 'standard choices protected');
check(codes('طول القدم')->status===200 && codes('طول القدم')->status===409, 'register dimension once');
check(codes('طول آخر','add','stale')->status===409, 'concurrent edit protection');
check(codes('محيط الذراع')->status===200 && codes('محيط الذراع','remove')->data['custom']===['طول القدم'], 'custom removal');
postChart($edit);
[$html,$state] = panel();
check(in_array('طول القدم', $state['custom'], true) && $state['layout']['preset']==='', 'custom heading saved');
$product_object->meta['_kidia_size_chart']['rows'][0]['values'][0] = '52';
check(panel()[1]['layout']===null, 'external chart invalidates stale layout');
postChart(['action'=>'clear','snapshot'=>panel()[1]['snapshot']]);
check(!$product_object->meta && in_array('طول القدم', panel()[1]['custom'], true), 'clear keeps site history');
$edit['snapshot'] = panel()[1]['snapshot']; $edit['rows'] = [];
postChart($edit);
check(!kidia_guide_read($product_object) && panel()[1]['layout']['columns']===$edit['columns'], 'template only is private');
$post_status = 'auto-draft';
check(!str_contains(panel()[0], 'data-kg="save"'), 'new product publishes normally');
check(ajaxChart($edit)->status===403, 'new product direct call denied');
$post_status = 'draft';
check(str_contains(panel()[0], 'data-kg="save"') && !str_contains(panel()[0], 'data-kg="sync"'), 'draft is eligible');
$post_type = 'post'; check(ajaxChart($edit)->status===403, 'non-product denied'); $post_type = 'product';
$allowed = false; check(ajaxChart($edit)->status===403, 'edit denied'); $allowed = true;
check(ajaxChart($edit, 77, 'expired')->status===403, 'nonce denied');
check(ajaxChart($edit, [77])->status===403 && ajaxChart($edit, 55)->status===403, 'id denied');
check(ajaxChart('')->status === 400 && ajaxChart('{')->status===409, 'empty and malformed');
$edit['snapshot'] = panel()[1]['snapshot'];
$edit['rows'] = [['size'=>'4Y','values'=>['27','32','','41']]];
$bad = $edit;
$bad['rows'][0]['values'][0] = '-1';
check(ajaxChart($bad)->status===409 && $product_object->saves === 0, 'invalid no saves');
$product_object->meta['_price'] = '99';
$reply = ajaxChart($edit);
check($reply->status===200 && $reply->data['rowCount'] === 1 && $product_object->saves === 1, 'saved once');
check($reply->data['snapshot'] === panel()[1]['snapshot'] && $reply->data['nonce'] === 'kidia_chart_77', 'verified snapshot and nonce');
check($events === [['kidia_guide_saved',77]] && $product_object->meta['_price']==='99', 'cache action only after save, no price change');
check(ajaxChart($edit)->status === 409 && $product_object->saves===1, 'stale snapshot denied');
$edit['snapshot'] = $reply->data['snapshot'];
$bad = $edit; $bad['rows'] = [];
check(ajaxChart($bad)->status===409 && $product_object->saves===1, 'no silent delete');
$edit['rows'][0]['values'][0]='28';
$second = ajaxChart($edit);
check($second->status===200 && $product_object->saves===2 && kidia_guide_read($product_object)['rows'][0]['values'][0]==='28', 'second save');
postChart();
check(kidia_guide_read($product_object)['rows'][0]['values'][0]==='28', 'publish preserves saved chart');
$edit['snapshot'] = $second->data['snapshot'];
$edit['rows'][0]['values'][0]='29';
postChart($edit);
check(kidia_guide_read($product_object)['rows'][0]['values'][0]==='29', 'normal update after AJAX');
$clear = ajaxChart(['action'=>'clear','snapshot'=>panel()[1]['snapshot']]);
check($clear->status === 200 && $clear->data['rowCount'] === 0 && $product_object->meta===['_price'=>'99'], 'clear verified');
$simulate_failure=true;
$edit['snapshot'] = $clear->data['snapshot'];
check(ajaxChart($edit)->status===409 && count($events)===3, 'failed readback never declares success');
echo "PASS ".$n." PHP admin checks\n";
