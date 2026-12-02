<?php
// Run with `unshare --net`: the installed framework, isolated SQLite fixtures,
// private file storage and array cache/session. No production database access.
declare(strict_types=1);
$root = $argv[1] ?? '/home/woomobile/woomobile-api';
$output = __DIR__.'/preflight-output';
if (is_link($output)) throw new RuntimeException('Fixture output must not be a symlink.');
if (!is_dir($output)) mkdir($output, 0700, true);
$output = realpath($output);
if (dirname($output) !== realpath(__DIR__)) throw new RuntimeException('Unexpected fixture output path.');
foreach (['storage','views'] as $directory) {
    if (!is_dir($output.'/'.$directory)) mkdir($output.'/'.$directory,0700,true);
}
if (is_file($output.'/result.json')) unlink($output.'/result.json');
if (PHP_OS_FAMILY !== 'Linux' || !is_link('/proc/self/ns/net') ||
    readlink('/proc/self/ns/net') === readlink('/proc/1/ns/net')) {
    throw new RuntimeException('Run this fixture in an isolated network namespace.');
}
foreach (['APP_CONFIG_CACHE'=>'config.php','APP_SERVICES_CACHE'=>'services.php',
    'APP_PACKAGES_CACHE'=>'packages.php','APP_ROUTES_CACHE'=>'routes.php','APP_EVENTS_CACHE'=>'events.php'] as $key=>$file) {
    putenv($key.'='.$output.'/'.$file);
}
require $root.'/vendor/autoload.php';
$app = require $root.'/bootstrap/app.php';
$app->useStoragePath($output.'/storage');
foreach ([$app->storagePath(), $app->getCachedConfigPath(), $app->getCachedServicesPath(),
    $app->getCachedPackagesPath(), $app->getCachedRoutesPath(), $app->getCachedEventsPath()] as $path) {
    if (!str_starts_with($path, $output.'/')) throw new RuntimeException('Fixture path is outside private output.');
}
$app->resolving(Illuminate\Http\Client\Factory::class, static function ($factory) { $factory->preventStrayRequests(); });
$app->beforeBootstrapping(Illuminate\Foundation\Bootstrap\RegisterProviders::class, static function ($app) use ($output) {
    $app['config']->set('database.default', 'measurement_fixture');
    $app['config']->set('database.connections', ['measurement_fixture' => [
        'driver'=>'sqlite', 'database'=>':memory:', 'prefix'=>'', 'foreign_key_constraints'=>true,
    ]]);
    $app['config']->set('session.driver', 'array');
    $app['config']->set('cache.default', 'array');
    $app['config']->set('cache.stores', ['array'=>['driver'=>'array','serialize'=>false]]);
    $app['config']->set('cache.limiter', 'array');
    $app['config']->set('logging.default', 'single');
    $app['config']->set('logging.channels', [
        'single'=>['driver'=>'single','path'=>$output.'/fixture.log','level'=>'debug'],
        'emergency'=>['path'=>$output.'/emergency.log'],
    ]);
    $app['config']->set('view.compiled', $output.'/views');
    $app['config']->set('filesystems.disks.local', ['driver'=>'local','root'=>$output.'/storage','throw'=>true]);
});
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
require __DIR__.'/backend/app/Support/AppMeasurementPolicy.php';
require __DIR__.'/backend/app/Services/AppMeasurement.php';
require __DIR__.'/backend/app/Http/Controllers/Portal/AppMeasurementController.php';
use Illuminate\Support\Facades\{DB, Schema, Storage};
use App\Models\{Store, User, FirebaseProject};
use App\Support\AppMeasurementPolicy as Policy;
function check(bool $condition, string $message): void {
    global $checks;
    if (!$condition) throw new RuntimeException($message);
    $checks[] = $message;
}
$checks = [];
check(config('database.connections') === ['measurement_fixture'=>[
    'driver'=>'sqlite', 'database'=>':memory:', 'prefix'=>'', 'foreign_key_constraints'=>true,
]], 'Only in-memory fixture connection is available');
check(DB::connection()->getDriverName() === 'sqlite' && DB::connection()->getDatabaseName() === ':memory:', 'Database is in-memory SQLite');
Schema::create('stores', function ($table) {
    $table->id(); $table->string('public_id'); $table->integer('user_id');
    $table->string('name'); $table->string('site_url'); $table->string('connection_status');
    $table->text('settings')->nullable(); $table->timestamps();
});
Schema::create('firebase_projects', function ($table) {
    $table->string('id')->primary(); $table->integer('store_id');
    foreach (['status','google_project_id','google_project_number','android_package','android_app_id',
        'ios_bundle_id','ios_app_id','android_config_path','ios_config_path'] as $key) $table->string($key);
    $table->text('metadata'); $table->timestamps();
});
// APNs readiness is independent of measurement; never load signing credentials.
$app->instance(App\Services\NativeSigningRegistry::class, new class {
    public function pushReady($store, $project): bool { return false; }
});
$stores = [];
for ($n = 1; $n <= 2; $n++) {
    // Fixture insertion must not start the production Store.created onboarding
    // listener. The later controller updates retain the real update listeners.
    $store = Store::withoutEvents(fn () => Store::create(['public_id'=>sprintf('00000000-0000-4000-8000-%012d', $n), 'user_id'=>$n,
        'name'=>'Fixture '.$n, 'site_url'=>'https://fixture'.$n.'.invalid', 'connection_status'=>'connected',
        'settings'=>['unrelated'=>['keep'=>'fixture']]]));
    $bundle = 'app.example.store'.$n; $project = 'fixture-project'.$n; $sender = '123'.$n;
    $options = ['apiKey'=>'public_fixture_key_123456789', 'projectId'=>$project, 'messagingSenderId'=>$sender];
    Storage::disk('local')->put('android'.$n.'.json', json_encode([
        'project_info'=>['project_id'=>$project, 'project_number'=>$sender],
        'client'=>[['client_info'=>['mobilesdk_app_id'=>'1:'.$sender.':android:abcd',
            'android_client_info'=>['package_name'=>$bundle]], 'api_key'=>[['current_key'=>$options['apiKey']]]]],
    ], JSON_THROW_ON_ERROR));
    $plist = '<plist><dict>';
    foreach (['API_KEY'=>$options['apiKey'],'PROJECT_ID'=>$project,'GCM_SENDER_ID'=>$sender,
        'GOOGLE_APP_ID'=>'1:'.$sender.':ios:abcd','BUNDLE_ID'=>$bundle] as $key=>$value) {
        $plist .= '<key>'.$key.'</key><string>'.$value.'</string>';
    }
    Storage::disk('local')->put('ios'.$n.'.plist', $plist.'</dict></plist>');
    FirebaseProject::create(['id'=>'fixture-'.$n, 'store_id'=>$store->id, 'status'=>'ready',
        'google_project_id'=>$project, 'google_project_number'=>$sender,
        'android_package'=>$bundle, 'android_app_id'=>'1:'.$sender.':android:abcd',
        'ios_bundle_id'=>$bundle, 'ios_app_id'=>'1:'.$sender.':ios:abcd',
        'android_config_path'=>'android'.$n.'.json', 'ios_config_path'=>'ios'.$n.'.plist',
        'metadata'=>['google_analytics'=>['status'=>'linked','property'=>'properties/42'], 'private'=>'never-export']]);
    $stores[] = $store;
}
$controller = new App\Http\Controllers\Portal\AppMeasurementController;
$service = $app->make(App\Services\AppMeasurement::class);
foreach ($stores as $i=>$store) foreach (['android','ios'] as $platform) {
    $result = $service->publicConfig($store, $platform);
    check($result['firebase']['projectId'] === 'fixture-project'.($i+1), 'Store '.($i+1).' '.$platform.' keeps its own project');
    check(!str_contains(json_encode($result), 'never-export'), 'Private metadata omitted for '.$platform);
}
$iosPath = 'ios1.plist'; $original = Storage::disk('local')->get($iosPath);
Storage::disk('local')->put($iosPath, str_replace('app.example.store1','app.example.other',$original));
check($service->publicConfig($stores[0], 'ios')['firebase'] === null, 'Wrong iOS bundle rejected by actual Push reader');
Storage::disk('local')->put($iosPath, str_replace('1:1231:ios:abcd','1:1231:ios:abce',$original));
check($service->publicConfig($stores[0], 'ios')['firebase'] === null, 'Wrong iOS app ID rejected');
Storage::disk('local')->put($iosPath, str_replace('<string>1231</string>','<string>5678</string>',$original));
check($service->publicConfig($stores[0], 'ios')['firebase'] === null, 'Wrong sender rejected');
Storage::disk('local')->put($iosPath, $original);

