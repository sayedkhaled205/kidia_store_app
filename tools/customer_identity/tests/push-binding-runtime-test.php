<?php
/**
 * Disposable WordPress/MySQL/MariaDB Push binding integration test.
 * Run with ordinary PHP in wordpress-identity-runtime.yml. Fresh WP-CLI workers
 * share the real database; sessions, option CAS and advisory locks are not mocked.
 * Only outbound provider HTTP is replaced. Synthetic credentials stay in pipes.
 */
declare(strict_types=1);

function pbr_require(bool $ok, string $label): void {
    if (!$ok) throw new RuntimeException('FAIL: '.$label);
}
function pbr_check(bool $ok, string $label): void {
    pbr_require($ok, $label);
    $GLOBALS['pbr_checks'][] = $label;
}
function pbr_paths(): void {
    pbr_require(getenv('CI') === 'true' && getenv('KIDIA_PUSH_RUNTIME_TEST') === '1', 'Explicit disposable Push CI invocation');
    $temp = realpath((string)getenv('RUNNER_TEMP'));
    $path = realpath((string)getenv('WP_PATH'));
    pbr_require($temp !== false && $path === $temp.DIRECTORY_SEPARATOR.'kidia-wordpress'
        && is_file((string)getenv('WP_CLI')), 'Only the workflow disposable WordPress path is accepted');
}

