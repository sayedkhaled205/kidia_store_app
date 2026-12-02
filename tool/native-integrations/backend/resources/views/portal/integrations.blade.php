@extends('portal.layout')
@section('title', $ar ? 'الربط والخدمات | WooMobile' : 'Integrations | WooMobile')
@push('styles')
<link rel="stylesheet" href="{{ asset('account-integrations.css') }}?v=20261202-2">
@endpush
@section('body')
@include('portal.partials.account-header')
<div class="dashboard-shell">
    @include('portal.partials.account-sidebar', ['section' => 'integrations'])
    <main class="portal-main">
        <div class="integrations-workspace" lang="{{ $ar ? 'ar' : 'en' }}" dir="{{ $ar ? 'rtl' : 'ltr' }}">
            <div class="integration-heading">
                <div><span class="eyebrow">WOOMOBILE</span><h2>{{ $ar ? 'الربط والخدمات' : 'Integrations' }}</h2><p>{{ $ar ? 'حساباتك وخطوات الربط، في مكان واحد.' : 'Your accounts and setup steps, in one place.' }}</p></div>
            </div>
            <form class="integration-store-picker" method="get" action="{{ route('portal.integrations') }}">
                <input type="hidden" name="lang" value="{{ $ar ? 'ar' : 'en' }}">
                <label for="integration-store">{{ $ar ? 'المتجر' : 'Store' }}</label>
                <select id="integration-store" name="store" @disabled($stores->isEmpty())>
                    @foreach($stores as $storeOption)
                        <option value="{{ $storeOption->public_id }}" @selected($selectedStore?->id === $storeOption->id)>{{ $storeOption->name }}@if($storeOption->domain ?? '') — {{ $storeOption->domain }}@endif</option>
                    @endforeach
                </select>
                <button class="secondary-button" type="submit" @disabled($stores->isEmpty())>{{ $ar ? 'عرض' : 'Show' }}</button>
                <a class="integration-language" href="{{ route('portal.integrations', ['store' => $selectedStore?->public_id, 'lang' => $ar ? 'en' : 'ar']) }}" lang="{{ $ar ? 'en' : 'ar' }}">{{ $ar ? 'English' : 'العربية' }}</a>
            </form>
            @if(session('status'))<div class="integration-alert" role="status">{{ session('status') }}</div>@endif
            @if($errors->any())<div class="integration-alert error" role="alert"><ul>@foreach($errors->all() as $error)<li>{{ $error }}</li>@endforeach</ul></div>@endif
            @if(!$selectedStore)
                <div class="integration-empty"><h3>{{ $ar ? 'أضف متجرك أولًا' : 'Add your store first' }}</h3><p>{{ $ar ? 'بعد إضافة المتجر، ستظهر خدماته هنا.' : 'Your store services will appear here once you add it.' }}</p><a class="primary-button" href="{{ route('portal.stores.index') }}">{{ $ar ? 'متاجري' : 'My Stores' }}</a></div>
            @else
                <div class="integration-stage-line" aria-label="{{ $ar ? 'مراحل الربط' : 'Setup stages' }}">
                    <span><b>1 · {{ $ar ? 'ربط الحساب' : 'Connect account' }}</b>{{ $ar ? 'اختَر الحساب الخاص بمتجرك.' : 'Choose the account for your store.' }}</span>
                    <span><b>2 · {{ $ar ? 'تجهيز التطبيق' : 'Prepare app' }}</b>{{ $ar ? 'نتأكد من دعم التطبيق للخدمة.' : 'Check that your app supports the service.' }}</span>
                    <span><b>3 · {{ $ar ? 'وصول البيانات' : 'Check data' }}</b>{{ $ar ? 'تأكد من ظهور أحداث التجربة.' : 'Confirm your test events arrive.' }}</span>
                </div>
                @if(\Illuminate\Support\Facades\Route::has('portal.integrations.measurement') && isset($measurementPreferences))
                <form class="integration-card measurement-settings" method="post" action="{{ route('portal.integrations.measurement', ['store' => $selectedStore->public_id]) }}">
                    @csrf
                    <input type="hidden" name="version" value="{{ old('version', $measurementPreferences['version']) }}">
                    <input type="hidden" name="lang" value="{{ $ar ? 'ar' : 'en' }}">
                    <h3>{{ $ar ? 'تفعيل الخدمات داخل التطبيق' : 'Enable services in your app' }}</h3>
                    <p>{{ $ar ? 'نستخدم مشروع Firebase الحالي. اختَر الخدمات واحفظ؛ العميل يختار الموافقة من التطبيق. أول تفعيل يحتاج نسخة تدعم القياس، وبعدها اختيارات التفعيل تتحدث من هنا.' : 'We use your existing Firebase project. Choose services and save; customers choose consent in the app. First use needs a version with measurement support; later enablement changes are managed here.' }}</p>
                    <div class="measurement-options">
                        @foreach(['analytics' => ['Google Analytics', 'قياس استخدام التطبيق ومراحل التسوق', 'Measure app usage and shopping steps'], 'crashes' => ['Firebase Crashlytics', 'تقارير أعطال التطبيق', 'App crash reports'], 'performance' => ['Firebase Performance', 'قياس أوقات تحميل التطبيق', 'App loading measurements'], 'advertising' => ['Meta App Events', 'قياس إعلانات Facebook وInstagram', 'Measure Facebook and Instagram ads']] as $key => $choice)
                            <input type="hidden" name="{{ $key }}" value="0">
                            <label class="measurement-option"><input type="checkbox" name="{{ $key }}" value="1" @checked(old($key, $measurementPreferences[$key]))><span><strong>{{ $choice[0] }}</strong><small>{{ $ar ? $choice[1] : $choice[2] }}</small></span></label>
                        @endforeach
                    </div>
                    <details class="integration-guide" @if($measurementPreferences['advertising'] || $errors->has('advertising')) open @endif>
                        <summary>{{ $ar ? 'إعداد Meta مرة واحدة' : 'One-time Meta setup' }}</summary>
                        <label for="measurement-meta-id">{{ $ar ? 'App ID الخاص بتطبيقك على Meta' : 'Your Meta App ID' }}</label>
                        <input id="measurement-meta-id" name="meta_app_id" type="text" inputmode="numeric" pattern="[1-9][0-9]{0,63}" maxlength="64" value="{{ old('meta_app_id', $measurementPreferences['meta_app_id']) }}" dir="ltr" autocomplete="off">
                        <p>{{ $ar ? 'استخدم نفس App ID الموجود في إعداد دخول فيسبوك للتطبيق؛ لا تحتاج كلمة سر أو App Secret هنا. تغيير App ID يحتاج نسخة جديدة.' : 'Use the same App ID as your app’s Facebook sign-in setup. No password or App Secret is needed here. Changing the App ID requires a new app version.' }}</p>
                        <input type="hidden" name="meta_manual_events_only" value="0">
                        <label class="measurement-option"><input type="checkbox" name="meta_manual_events_only" value="1" @checked(old('meta_manual_events_only', $measurementPreferences['meta_manual_events_only']))><span>{{ $ar ? 'أوقفت Automatic App Events في إعدادات التطبيق داخل Meta Events Manager.' : 'I turned off Automatic App Events in this app’s Meta Events Manager settings.' }}</span></label>
                        <p>{{ $ar ? 'التطبيق يرسل أحداث التسوق المسموح بها فقط بعد موافقة العميل. على الآيفون يلزم أيضًا سماح التتبع من Apple.' : 'The app sends allowed shopping events only after customer consent. iPhone also requires Apple tracking permission.' }}</p>
                    </details>
                    <p class="integration-note">{{ $ar ? 'الحفظ لا يغيّر تسجيل الدخول أو الإشعارات، ولا يعني أن الأحداث وصلت. بعد تثبيت النسخة الداعمة، جرّب من التطبيق وراجع DebugView أو Test Events بالخطوات أدناه.' : 'Saving does not change sign-in or notifications, and does not prove events arrived. After installing a supporting version, test in the app and check DebugView or Test Events using the steps below.' }}</p>
                    <button class="primary-button" type="submit" @disabled($selectedStore->connection_status !== 'connected')>{{ $ar ? 'حفظ اختيارات الربط' : 'Save integration preferences' }}</button>
                </form>
                @endif
                <div class="integration-grid">
                    @foreach($guides as $provider => $guide)
                        @php($state = $states[$provider])
                        <section class="integration-card" id="integration-{{ $provider }}" aria-labelledby="integration-title-{{ $provider }}">
                            <div class="integration-card-head">
                                <span class="integration-brand {{ $provider }}" aria-hidden="true">{{ ['analytics' => 'G', 'google_ads' => '↗', 'meta' => '∞', 'firebase' => 'F'][$provider] }}</span>
                                <div><h3 id="integration-title-{{ $provider }}">{{ $guide['title'] }}</h3><p>{{ $guide['description'] }}</p></div>
                            </div>
                            <span class="integration-status {{ $state['tone'] }}">{{ $state['label'] }}</span>
                            <p>{{ $state['description'] }}</p>
                            @if(!empty($state['facts']))
                                <dl>@foreach($state['facts'] as $fact)<dt>{{ $fact['label'] }}</dt><dd>{{ $fact['value'] }}</dd>@endforeach</dl>
                            @endif
                            @if(!empty($state['actions']))
                                <div class="integration-actions">
                                    @foreach($state['actions'] as $action)
                                        <a class="{{ $loop->first ? 'primary-button' : 'secondary-button' }}" href="{{ $action['url'] }}" @if($action['external'] ?? false) target="_blank" rel="noopener noreferrer" @endif>{{ $action['label'] }}</a>
                                    @endforeach
                                </div>
                            @endif
                            @if(!empty($state['notice']))<p class="integration-note">{{ $state['notice'] }}</p>@endif
                            <details class="integration-guide">
                                <summary>{{ $ar ? 'طريقة الربط خطوة بخطوة' : 'Step-by-step setup' }}</summary>
                                <ol>
                                    @foreach($guide['steps'] as $step)
                                        <li><span class="integration-step-number" aria-hidden="true">{{ $loop->iteration }}</span><div><h4>{{ $step['title'] }}</h4><p>{{ $step['body'] }}</p>@if(!empty($step['url']))<a href="{{ $step['url'] }}" target="_blank" rel="noopener noreferrer">{{ $ar ? 'افتح الخطوة ↗' : 'Open this step ↗' }}</a>@endif</div></li>
                                    @endforeach
                                </ol>
                                <div class="integration-guide-links">@foreach($guide['links'] as $link)<a href="{{ $link['url'] }}" target="_blank" rel="noopener noreferrer">{{ $link['label'] }}</a>@endforeach</div>
                                <p class="integration-note">{{ $guide['note'] }}</p>
                            </details>
                        </section>
                    @endforeach
                </div>
            @endif
        </div>
    </main>
</div>
@endsection