// Clone the installed routes in memory; do not clear or regenerate route cache.
$router = $app['router']; $routes = new Illuminate\Routing\RouteCollection;
foreach ($router->getRoutes() as $route) $routes->add($route);
$router->setRoutes($routes);
foreach (['web'=>'web.php', 'api'=>'woomobile.php'] as $middleware=>$file) {
    $candidate=file_get_contents(__DIR__.'/backend/routes/'.$file);
    $marker="// App measurement v1 routes.\n";
    check(substr_count($candidate,$marker)===1,'Exact candidate route block in '.$file);
    $addition=explode($marker,$candidate,2)[1];
    $router->middleware($middleware)->group(static function () use ($addition) {
        // Execute the actual reviewed package addition, not a test duplicate.
        eval('use Illuminate\\Support\\Facades\\Route; '.$addition);
    });
}
$router->getRoutes()->refreshNameLookups(); $app['url']->setRoutes($router->getRoutes());
$get = $router->getRoutes()->getByName('api.app-integrations.config');
$post = $router->getRoutes()->getByName('portal.integrations.measurement');
check(in_array('api',$get->gatherMiddleware(),true) && !in_array('web',$get->gatherMiddleware(),true)
    && !in_array('auth',$get->gatherMiddleware(),true), 'Public endpoint has API middleware without session/auth');