/** Launch a real independent WP request; input never appears in command arguments. */
function pbr_start(array $input): array {
    pbr_paths();
    $process = proc_open([PHP_BINARY, getenv('WP_CLI'), 'eval-file', __FILE__, '--use-include',
        '--path='.getenv('WP_PATH'), '--quiet'], [['pipe','r'],['pipe','w'],['pipe','w']], $pipes);
    pbr_require(is_resource($process), 'Start independent WordPress process');
    $encoded = json_encode($input, JSON_THROW_ON_ERROR);
    pbr_require(fwrite($pipes[0], $encoded) === strlen($encoded), 'Pass complete synthetic input through pipe');
    fclose($pipes[0]);
    stream_set_blocking($pipes[1], false); stream_set_blocking($pipes[2], false);
    return ['process'=>$process, 'pipes'=>$pipes, 'stdout'=>'', 'stderr'=>'', 'exit'=>null];
}
function pbr_drain(array &$child): void {
    $child['stdout'] .= stream_get_contents($child['pipes'][1]);
    $child['stderr'] .= stream_get_contents($child['pipes'][2]);
    pbr_require(strlen($child['stdout']) + strlen($child['stderr']) < 1048576, 'Bounded worker output');
    $status = proc_get_status($child['process']);
    if (!$status['running'] && $status['exitcode'] >= 0) $child['exit'] = $status['exitcode'];
}
function pbr_abort(array &$child): void {
    if (!is_resource($child['process'])) return;
    proc_terminate($child['process']);
    foreach ([1,2] as $i) if (is_resource($child['pipes'][$i])) fclose($child['pipes'][$i]);
    proc_close($child['process']); $child['process'] = null;
}
function pbr_ready(array &$child): void {
    $deadline = microtime(true) + 15;
    while (microtime(true) < $deadline) {
        pbr_drain($child);
        if (str_contains($child['stdout'], "KIDIA_PUSH_READY=1\n")) return;
        if ($child['exit'] !== null) break;
        usleep(10000);
    }
    pbr_abort($child);
    throw new RuntimeException('FAIL: Independent request reaches the observed real lock query');
}
function pbr_finish(array &$child, int $timeout = 20): array {
    $deadline = microtime(true) + $timeout;
    while (microtime(true) < $deadline) {
        pbr_drain($child);
        if ($child['exit'] !== null) break;
        usleep(10000);
    }
    if ($child['exit'] === null) {
        pbr_abort($child); throw new RuntimeException('FAIL: Independent request terminates within its deadline');
    }
    pbr_drain($child);
    foreach ([1,2] as $i) fclose($child['pipes'][$i]);
    proc_close($child['process']); $child['process'] = null;
    $marker = 'KIDIA_PUSH_RESULT='; $position = strrpos($child['stdout'], $marker);
    pbr_require($position !== false, 'Worker returns a structured result');
    $line = explode("\n", substr($child['stdout'], $position + strlen($marker)), 2)[0];
    $result = json_decode($line, true, 512, JSON_THROW_ON_ERROR);
    // Never expose raw stderr, SQL, response bodies, tokens or input arguments.
    if (isset($result['failure'])) throw new RuntimeException($result['failure']);
    pbr_require($child['exit'] === 0, 'Worker exits successfully');
    return $result;
}
function pbr_call(array $input): array {
    $child = pbr_start($input);
    try { return pbr_finish($child); } finally { pbr_abort($child); }
}
function pbr_rest(string $route, array $body = [], string $token = ''): WP_REST_Response {
    $request = new WP_REST_Request('POST', '/mobishop/v1/'.$route);
    $request->set_header('Content-Type', 'application/json');
    if ($token !== '') $request->set_header('X-MobiShop-Session', $token);
    $request->set_body(wp_json_encode($body));
    return rest_do_request($request);
}
function pbr_login(string $letter): array {
    $response = pbr_rest('auth/login', ['email'=>'push-'.$letter.'@example.invalid', 'password'=>'ci-push-fixture-only']);
    pbr_require($response->get_status() === 200 && !empty($response->get_data()['token']), 'Actual password login issues native session');
    return $response->get_data();
}
function pbr_body(string $installation, int $revision = 1): array {
    return ['binding_version'=>2, 'installation_id'=>str_repeat($installation,32),
        'installation_proof'=>hash('sha256','fixture-proof-'.$installation), 'revision'=>$revision,
        'operation'=>'register', 'platform'=>'android', 'client_id'=>'ci-installation-'.$installation,
        'token'=>'ci-device-token-'.str_repeat($installation,32), 'locale'=>'en'];
}
function pbr_rows(): array {
    global $wpdb;
    $raw = $wpdb->get_var($wpdb->prepare("SELECT option_value FROM {$wpdb->options} WHERE option_name=%s", 'mobishop_push_devices_v1'));
    pbr_require($wpdb->last_error === '', 'Read authoritative device registry');
    return $raw === null ? [] : maybe_unserialize($raw);
}
function pbr_user_lock(int $id): string {
    $method = new ReflectionMethod(MobiShop_Customer_Auth_Endpoint::class, 'session_lock_name');
    return $method->invoke(new MobiShop_Customer_Auth_Endpoint(), $id);
}
function pbr_owner(string $lock): ?int {
    global $wpdb;
    $owner = $wpdb->get_var($wpdb->prepare('SELECT IS_USED_LOCK(%s)', $lock));
    pbr_require($wpdb->last_error === '', 'Inspect actual advisory lock ownership');
    return $owner === null ? null : (int)$owner;
}
function pbr_lock(string $lock): void {
    global $wpdb;
    pbr_require((string)$wpdb->get_var($wpdb->prepare('SELECT GET_LOCK(%s, 0)', $lock)) === '1', 'Acquire orchestration lock on real database');
}
function pbr_unlock(string $lock): void {
    global $wpdb;
    pbr_require((string)$wpdb->get_var($wpdb->prepare('SELECT RELEASE_LOCK(%s)', $lock)) === '1', 'Release orchestration lock on real database');
}
function pbr_dispatch(int $owner): array {
    $GLOBALS['pbr_messages'] = [];
    $result = MobiShop_Push_Service::dispatch(['id'=>'ci-push-fixture', 'title'=>'Fixture only', 'message'=>'No real delivery', 'target_user_id'=>$owner]);
    return ['status'=>$result['status'], 'messages'=>$GLOBALS['pbr_messages']];
}

