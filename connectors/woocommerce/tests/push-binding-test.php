<?php
/** Actual Auth/Push regression contracts with WordPress/cache/lease fixtures.
 * Run with php connectors/woocommerce/tests/push-binding-test.php.
 * MOBISHOP_CONNECTOR_TEST_ROOT may point at the freshly extracted package.
 * No provider/network calls: this is not proof of real MySQL concurrency.
 */
declare(strict_types=1);
$GLOBALS['review_options_db'] = [];
$GLOBALS['review_options_cache'] = [];
$GLOBALS['review_pending'] = [];
$GLOBALS['review_registry_order'] = [];
function get_option($key,$default=[]) {
    if (!array_key_exists($key,$GLOBALS['review_options_cache'])) {
        $GLOBALS['review_options_cache'][$key] = $GLOBALS['review_options_db'][$key] ?? $default;
    }
    return $GLOBALS['review_options_cache'][$key];
}
function update_option($key,$value,$autoload=false) {
    $GLOBALS['review_options_db'][$key]=$value;
    $GLOBALS['review_options_cache'][$key]=$value;
    return true;
}
function wp_json_encode($value) {return json_encode($value,JSON_THROW_ON_ERROR);}
function rest_sanitize_boolean($value) {return filter_var($value,FILTER_VALIDATE_BOOLEAN);}
function rest_ensure_response($value) {return $value instanceof WP_REST_Response?$value:new WP_REST_Response($value);}
function absint($value) {return abs((int)$value);}
function get_current_user_id() {return 8; /* A WP manager cookie cannot supply native owner. */}
function wc_get_customer_order_count($id) {$GLOBALS['review_customer_metric_reads'][]=$id;return 5;}
function wc_get_customer_total_spent($id) {$GLOBALS['review_customer_metric_reads'][]=$id;return 500;}
final class MobiShop_License_Manager {
    public function is_active(): bool {return true;}
    public function firebase_service_request($path,$method='GET',$body=[]) {
        if($path==='project')return ['firebase_project'=>['status'=>'ready','messaging_ready'=>true]];
        if($path!=='messages')throw new RuntimeException('Unexpected provider stub path');
        if(!empty($GLOBALS['mobishop_held_locks']))throw new RuntimeException('Provider invoked while fixture lease held');
        $GLOBALS['review_provider_messages'][]=$body;
        return ['message'=>'accepted-by-fixture-only'];
    }
}
final class MobiShop_Customer_Account_Deletion {
    public static function is_pending(int $id): bool {return !empty($GLOBALS['review_pending'][$id]);}
    public static function can_retain_user(int $id): bool {return $id===0 || isset($GLOBALS['mobishop_users'][$id])&&!self::is_pending($id);}
    public static function mutate_option(string $key,callable $mutate): array {
        global $wpdb;
        $GLOBALS['review_registry_order'][]=array_keys(array_filter($GLOBALS['mobishop_held_locks']??[]));
        if(!empty($GLOBALS['review_registry_busy']))throw new RuntimeException('fixture registry busy');
        $lock='mobishop_data_'.md5('wp_options|'.$key);
        if('1'!==(string)$wpdb->get_var($wpdb->prepare('SELECT GET_LOCK(%s, %d)',$lock,3))) throw new RuntimeException('fixture registry lock denied');
        try {
            // This boundary intentionally reads authoritative storage, matching production mutate_option.
            $current=$GLOBALS['review_options_db'][$key]??[];
            $next=$mutate($current);
            update_option($key,$next,false);
            return $next;
        } finally {$wpdb->query($wpdb->prepare('SELECT RELEASE_LOCK(%s)',$lock));}
    }
}
require __DIR__.'/auth-endpoint-contract-test.php';
$results=[];
function review_check(string $name,bool $condition,array $details=[]): void {
    $GLOBALS['results'][]=['name'=>$name,'passed'=>$condition,'details'=>$details];
    echo ($condition?'PASS ':'FAIL ').$name.PHP_EOL;
}
function error_status($response): int {return is_wp_error($response)?(int)($response->get_error_data()['status']??0):$response->status;}
function new_session(string $email,string $password): array {
    $GLOBALS['mobishop_transients']=[];
    $response=$GLOBALS['endpoint']->login(new WP_REST_Request(['email'=>$email,'password'=>$password]));
    if(is_wp_error($response))throw new RuntimeException('fixture login failed');
    return $response->data;
}
function reset_devices(): void {$GLOBALS['review_options_db']=[];$GLOBALS['review_options_cache']=[];$GLOBALS['review_registry_order']=[];}
function body(int $revision=1,string $id='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',string $proof='bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'): array {
    return ['binding_version'=>2,'installation_id'=>$id,'installation_proof'=>$proof,'revision'=>$revision,'operation'=>'register','platform'=>'android','client_id'=>'fixture-client-01','token'=>str_repeat('t',40),'locale'=>'en','test'=>false];
}
function register(array $body,string $session='',array $extraHeaders=[]) {
    return (new MobiShop_Push_Service())->register_device(new WP_REST_Request($body,$extraHeaders+($session!==''?['X-MobiShop-Session'=>$session]:[])));
}
function rows(): array {return $GLOBALS['review_options_db']['mobishop_push_devices_v1']??[];}
function device(array $body): array {return rows()[hash('sha256',$body['token'])]??[];}
function eligible(array $device): bool {
    $method=new ReflectionMethod(MobiShop_Push_Service::class,'eligible_device');
    return $method->invoke(null,$device);
}
function dispatch_fixture(array $payload): array {
    $GLOBALS['review_provider_messages']=[];
    $GLOBALS['review_customer_metric_reads']=[];
    $result=MobiShop_Push_Service::dispatch($payload+['id'=>'fixture-campaign','title'=>'Fixture','message'=>'Fixture only','audience'=>'all']);
    return ['result'=>$result,'messages'=>$GLOBALS['review_provider_messages'],'metrics'=>$GLOBALS['review_customer_metric_reads']];
}
$a=new_session('customer@example.com','correct-password');
$b=new_session('new@example.com','new-password');
$id='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';$proof=str_repeat('b',64);$v1=body();
reset_devices();
$response=register($v1,$a['token']);
review_check('authenticated owner is resolved from verified session',error_status($response)===200&&device($v1)['user_id']===7);
review_check('raw credential and installation proof absent from registry',!str_contains(serialize(rows()),$a['token'])&&!str_contains(serialize(rows()),$proof));
review_check('user lease precedes registry lease',count($GLOBALS['review_registry_order'])>0&&count($GLOBALS['review_registry_order'][0])===1&&str_starts_with($GLOBALS['review_registry_order'][0][0],'mobishop_uml_'));
$first=rows();$response=register($v1,$a['token']);
review_check('same operation revision retry is idempotent',error_status($response)===200&&rows()===$first);
$badProof=$v1;$badProof['installation_proof']=str_repeat('c',64);$badProof['revision']=2;
review_check('wrong installation proof rejected',error_status(register($badProof,$a['token']))===403&&rows()===$first);
$second=$v1;$second['revision']=2;
review_check('B replaces A with higher revision',error_status(register($second,$b['token']))===200&&device($second)['user_id']===$b['user']['id']);
$afterB=rows();
review_check('late A cannot replace B',error_status(register($v1,$a['token']))===409&&rows()===$afterB);
$conflict=$second;$conflict['locale']='ar';
review_check('same revision different request rejected',error_status(register($conflict,$b['token']))===409&&rows()===$afterB);
$foreign=body(1,str_repeat('d',32),str_repeat('e',64));
review_check('foreign installation cannot claim protected token',error_status(register($foreign,$a['token']))===409&&rows()===$afterB);
$callback=0;$oldAHash=hash_hmac('sha256',$a['token'],wp_salt('auth'));
MobiShop_Push_Service::unbind_session(7,$oldAHash,static function()use(&$callback){$callback++;return true;});
review_check('late A unbind preserves B and calls callback once',device($second)['enabled']===true&&device($second)['user_id']===$b['user']['id']&&$callback===1);
$detach=$second;$detach['operation']='detach';$detach['revision']=3;unset($detach['token'],$detach['client_id']);
review_check('proof-only detach disables token and keeps tombstone',error_status(register($detach))===200&&device($second)['enabled']===false&&rows()['binding_'.$id]['revision']===3&&rows()['binding_'.$id]['user_id']===0);
review_check('late B cannot undo newer detach',error_status(register($second,$b['token']))===409&&!device($second)['enabled']);
$guest=$v1;$guest['revision']=4;
review_check('explicit guest transition removes customer owner',error_status(register($guest))===200&&device($guest)['user_id']===0&&device($guest)['session_hash']==='');
$protected=rows();$legacy=['token'=>$v1['token'],'client_id'=>'fixture-client-01','platform'=>'android'];
review_check('legacy API cannot overwrite protected v2 token',error_status(register($legacy))>=400&&rows()===$protected);
$legacy['token']=str_repeat('z',40);
review_check('legacy cookie identity cannot become customer binding',error_status(register($legacy))===200&&device($legacy)['user_id']===0);
review_check('legacy rotation cannot retire v2 installation',device($v1)['enabled']===true);
$historicLegacy=device($legacy);$historicLegacy['user_id']=7;
$legacyRows=rows();$legacyRows[hash('sha256',$legacy['token'])]=$historicLegacy;update_option('mobishop_push_devices_v1',$legacyRows,false);
review_check('historical legacy row stays eligible for broadcast after upgrade',eligible($historicLegacy));
$invalid=$v1;$invalid['revision']=5;
review_check('present invalid X-session is401',error_status(register($invalid,'invalid-session'))===401);
$invalidBearer=$invalid;$invalidBearer['revision']=6;
review_check('present invalid Bearer must not silently become guest',error_status(register($invalidBearer,'',['Authorization'=>'Bearer invalid-session']))===401);
$validBearer=$v1;$validBearer['revision']=7;
review_check('valid Bearer uses existing verified owner resolver',error_status(register($validBearer,'',['Authorization'=>'Bearer '.$b['token']]))===200&&device($v1)['user_id']===$b['user']['id']);
reset_devices();
$raceSession=new_session('customer@example.com','correct-password');
$GLOBALS['mobishop_before_lock']=static function()use($raceSession){$GLOBALS['endpoint']->logout(new WP_REST_Request([],['X-MobiShop-Session'=>$raceSession['token']]));};
$response=register($v1,$raceSession['token']);
review_check('revocation between context and commit rejects binding',error_status($response)===401&&rows()===[]);
reset_devices();
$live=new_session('customer@example.com','correct-password');register($v1,$live['token']);$snapshot=device($v1);
review_check('live bound customer eligible',eligible($snapshot));
$userSessions=$GLOBALS['mobishop_user_meta_store'][7]['_mobishop_customer_sessions_v1'];
foreach($GLOBALS['mobishop_user_meta_store'][7]['_mobishop_customer_sessions_v1'] as &$session){if($session['hash']===hash_hmac('sha256',$live['token'],wp_salt('auth'))){$session['created']=time()-200;$session['expires']=time()-1;}}unset($session);
review_check('expired session cannot dispatch',!eligible($snapshot));
$GLOBALS['mobishop_user_meta_store'][7]['_mobishop_customer_sessions_v1']=$userSessions;
$GLOBALS['review_pending'][7]=true;
review_check('pending deletion cannot dispatch',!eligible($snapshot));unset($GLOBALS['review_pending'][7]);
$GLOBALS['mobishop_user_meta_store'][7]['_mobishop_auth_generation_v1']='different-generation';
review_check('revoked generation cannot dispatch',!eligible($snapshot));unset($GLOBALS['mobishop_user_meta_store'][7]['_mobishop_auth_generation_v1']);
wp_cache_delete(7,'user_meta');
$cachedBeforeSwitch=$GLOBALS['review_options_cache'];register($second,$b['token']);$dbAfterSwitch=rows();
$GLOBALS['review_options_cache']=$cachedBeforeSwitch; // Old dispatch request cache after another request committed B.
$staleEligible=eligible($snapshot);
review_check('dispatch rejects stale cached A after authoritative B commit',!$staleEligible,['returned_eligible'=>$staleEligible,'authoritative_owner'=>$dbAfterSwitch[hash('sha256',$v1['token'])]['user_id'],'cached_owner'=>$snapshot['user_id']]);
$GLOBALS['review_options_cache']=[];
review_check('fresh cache rejects old A snapshot',!eligible($snapshot));
reset_devices();register($v1,$live['token']);$snapshot=device($v1);
$proofOnly=$v1;$proofOnly['operation']='detach';$proofOnly['revision']=2;
review_check('detach cannot carry customer credential',error_status(register($proofOnly,$live['token']))===400);
$before=rows();$GLOBALS['mobishop_deny_lock']=true;
review_check('denied lock cannot commit registration',error_status(register($second,$live['token']))===503&&rows()===$before);$GLOBALS['mobishop_deny_lock']=false;
MobiShop_Push_Service::unbind_session(7,hash_hmac('sha256',$live['token'],wp_salt('auth')),static fn()=>true);
review_check('exact session unbind disables own row and keeps revision',!device($v1)['enabled']&&isset(rows()['binding_'.$id]));
reset_devices();register($v1);$seed=rows();$template=device($v1);
// Seed the historical upper bound then perform one actual valid rotation.
for($i=0;$i<4999;$i++){$token='fixture-rotation-'.str_pad((string)$i,20,'0',STR_PAD_LEFT);$old=$template;$old['token']=$token;$old['enabled']=false;$seed[hash('sha256',$token)]=$old;}
update_option('mobishop_push_devices_v1',$seed,false);$rotate=$v1;$rotate['revision']=2;$rotate['token']=str_repeat('r',40);$capacityResponse=register($rotate);
$tokenCount=count(array_filter(rows(),static fn($row)=>!empty($row['token'])));
review_check('v2 token rotation retains bounded device history', $tokenCount<=5000,['token_rows'=>$tokenCount,'installation_count'=>1]);
review_check('capacity error is explicit and does not overwrite tombstone or current token',error_status($capacityResponse)===503&&rows()===$seed);
$existingAtCapacity=$v1;$existingAtCapacity['revision']=2;
review_check('existing token can refresh its owner/revision at capacity',error_status(register($existingAtCapacity))===200&&rows()['binding_'.$id]['revision']===2);
$detachAtCapacity=$existingAtCapacity;$detachAtCapacity['revision']=3;$detachAtCapacity['operation']='detach';
review_check('detach still works at capacity',error_status(register($detachAtCapacity))===200&&!device($v1)['enabled']);
reset_devices();
$forged=$v1;$forged['customer_id']=7;$forged['user_id']=7;
register($forged);
review_check('body customer_id or user_id cannot claim a native owner',device($forged)['user_id']===0);
$targeted=dispatch_fixture(['target_user_id'=>7]);
review_check('forged guest owner cannot receive targeted customer push',count($targeted['messages'])===0&&$targeted['result']['status']==='no_devices');
reset_devices();register($v1,$live['token']);
$historical=['token'=>str_repeat('l',40),'platform'=>'android','client_id'=>'historic-client-01','enabled'=>true,'test'=>true,'user_id'=>7,'updated_at'=>time()];
$allRows=rows();$allRows[hash('sha256',$historical['token'])]=$historical;update_option('mobishop_push_devices_v1',$allRows,false);
$targeted=dispatch_fixture(['target_user_id'=>7]);
review_check('actual specific-customer dispatch excludes legacy user_id but sends verified owner',array_column($targeted['messages'],'target')===[$v1['token']]);
$customerAudience=dispatch_fixture(['audience'=>'customers']);
review_check('actual customers audience excludes legacy user_id',array_column($customerAudience['messages'],'target')===[$v1['token']]);
$segment=dispatch_fixture(['audience'=>'segment','segment'=>['min_orders'=>1,'min_spent'=>1]]);
review_check('actual purchase segment excludes unverified legacy customer',array_column($segment['messages'],'target')===[$v1['token']]&&$segment['metrics']===[7,7]);
$broadcast=dispatch_fixture(['audience'=>'all']);$broadcastTokens=array_column($broadcast['messages'],'target');sort($broadcastTokens);$expected=[$v1['token'],$historical['token']];sort($expected);
review_check('actual all broadcast preserves historical legacy device', $broadcastTokens===$expected);
$testAudience=dispatch_fixture(['audience'=>'test']);
review_check('actual test broadcast preserves legacy test registration',array_column($testAudience['messages'],'target')===[$historical['token']]);
review_check('provider receives session_scope only from verified stored binding',($targeted['messages'][0]['data']['session_scope']??'')===$live['session_scope']);
reset_devices();
$sameOwnerFirst=new_session('customer@example.com','correct-password');
$sameOwnerSecond=new_session('customer@example.com','correct-password');
$firstPhone=$v1;
$secondPhone=body(1,str_repeat('d',32),str_repeat('e',64));$secondPhone['token']=str_repeat('s',40);
register($firstPhone,$sameOwnerFirst['token']);register($secondPhone,$sameOwnerSecond['token']);
$endpoint->logout(new WP_REST_Request([],['X-MobiShop-Session'=>$sameOwnerFirst['token']]));
review_check('logout removes exact session binding without disabling same-customer other phone',!device($firstPhone)['enabled']&&device($secondPhone)['enabled']);
review_check('other phone same-customer session remains authorized and dispatchable',!is_wp_error($endpoint->authenticate_route(new WP_REST_Request([],['X-MobiShop-Session'=>$sameOwnerSecond['token']])))&&eligible(device($secondPhone)));
$before=rows();$secondPhone['revision']=2;$GLOBALS['review_registry_busy']=true;
$registryBusy=register($secondPhone,$sameOwnerSecond['token']);unset($GLOBALS['review_registry_busy']);
review_check('registry lease failure after user lease cannot partially commit',error_status($registryBusy)===503&&rows()===$before&&empty($GLOBALS['mobishop_held_locks']));
// Account deletion removes owned token rows, but the user-zero ordering record survives.
$afterDeletion=array_filter(rows(),static fn($row)=>(int)($row['user_id']??0)!==7);update_option('mobishop_push_devices_v1',$afterDeletion,false);
$lateOldOperation=$firstPhone;
review_check('account deletion retains installation ordering tombstone',isset(rows()['binding_'.$id])&&rows()['binding_'.$id]['user_id']===0);
review_check('new account cannot replay old installation revision after deletion',error_status(register($lateOldOperation,$b['token']))===409&&rows()===$afterDeletion);
review_check('all user and registry fixture leases released',empty($GLOBALS['mobishop_held_locks']));
$failed=array_values(array_filter($results,static fn($row)=>!$row['passed']));
echo json_encode(['checks'=>count($results),'passed'=>count($results)-count($failed),'failed'=>count($failed)]).PHP_EOL;
exit(count($failed)?1:0);