check(in_array('web',$post->gatherMiddleware(),true) && in_array('auth',$post->gatherMiddleware(),true), 'Save keeps web and authentication middleware');
check($post->methods()===['POST'] && $post->uri()==='account/integrations/{store}/measurement' &&
    $post->getActionName()===App\Http\Controllers\Portal\AppMeasurementController::class.'@update', 'Save candidate URI method and handler');
check(in_array('GET',$get->methods(),true) && $get->uri()==='v1/app-integrations/{store}' &&
    $get->getActionName()===App\Http\Controllers\Portal\AppMeasurementController::class.'@config', 'Public candidate URI method and handler');
$kernel = $app->make(Illuminate\Contracts\Http\Kernel::class);
$publicUrl = '/v1/app-integrations/'.$stores[0]->public_id;
foreach ([['platform'=>'android'],['platform'=>'wrong']] as $query) {
    $request = Illuminate\Http\Request::create($publicUrl.'?'.http_build_query($query), 'GET');
    $response = $kernel->handle($request);
    check($response->getStatusCode() === ($query['platform']==='android'?200:422), 'Public GET status for '.$query['platform']);
    check(str_contains($response->headers->get('Content-Type',''),'application/json'), 'Public GET always responds JSON');
    check($response->headers->getCookies() === [], 'Public GET sets no session cookie');
    $kernel->terminate($request,$response);
}
$stores[1]->connection_status='disconnected'; $stores[1]->saveQuietly();
$request=Illuminate\Http\Request::create('/v1/app-integrations/'.$stores[1]->public_id.'?platform=android','GET');
$response=$kernel->handle($request);
check($response->getStatusCode()===404, 'Disconnected store is unavailable');
$kernel->terminate($request,$response);
$stores[1]->connection_status='connected'; $stores[1]->saveQuietly();

$owner=(new User)->forceFill(['id'=>1,'email'=>'fixture@example.invalid']);
$other=(new User)->forceFill(['id'=>2,'email'=>'other@example.invalid']);
$session=$app['session']->driver(); $session->start();
$makeRequest=static function (array $body, User $user) use ($session) {
    $request=Illuminate\Http\Request::create('/account/integrations/fixture/measurement','POST',$body);
    $request->setUserResolver(static fn()=>$user); $request->setLaravelSession($session);
    return $request;
};
$body=['version'=>0,'lang'=>'en','analytics'=>'1','advertising'=>'0','crashes'=>'0','performance'=>'0'];
try { $controller->update($makeRequest($body,$other),$stores[0]); throw new RuntimeException('Foreign owner saved'); }
catch (Symfony\Component\HttpKernel\Exception\HttpException $e) { check($e->getStatusCode()===404,'Foreign owner rejected'); }
check(Policy::read($stores[0]->fresh()->settings)['version']===0,'Unauthorized write changed nothing');
$controller->update($makeRequest($body,$owner),$stores[0]);
$saved=$stores[0]->fresh();
check(Policy::read($saved->settings)['analytics']===true && Policy::read($saved->settings)['version']===1,'Owner preference saved once');
check($saved->settings['unrelated']===['keep'=>'fixture'],'Unrelated settings preserved');
check(Policy::read($stores[1]->fresh()->settings)['version']===0,'Other store remains unchanged');
try { $controller->update($makeRequest($body,$owner),$saved); throw new RuntimeException('Stale version saved'); }
catch (Illuminate\Validation\ValidationException $e) { check(isset($e->errors()['version']),'Stale version rejected'); }
check($saved->fresh()->settings===$saved->settings,'Stale request changed nothing');
$body['version']=1; $body['analytics']='0';
$controller->update($makeRequest($body,$owner),$saved);
check(Policy::read($saved->fresh()->settings)['analytics']===false,'Explicit withdrawal saved');

