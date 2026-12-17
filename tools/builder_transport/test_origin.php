<?php
// Local HTTPS policy checks. No HTTP requests, Laravel boot or customer data.
declare(strict_types=1);
namespace App\Models {
    class Store {
        public string $platform = 'woocommerce';
        public string $public_id = 'example-id';
        public string $site_url = 'https://shop.example/';
    }
}
namespace {
    use App\Services\BuilderStoreRequest;
    require __DIR__.'/backend/BuilderStoreRequest.php';
    function base_path(string $path): string { return $GLOBALS['root'].'/'.$path; }
    function confirm(bool $result): void {
        if (!$result) throw new RuntimeException('Check failed at line '.debug_backtrace(0, 1)[0]['line']);
        $GLOBALS['checks']++;
    }
    $checks = 0;
    $root = sys_get_temp_dir().'/builder-'.bin2hex(random_bytes(8));
    $folder = $root.'/shop.example';
    $cert = $folder.'/certificates';
    $config = $root.'/bootstrap/builder-local-origins.json';
    mkdir($folder, 0700, true);
    mkdir($root.'/bootstrap', 0700);
    try {
        $pem = file_get_contents($argv[1]);
        $pin = openssl_x509_fingerprint($pem, 'sha256');
        if (!$pin) throw new RuntimeException('A valid public test certificate is required.');
        $url = 'https://shop.example';
        $route = ['origin'=>$url, 'certificate_sha256'=>$pin];
        $store = new App\Models\Store();
        confirm(BuilderStoreRequest::originOptions($store) === []);
        file_put_contents($config, json_encode(['different-id'=>$route]));
        confirm(BuilderStoreRequest::originOptions($store) === []);
        $verify = new ReflectionMethod(BuilderStoreRequest::class, 'verifiedOrigin');
        $match = static fn($u,$r) => $verify->invoke(null,$u,$r,$root);
        confirm($match($url,$route)===[]);
        file_put_contents($cert, $pem);
        $chosen=$match($url,$route);
        confirm($chosen['verify']===$cert && $chosen['allow_redirects']===false);
        confirm($chosen['curl'][CURLOPT_RESOLVE]===['shop.example:443:127.0.0.1']);
        confirm(str_starts_with($chosen['curl'][CURLOPT_PINNEDPUBLICKEY],'sha256//'));
        confirm(!isset($chosen['curl'][CURLOPT_SSL_VERIFYPEER]) && !isset($chosen['curl'][CURLOPT_SSL_VERIFYHOST]));
        foreach (['http://shop.example','https://other.example','https://shop.example:444','https://shop.example/x',
            'https://store@shop.example','https://shop.example?a=1','https://shop.example#x'] as $other) {
            confirm($match($other,$route)===[]);
            confirm($match($other,['origin'=>$other,'certificate_sha256'=>$pin])===[]);
        }
        confirm($match($url,['origin'=>$url,'certificate_sha256'=>str_repeat('0',64)])===[]);
        file_put_contents($cert,$pem.$pem);
        confirm($match($url,$route)===[]);
        file_put_contents($cert,"invalid");
        confirm($match($url,$route)===[]);
        file_put_contents($config, json_encode(['example-id'=>$route]));
        $store->platform='shopify';
        confirm(BuilderStoreRequest::originOptions($store)===[]);
        echo "origin policy checks: ".$checks.PHP_EOL;
    } finally {
        foreach ([$cert,$config] as $f) if (is_file($f)) unlink($f);
        rmdir($root.'/bootstrap');rmdir($folder);rmdir($root);
    }
}
