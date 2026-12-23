<?php
/** Offline check for the mobile Store API title match. Requires pdo_sqlite. */
declare(strict_types=1);
define('ABSPATH', __DIR__);
function is_wp_error($value) { return false; }
require __DIR__ . '/../source/api/class-arabic-product-search.php';

$database = new PDO('sqlite::memory:');
$wpdb = new class($database) {
    public $posts = 'products';
    private $db;
    public function __construct($db) { $this->db = $db; }
    public function esc_like($value) { return addcslashes($value, '_%\\'); }
    public function prepare($pattern, $value) { return sprintf($pattern, $this->db->quote($value)); }
};
$database->exec("CREATE TABLE products (id INTEGER PRIMARY KEY, post_title TEXT, visible INTEGER)");
$database->exec("INSERT INTO products VALUES (1, 'دِفَايَة قطيفة أطفال', 1), (2, 'دفايـه بيبى اطفال', 1),
    (3, 'دفايه أطفال', 0), (4, 'جاكيت أطفال', 1)");
$search = new MobiShop_Arabic_Product_Search();

function lookup($term, $mobile = true, $flag = '1', $route = '/wc/store/v1/products') {
    global $search, $database, $wpdb;
    $request = new class {
        public $args, $channel, $route;
        public function get_method() { return 'GET'; }
        public function get_route() { return $this->route; }
        public function get_header($name) { return $name === 'X-MobiShop-Channel' ? $this->channel : ''; }
        public function get_param($name) { return $this->args[$name] ?? null; }
        public function get($name) { return $this->get_param($name); }
    };
    $request->channel = $mobile ? 'mobile' : '';
    $request->route = $route;
    $request->args = ['search' => $term, 'mobishop_arabic_search' => $flag];
    $where = 'visible=1 AND products.post_title' . $wpdb->prepare(' LIKE %s', '%' . $wpdb->esc_like($term) . '%');
    $search->begin(null, null, $request);
    $clauses = $search->match_title(['where' => $where], $request);
    $search->end(null);
    $sql = 'SELECT id FROM products WHERE ' . $clauses['where'] . ' ORDER BY id';
    return $database->query($sql)->fetchAll(PDO::FETCH_COLUMN);
}
foreach (['دفا', 'دفايه', 'دفاىة', 'دفاية', 'دفـايِه إطفال', 'دفاية أطفال'] as $term) {
    if (lookup($term) !== [1, 2]) throw new RuntimeException('Incorrect mobile match: ' . $term);
}
if (lookup('بيبي') !== [2] || lookup('دفاىة', true, '1', '/wc/store/v1/products/collection-data') !== [1, 2]) {
    throw new RuntimeException('Yaa or collection data mismatch.');
}
if (lookup('دفاىة', false) || lookup('دفاىة', true, null) || lookup('دفاىة', true, '1', '/other')) {
    throw new RuntimeException('Search escaped the supported mobile requests.');
}
echo "Arabic mobile product search: PASS\n";