// Exercise the real framework CSRF check without its PHPUnit bypass.
$csrf=new class($app,$app['encrypter']) extends Illuminate\Foundation\Http\Middleware\VerifyCsrfToken {
    protected function runningUnitTests() { return false; }
};
try { $csrf->handle($makeRequest($body,$owner),static fn()=>response('unexpected')); throw new RuntimeException('Missing CSRF accepted'); }
catch (Illuminate\Session\TokenMismatchException) { check(true,'Missing CSRF rejected'); }
$body['_token']=$session->token();
check($csrf->handle($makeRequest($body,$owner),static fn()=>response('ok'))->getContent()==='ok','Valid CSRF accepted');

// Render both customer-facing languages using the real installed Blade engine.
$files=new Illuminate\Filesystem\Filesystem;
$compiler=new Illuminate\View\Compilers\BladeCompiler($files,$output);
$resolver=new Illuminate\View\Engines\EngineResolver;
$resolver->register('blade',static fn()=>new Illuminate\View\Engines\CompilerEngine($compiler,$files));
$resolver->register('php',static fn()=>new Illuminate\View\Engines\PhpEngine($files));
$finder=new Illuminate\View\FileViewFinder($files,[__DIR__.'/backend/resources/views',$root.'/resources/views']);
$factory=new Illuminate\View\Factory($resolver,$finder,$app['events']);
$factory->setContainer($app); $factory->share('app',$app);
$factory->share('errors',new Illuminate\Support\ViewErrorBag);
auth()->setUser($owner);
$fixtureFile=__DIR__.'/view-fixtures.json';
$fixtures=json_decode(file_get_contents($fixtureFile),true,512,JSON_THROW_ON_ERROR);
foreach ($fixtures as $lang=>$data) {
    $data['stores']=collect(array_map(static fn($row)=>(object)$row,$data['stores']));
    $data['selectedStore']=(object)$data['selectedStore'];
    $data['selectedStore']->connection_status='connected';
    $data['measurementPreferences']=Policy::read([]);
    $html=$factory->make('portal.integrations',$data)->render();
    check(substr_count($html,'class="integration-card"')===4, 'Existing guide cards retained in '.$lang);
    check(str_contains($html,'measurement-settings') && str_contains($html,'name="_token"'), 'Measurement form and CSRF rendered in '.$lang);
    check(substr_count($html,'type="checkbox"')===5, 'All opt-in choices rendered in '.$lang);
    file_put_contents($output.'/'.$lang.'.html',$html);
    $data['selectedStore']->name='<script>unsafe-fixture</script>';
    $data['stores']->first()->name='<script>unsafe-fixture</script>';
    $escaped=$factory->make('portal.integrations',$data)->render();
    check(!str_contains($escaped,'<script>unsafe-fixture</script>') && str_contains($escaped,'&lt;script&gt;unsafe-fixture&lt;/script&gt;'), 'Store text escaped in '.$lang);
    $data['stores']=collect(); $data['selectedStore']=null; $data['states']=[];
    check(!str_contains($factory->make('portal.integrations',$data)->render(),'measurement-settings'), 'No-store view excludes save form in '.$lang);
}
file_put_contents($output.'/result.json',json_encode(['passed'=>true,'checks'=>$checks,'database'=>'SQLite :memory:',
    'network'=>'run under unshare --net','production_data_read'=>false,'production_data_written'=>false],JSON_PRETTY_PRINT));
echo count($checks)," isolated Laravel checks passed.\n";