function pbr_bootstrap(array $input): void {
    pbr_paths();
    pbr_require(defined('DB_NAME') && DB_NAME === 'kidia_identity_ci'
        && defined('WP_ENVIRONMENT_TYPE') && WP_ENVIRONMENT_TYPE === 'local'
        && defined('DB_HOST') && (bool)preg_match('/^(127\.0\.0\.1|localhost)(:3306)?$/D', DB_HOST), 'Disposable local MySQL/MariaDB only');
    pbr_require(get_option('active_plugins') === ['woocommerce/woocommerce.php']
        && defined('WC_VERSION') && WC_VERSION === '10.9.4'
        && home_url('/', 'https') === 'https://kidia-identity.test/', 'Official pinned Woo on disposable site');
    pbr_require($GLOBALS['wpdb'] instanceof wpdb && $GLOBALS['wpdb']->is_mysql === true, 'Real WordPress MySQL driver');
    $_SERVER['HTTPS']='on'; $_SERVER['REMOTE_ADDR']='127.0.0.1';
    add_filter('pre_wp_mail', static fn()=>true, PHP_INT_MAX);
    // The MU plugin already blocks all outbound HTTP during WP bootstrap. This
    // later filter supplies responses only for the exact synthetic transport.
    add_filter('mobishop_firebase_api_base_url', static fn()=>'https://push-runtime.example.invalid');
    add_filter('pre_http_request', static function($pre, $args, $url) {
        if ($url === 'https://push-runtime.example.invalid/project' && ($args['method'] ?? '') === 'GET') {
            $data = ['firebase_project'=>['status'=>'ready','messaging_ready'=>true]];
        } elseif ($url === 'https://push-runtime.example.invalid/messages' && ($args['method'] ?? '') === 'POST') {
            foreach ($GLOBALS['pbr_observed_locks'] ?? [] as $lock) {
                pbr_require(pbr_owner($lock) === null, 'Provider HTTP handoff occurs after both leases are released');
            }
            $body = json_decode($args['body'], true, 512, JSON_THROW_ON_ERROR);
            $GLOBALS['pbr_messages'][] = ['target'=>$body['target'], 'scope'=>$body['data']['session_scope'] ?? ''];
            $data = ['ok'=>true];
        } else return new WP_Error('ci_network_disabled', 'No outbound HTTP in Push fixture.');
        return ['headers'=>[], 'body'=>wp_json_encode($data), 'response'=>['code'=>200,'message'=>'OK'], 'cookies'=>[]];
    }, PHP_INT_MAX, 3);
    $repo = realpath((string)getenv('GITHUB_WORKSPACE'));
    pbr_require($repo !== false && is_file($repo.'/tools/customer_identity/tests/push-binding-runtime-test.php'), 'Checked-out test source exists');
    require_once $repo.'/connectors/woocommerce/source/api/class-customer-auth-endpoint.php';
    require_once $repo.'/connectors/woocommerce/source/api/class-customer-account-deletion.php';
    require_once $repo.'/connectors/woocommerce/source/includes/class-mobishop-license-manager.php';
    require_once $repo.'/connectors/woocommerce/source/includes/class-mobishop-push-service.php';
    $auth = new MobiShop_Customer_Auth_Endpoint(); $auth->register();
    if (did_action('rest_api_init')) $auth->register_routes(); else rest_get_server();
    (new MobiShop_Push_Service())->register_routes();
    wp_set_current_user(0);
    $GLOBALS['pbr_observed_locks'] = $input['locks'] ?? [];
    if (!empty($input['observe_lock'])) {
        $lock = $input['observe_lock'];
        pbr_require((bool)preg_match('/^mobishop_(uml|data)_[a-f0-9]{32}$/D', $lock), 'Observe only production lease names');
        add_filter('query', static function(string $sql) use ($lock): string {
            if (str_starts_with($sql, 'SELECT GET_LOCK(') && str_contains($sql, "'".$lock."'")) {
                // Observation only: the real query is executed unchanged.
                fwrite(STDOUT,"KIDIA_PUSH_READY=1\n"); fflush(STDOUT);
            }
            return $sql;
        });
    }
}

