<?php
if (PHP_SAPI !== 'cli' || defined('ABSPATH')) exit(1);
define('ABSPATH', __DIR__);
function add_action($key,$func,$priority) {
    if ($key !== 'init') throw new RuntimeException('Invalid hook');
    $GLOBALS['handler'] = $func;
}
function is_admin() {return false;}
function home_url($path, $scheme) {return 'https://kidiastore.com' . $path;}
function status_header($code) {if ($code !== 200) throw new RuntimeException('Status');}
function wp_json_encode($value,$flags) {return json_encode($value,$flags | JSON_THROW_ON_ERROR);}
function get_post($id) {
    return (object) ['ID' => $id, 'post_type' => $id === 3 ? 'post' : 'product',
        'post_password' => $id === 2 ? 'test' : '', 'post_status' => $id === 1 ? 'draft' : 'publish'];
}
function get_post_meta($id,$key,$single) {
    return ($id === 4 && $key === '_mobishop_hide_website' || $id === 5 && $key === '_mobishop_hide_mobile') ? 'yes' : '';
}
function get_permalink($post) {
    if ($post->ID === 6) return 'https://not-kidia.example/';
    return 'https://kidiastore.com/product/test-' . $post->ID . '/';
}
function nocache_headers() {}
function wp_safe_redirect($url,$code,$action) {
    echo $code . ' ' . $url;
    return true;
}
if ($argc > 1) {
    require dirname(__DIR__,2) . '/integrations/woocommerce/kidia-product-links-public.php';
    $_SERVER['REQUEST_URI'] = $argv[1];
    $_SERVER['REQUEST_METHOD'] = $argv[2] ?? 'GET';
    parse_str(parse_url($argv[1], PHP_URL_QUERY) ?? '', $_GET);
    ($GLOBALS['handler'])();
    exit;
}
function runLinkTest($path,$method='GET') {
    $proc = proc_open([PHP_BINARY,__FILE__,$path,$method],[1=>['pipe','w']],$pipes);
    $out = stream_get_contents($pipes[1]);
    fclose($pipes[1]);
    if (proc_close($proc)) throw new RuntimeException('Command failed');
    return $out;
}
foreach (['/','/product/656217/','/app/product/0','/app/product/007','/app/product/-1','/app/product/42/a',
          '/app/product/42%2f','/app/product/9999999999999999999','/?mobishop_page=%2Forders%2F2',
          '/?mobishop_page[]=1','/?mobishop_page=%2Fproduct%2F7%3Fx%3Dz'] as $path) {
    if (runLinkTest($path) !== '') throw new RuntimeException($path);
}
foreach (range(1,6) as $id) {
    if (runLinkTest('/app/product/'.$id) !== '') throw new RuntimeException('Hidden or external');
}
foreach (['/app/product/656217','/app/product/656217/?utm_source=wa','/?mobishop_page=%2Fproduct%2F656217'] as $path) {
    if (runLinkTest($path) !== '302 https://kidiastore.com/product/test-656217/') throw new RuntimeException($path);
}
if (runLinkTest('/app/product/656217','POST') !== '') throw new RuntimeException('POST');
$ios = json_decode(runLinkTest('/.well-known/apple-app-site-association'),true,512,JSON_THROW_ON_ERROR);
if ($ios['applinks']['details'][0]['paths'] !== ['/app/product/*']) throw new RuntimeException('iOS');
$android = json_decode(runLinkTest('/.well-known/assetlinks.json'),true,512,JSON_THROW_ON_ERROR);
if (count($android)!==2) throw new RuntimeException('Android');
foreach ($android as $asset) {
    $app=$asset['target'];
    if ($app['namespace']!=='android_app' || !preg_match('/^[0-9A-F]{2}(:[0-9A-F]{2}){31}$/D',$app['sha256_cert_fingerprints'][0])) {
        throw new RuntimeException('Invalid signing certificate');
    }
}
echo "PASS domain files, legacy and direct URLs, public website fallback, invalid and hidden products\n";