function pbr_suite(): array {
    global $wpdb;
    $GLOBALS['pbr_checks'] = [];
    pbr_require(get_option('pbr_seed', false) === false && pbr_rows() === [], 'Fresh Push fixture, no reset or overwrite');
    add_option('pbr_seed', true, '', false);
    update_option('mobishop_license_state', ['activation_token'=>'synthetic-ci-not-a-license',
        'payload'=>['valid_until'=>gmdate('c',time()+3600), 'license'=>['status'=>'active']]], false);
    $ids=[];
    foreach (['a','b'] as $letter) {
        $id=wp_insert_user(['user_login'=>'ci-push-'.$letter,'user_email'=>'push-'.$letter.'@example.invalid',
            'user_pass'=>'ci-push-fixture-only','role'=>'customer']);
        pbr_require(!is_wp_error($id), 'Create synthetic Push customer'); $ids[$letter]=(int)$id;
    }
    $a=pbr_login('a'); $b=pbr_login('b'); $body=pbr_body('a'); $key=hash('sha256',$body['token']);
    $aLock=pbr_user_lock($ids['a']); $bLock=pbr_user_lock($ids['b']);
    $registry='mobishop_data_'.md5($wpdb->options.'|mobishop_push_devices_v1');
    $locks=[$aLock,$bLock,$registry]; $GLOBALS['pbr_observed_locks']=$locks;
    $connection=(int)$wpdb->get_var('SELECT CONNECTION_ID()');

    // Real registry contention: registration holds its user lease while blocked
    // on the option lease. The observing query hook never replaces either query.
    pbr_lock($registry); $child=pbr_start(['phase'=>'register','body'=>$body,'token'=>$a['token'],'observe_lock'=>$registry]);
    try {
        pbr_ready($child);
        pbr_check(pbr_owner($aLock)!==null && pbr_owner($aLock)!==$connection && pbr_owner($registry)===$connection,
            'Registration owns user lease before waiting for real registry lease');
        pbr_check(pbr_rows()===[], 'Blocked registry mutation has not written a partial registration');
    } finally { pbr_unlock($registry); }
    try { $registered=pbr_finish($child); } finally { pbr_abort($child); }
    pbr_check($registered['status']===200 && pbr_rows()[$key]['user_id']===$ids['a'], 'Registration commits verified A after registry lease release');
    foreach($locks as $lock)pbr_check(pbr_owner($lock)===null, 'Lease released after successful registration: '.substr($lock,0,13));
    $before=pbr_rows();
    $retry=pbr_rest('push/devices',$body,$a['token']);
    pbr_check($retry->get_status()===200 && pbr_rows()===$before,'Exact revision retry is idempotent in real option storage');

    // Another process commits B while this request has A in WordPress's option cache.
    wp_cache_delete('mobishop_push_devices_v1','options');
    $cached=get_option('mobishop_push_devices_v1'); $newer=$body; $newer['revision']=2;
    $switched=pbr_call(['phase'=>'register','body'=>$newer,'token'=>$b['token']]);
    pbr_check($switched['status']===200 && pbr_rows()[$key]['user_id']===$ids['b'], 'Independent WP process commits replacement account B');
    pbr_check(get_option('mobishop_push_devices_v1')===$cached && $cached[$key]['user_id']===$ids['a'], 'Original request really retains stale WordPress option cache');
    $sent=pbr_dispatch($ids['a']);
    pbr_check($sent['status']==='no_devices' && $sent['messages']===[], 'Stale A cache cannot deliver after authoritative B commit');
    $sent=pbr_call(['phase'=>'dispatch','owner'=>$ids['b'],'locks'=>$locks]);
    pbr_check(count($sent['messages'])===1 && $sent['messages'][0]===['target'=>$body['token'],'scope'=>$b['session_scope']],
        'B dispatch uses real licensed HTTP boundary and exact session scope without held leases');

    // A starts earlier but waits on its session lock; B reaches the registry first.
    $newer['revision']=3; pbr_lock($aLock);
    $child=pbr_start(['phase'=>'register','body'=>$body,'token'=>$a['token'],'observe_lock'=>$aLock]);
    try {
        pbr_ready($child);
        $bResult=pbr_rest('push/devices',$newer,$b['token']);
        pbr_check($bResult->get_status()===200 && pbr_rows()['binding_'.$body['installation_id']]['revision']===3,
            'B advances revision while old A request waits on independent user lock');
    } finally { pbr_unlock($aLock); }
    try { $late=pbr_finish($child); } finally { pbr_abort($child); }
    pbr_check($late['status']===409 && pbr_rows()[$key]['user_id']===$ids['b'], 'Delayed A cannot overwrite newer B in real database');

    // The initial authentication succeeded before logout. The actual locked
    // recheck must reject it after revocation, not merely trust that old context.
    $racing=pbr_login('a'); $racingBody=pbr_body('c');
    pbr_lock($aLock); $child=pbr_start(['phase'=>'register','body'=>$racingBody,'token'=>$racing['token'],'observe_lock'=>$aLock]);
    try {
        pbr_ready($child);
        $logout=pbr_rest('auth/logout',[],$racing['token']);
        pbr_check($logout->get_status()===200, 'Real logout commits while another request has a previously valid context');
    } finally { pbr_unlock($aLock); }
    try { $late=pbr_finish($child); } finally { pbr_abort($child); }
    pbr_check($late['status']===401 && !isset(pbr_rows()[hash('sha256',$racingBody['token'])]),
        'with_live_push_session rejects revoked context before registry write');

    $logout=pbr_rest('auth/logout',[],$a['token']);
    pbr_check($logout->get_status()===200 && pbr_rows()[$key]['enabled'] && pbr_rows()[$key]['user_id']===$ids['b'],
        'Late logout of A cannot detach replacement B');
    $logout=pbr_rest('auth/logout',[],$b['token']);
    pbr_check($logout->get_status()===200 && !pbr_rows()[$key]['enabled'], 'Logout disables exact current binding in actual registry');
    $sent=pbr_call(['phase'=>'dispatch','owner'=>$ids['b'],'locks'=>$locks]);
    pbr_check($sent['messages']===[], 'Logged-out session never reaches provider HTTP');

    // Expire real session rows through a second database connection while the
    // first request retains a valid-looking user_meta cache and captured context.
    $expiring=pbr_login('a'); $expiryBody=pbr_body('d');
    pbr_require(pbr_rest('push/devices',$expiryBody,$expiring['token'])->get_status()===200, 'Register expiry fixture');
    $auth=new MobiShop_Customer_Auth_Endpoint(); $request=new WP_REST_Request();
    $request->set_header('X-MobiShop-Session',$expiring['token']); $context=$auth->session_context_from_request($request);
    pbr_require(is_array($context), 'Capture real fresh session context');
    $primed=get_user_meta($ids['a'],'_mobishop_customer_sessions_v1',true);
    $writer=new wpdb(DB_USER,DB_PASSWORD,DB_NAME,DB_HOST);
    pbr_require((string)$writer->get_var($writer->prepare('SELECT GET_LOCK(%s, 0)',$aLock))==='1','Second real connection obtains expiry write lease');
    try {
        $sessions=maybe_unserialize($writer->get_var($writer->prepare("SELECT meta_value FROM {$wpdb->usermeta} WHERE user_id=%d AND meta_key=%s ORDER BY umeta_id ASC LIMIT 1",$ids['a'],'_mobishop_customer_sessions_v1')));
        $matched=0;
        foreach($sessions as &$session)if(hash_equals($context['session_hash'],$session['hash'])){
            $session['created']=min($session['created'],time()-120); $session['expires']=time()-1; $matched++;
        }unset($session);
        pbr_require($matched===1 && $writer->update($wpdb->usermeta,['meta_value'=>maybe_serialize($sessions)],['user_id'=>$ids['a'],'meta_key'=>'_mobishop_customer_sessions_v1'])===1,'Second connection expires exactly the captured session');
    } finally { $writer->query($writer->prepare('SELECT RELEASE_LOCK(%s)',$aLock)); $writer->close(); }
    pbr_check(get_user_meta($ids['a'],'_mobishop_customer_sessions_v1',true)===$primed, 'Real request user_meta cache remains stale after independent expiry write');
    $called=false; $guard=$auth->with_live_push_session($context,static function()use(&$called){$called=true;return true;});
    pbr_check(is_wp_error($guard) && $guard->get_error_data()['status']===401 && !$called, 'Actual locked session helper rejects expired persisted session and never invokes operation');
    $sent=pbr_dispatch($ids['a']); pbr_check($sent['messages']===[], 'Expired session cannot reach provider with stale user cache');

    // Registry timeout must fail closed and retain both current binding and
    // installation tombstone, then permit recovery once the real lock is free.
    $fresh=pbr_login('b'); $timeoutBody=pbr_body('e'); $before=pbr_rows();
    pbr_lock($registry); $child=pbr_start(['phase'=>'register','body'=>$timeoutBody,'token'=>$fresh['token'],'observe_lock'=>$registry]);
    try {
        pbr_ready($child); $unavailable=pbr_finish($child);
        pbr_check($unavailable['status']===503 && pbr_rows()===$before, 'Real registry lock timeout returns503 with no partial write');
        pbr_check(pbr_owner($bLock)===null, 'Registry timeout releases the already-acquired user lease');
    } finally { pbr_unlock($registry); pbr_abort($child); }
    pbr_check(pbr_rest('push/devices',$timeoutBody,$fresh['token'])->get_status()===200, 'Registration recovers after actual registry contention clears');
    $before=pbr_rows(); $wrong=$timeoutBody; $wrong['revision']=2; $wrong['installation_proof']=str_repeat('f',64);
    pbr_check(pbr_rest('push/devices',$wrong,$fresh['token'])->get_status()===403 && pbr_rows()===$before,
        'Wrong installation proof cannot mutate persisted ownership or revision');
    $detach=$timeoutBody; $detach['revision']=2; $detach['operation']='detach';
    unset($detach['token'],$detach['client_id']);
    pbr_check(pbr_rest('push/devices',$detach)->get_status()===200
        && !pbr_rows()[hash('sha256',$timeoutBody['token'])]['enabled']
        && pbr_rows()['binding_'.$timeoutBody['installation_id']]['revision']===2
        && pbr_rows()['binding_'.$timeoutBody['installation_id']]['user_id']===0,
        'Proof-only detach persists a user-zero ordering tombstone in real registry');
    pbr_check(pbr_rest('push/devices',$timeoutBody,$fresh['token'])->get_status()===409,
        'Late registration cannot reverse a newer persisted detach');
    foreach($locks as $lock)pbr_check(pbr_owner($lock)===null, 'No leaked MySQL lease at end: '.substr($lock,0,13));
    return ['checks'=>$GLOBALS['pbr_checks'],'database'=>$wpdb->db_version(),'provider'=>'HTTP stub only; no actual notification delivery'];
}

function pbr_worker(): array {
    $raw=stream_get_contents(STDIN,131073);
    pbr_require(strlen($raw)<=131072, 'Bounded worker input');
    $input=json_decode($raw,true,512,JSON_THROW_ON_ERROR);
    pbr_require(is_array($input), 'Structured worker input'); pbr_bootstrap($input);
    if($input['phase']==='suite')return pbr_suite();
    if($input['phase']==='register'){
        $result=pbr_rest('push/devices',$input['body'],$input['token']);
        return ['status'=>$result->get_status()];
    }
    if($input['phase']==='dispatch')return pbr_dispatch((int)$input['owner']);
    throw new RuntimeException('FAIL: Unsupported worker phase');
}

try {
    if(defined('ABSPATH'))echo 'KIDIA_PUSH_RESULT='.json_encode(pbr_worker(),JSON_THROW_ON_ERROR).PHP_EOL;
    else {
        pbr_paths(); $child=pbr_start(['phase'=>'suite']);
        try {$result=pbr_finish($child,120);}finally{pbr_abort($child);}
        foreach($result['checks'] as $label)echo 'PASS: '.$label.PHP_EOL;
        echo 'Real WordPress Push binding: '.count($result['checks']).' checks passed on '.$result['database'].'. Provider HTTP only is stubbed.'.PHP_EOL;
    }
} catch(Throwable $error) {
    $detail=$error instanceof RuntimeException && str_starts_with($error->getMessage(),'FAIL: ')
        ? $error->getMessage() : get_class($error).' at '.basename($error->getFile()).':'.$error->getLine();
    if(defined('ABSPATH'))echo 'KIDIA_PUSH_RESULT='.json_encode(['failure'=>$detail]).PHP_EOL;
    else fwrite(STDERR,$detail.PHP_EOL);
    exit(1);
}
