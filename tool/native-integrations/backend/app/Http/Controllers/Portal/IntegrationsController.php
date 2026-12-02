<?php

namespace App\Http\Controllers\Portal;

use App\Http\Controllers\Controller;
use App\Services\GoogleAnalyticsOAuth;
use App\Services\StoreNotifications;
use App\Support\IntegrationGuides;
use App\Support\AppMeasurementPolicy;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Http;

final class IntegrationsController extends Controller
{
    public function index(Request $request, StoreNotifications $notifications, GoogleAnalyticsOAuth $oauth)
    {
        $input = $request->validate([
            'store' => ['nullable', 'uuid'],
            'lang' => ['nullable', 'in:ar,en'],
            'check' => ['nullable', 'in:google_ads'],
        ]);
        // Account connections are owner-only, matching the existing Analytics flow.
        $stores = $request->user()->stores()->orderBy('name')->get(['id', 'public_id', 'name', 'domain']);
        $selectedStore = !empty($input['store'])
            ? $request->user()->stores()->where('public_id', $input['store'])->firstOrFail()
            : ($stores->first() ? $request->user()->stores()->whereKey($stores->first()->id)->firstOrFail() : null);
        $ar = ($input['lang'] ?? 'en') === 'ar';
        $t = static fn(string $en, string $arabic): string => $ar ? $arabic : $en;
        $states = [];
        if ($selectedStore) {
            $project = $notifications->project($selectedStore);
            $link = (array) data_get($project?->metadata ?? [], 'google_analytics', []);
            $property = (string) ($link['property'] ?? '');
            $hasProperty = preg_match('#^properties/[0-9]+$#D', $property) === 1;
            $linked = ($link['status'] ?? '') === 'linked' && $hasProperty;
            $publicReady = (bool) config('google_analytics.public_ready', false);
            $canConnect = $publicReady || $request->user()->isAdmin();
            $storeId = $selectedStore->public_id;
            $action = static fn(string $label, string $url, bool $external = false): array => compact('label', 'url', 'external');

            $states['analytics'] = [
                'tone' => $linked ? 'connected' : 'pending',
                'label' => $linked ? $t('Account linked', 'الحساب مربوط') : $t('Not connected', 'غير مربوط'),
                'description' => $linked
                    ? $t('Your app project has an Analytics connection. Incoming app data has not been verified here.', 'مشروع تطبيقك مربوط بـAnalytics. وصول بيانات التطبيق لم يتم التحقق منه هنا.')
                    : $t('Choose your Google account. WooMobile guides you through linking the existing app project.', 'اختَر حساب Google، وWooMobile يساعدك في ربط مشروع تطبيقك الحالي.'),
                'actions' => $canConnect ? [$action($linked ? $t('Manage connection', 'إدارة الربط') : $t('Connect with Google', 'ربط حساب Google'), url('/account/analytics/'.$storeId))] : [],
                'facts' => $hasProperty ? [['label' => $t('Analytics property', 'ملف Analytics'), 'value' => substr($property, 11)]] : [],
                'notice' => !$publicReady
                    ? $t('Google connection is in Preview for approved testers while Google verification is pending.', 'الربط بجوجل حاليًا تجريبي للمستخدمين المعتمدين، لحين إكمال مراجعة Google.')
                    : $t('App measurement requires an app version with Analytics support. Connecting the account alone does not enable it.', 'قياس بيانات التطبيق يحتاج نسخة تدعم Analytics. ربط الحساب وحده لا يفعّل القياس.'),
            ];
            if (!$hasProperty && !empty($link['creation_started'])) {
                $states['analytics']['tone'] = 'error';
                $states['analytics']['label'] = $t('Setup result needs review', 'نتيجة الإعداد تحتاج مراجعة');
                $states['analytics']['description'] = $t('Google has not confirmed the previous setup. Contact WooMobile support to review it before trying again.', 'Google لم يؤكد نتيجة الإعداد السابق. تواصل مع دعم WooMobile لمراجعتها قبل المحاولة من جديد.');
                $states['analytics']['actions'] = [];
            } elseif ($linked) {
                $states['analytics']['actions'][] = $action($t('Open reports', 'فتح التقارير'), 'https://analytics.google.com/analytics/web/#/p'.substr($property, 11), true);
            } elseif (in_array($link['status'] ?? '', ['preparing', 'retry_required'], true)) {
                $states['analytics']['label'] = ($link['status'] === 'preparing') ? $t('Setup in progress', 'إعداد الربط جارٍ') : $t('Setup needs attention', 'إعداد الربط يحتاج مراجعة');
                $states['analytics']['description'] = $t('A setup attempt already exists. Open the connection page to check or resume it with the same Analytics account.', 'يوجد طلب ربط سابق. افتح صفحة الربط لفحصه أو استكماله بنفس حساب Analytics.');
                if ($canConnect) $states['analytics']['actions'][0]['label'] = $t('Continue setup', 'استكمال الربط');
            }

            $states['google_ads'] = [
                'tone' => 'pending', 'label' => $t('Link not checked', 'الربط لم يُفحص'),
                'description' => $t('Link Google Ads from your Analytics account, then check the connection here.', 'اربط Google Ads من حساب Analytics، ثم افحص الربط من هنا.'),
                'actions' => [$action($t('Open Google Analytics', 'فتح Google Analytics'), 'https://analytics.google.com/', true)],
                'notice' => $t('A linked advertising account is separate from verified purchase conversions. No campaign is created by this page.', 'ربط حساب الإعلانات يختلف عن التحقق من قياس المشتريات. هذه الصفحة لا تنشئ حملات إعلانية.'),
            ];
            if ($linked && $canConnect) {
                $states['google_ads']['actions'][] = $action($t('Check link', 'فحص الربط'), route('portal.integrations', ['store' => $storeId, 'lang' => $ar ? 'ar' : 'en', 'check' => 'google_ads']).'#integration-google_ads');
            }
            if (($input['check'] ?? '') === 'google_ads') {
                $selection = $oauth->selection($request, $storeId);
                if (!$canConnect && !$selection) {
                    $states['google_ads']['description'] = $t('Link verification is available to approved testers during the Google Preview. It will be available to your account after public access opens.', 'فحص الربط متاح للمستخدمين المعتمدين أثناء المرحلة التجريبية مع Google. سيتاح لحسابك بعد فتح الربط للجميع.');
                } elseif (!$linked || !$selection) {
                    $states['google_ads']['description'] = $t('Connect Analytics and choose your Google account again to check its advertising links securely.', 'اربط Analytics واختَر حساب Google من جديد لفحص حسابات الإعلانات المرتبطة بأمان.');
                } else {
                    try {
                        $ads = $this->googleAdsLinks(decrypt($selection['access']), $property);
                        $states['google_ads']['tone'] = $ads ? 'connected' : 'pending';
                        $states['google_ads']['label'] = $ads ? $t('Link verified', 'تم التحقق من الربط') : $t('No linked account found', 'لم يظهر حساب إعلانات مربوط');
                        $states['google_ads']['description'] = $ads
                            ? $t('Google confirmed these linked advertising accounts just now. Conversion delivery still needs testing.', 'Google أكد الحسابات المرتبطة الآن. وصول الإحالات الناجحة ما زال يحتاج اختبارًا.')
                            : $t('Google returned no advertising links for this app property. Follow the steps below to add one.', 'لم يرجع Google حسابات إعلانات مرتبطة بملف التطبيق. اتبع الخطوات أدناه لإضافة الربط.');
                        $states['google_ads']['facts'] = array_map(static fn($id) => ['label' => $t('Google Ads account', 'حساب Google Ads'), 'value' => $id], $ads);
                    } catch (\Throwable $e) {
                        // Do not expose provider responses, access tokens or exception context.
                        $states['google_ads']['tone'] = 'error';
                        $states['google_ads']['label'] = $t('Could not verify', 'تعذر التحقق');
                        $states['google_ads']['description'] = $t('Google could not confirm the links. Choose your Google account again, check its access, and retry.', 'تعذر تأكيد الربط من Google. اختَر حساب Google من جديد وراجع صلاحياته، ثم أعد المحاولة.');
                    }
                }
            }

            $states['meta'] = [
                'tone' => 'pending', 'label' => $t('App setup required', 'يلزم إعداد التطبيق'),
                'description' => $t('Facebook and Instagram use one Meta App Events connection. Website Pixel or Facebook sign-in alone does not verify app events.', 'فيسبوك وإنستجرام يستخدمان ربط Meta App Events واحدًا. بيكسل الموقع أو تسجيل الدخول بفيسبوك وحده لا يؤكد عمل أحداث التطبيق.'),
                'actions' => [$action($t('Open Meta setup', 'فتح إعدادات Meta'), 'https://developers.facebook.com/apps/', true), $action($t('Test app events', 'اختبار أحداث التطبيق'), 'https://developers.facebook.com/tools/app-ads-helper/', true)],
                'notice' => $t('Direct Meta connection is not available in WooMobile yet. Follow the guide below; events require a supporting app update and user tracking choices.', 'الربط المباشر بـMeta غير متاح في WooMobile بعد. اتبع الدليل أدناه؛ إرسال الأحداث يحتاج تحديثًا داعمًا للتطبيق ومراعاة اختيارات المستخدم للتتبع.'),
            ];
            $ready = $project && $project->status === 'ready';
            $projectId = (string) ($project?->google_project_id ?? '');
            $safeProject = preg_match('/^[a-z][a-z0-9-]{4,61}[a-z0-9]$/D', $projectId) === 1;
            $states['firebase'] = [
                'tone' => $ready ? 'connected' : 'pending',
                'label' => $ready ? $t('App project configured', 'مشروع التطبيق جاهز') : ($project && in_array($project->status, ['pending', 'provisioning', 'preparing', 'queued'], true) ? $t('App project being prepared', 'جارٍ تجهيز مشروع التطبيق') : $t('App project needs setup', 'مشروع التطبيق يحتاج إعدادًا')),
                'description' => $t('Keep the Firebase project already used for app sign-in and notifications. Crashlytics and Performance need their own app support.', 'حافظ على مشروع Firebase المستخدم للدخول والإشعارات. تقارير الأعطال والأداء تحتاج دعمًا منفصلًا داخل التطبيق.'),
                'facts' => $safeProject ? [['label' => $t('Firebase project', 'مشروع Firebase'), 'value' => $projectId]] : [],
                'actions' => [$action($t('Open Firebase', 'فتح Firebase'), $safeProject ? 'https://console.firebase.google.com/project/'.$projectId.'/overview' : 'https://console.firebase.google.com/', true)],
                'notice' => $t('Crash and performance data are not verified here. A supporting app update and a QA test are required before reporting them as active.', 'بيانات الأعطال والأداء غير متحقق منها هنا. يلزم تحديث داعم للتطبيق واختبار قبل اعتبارها تعمل.'),
            ];
        }
        return response()->view('portal.integrations', [
            'stores' => $stores, 'selectedStore' => $selectedStore, 'ar' => $ar,
            'guides' => IntegrationGuides::all($ar ? 'ar' : 'en'), 'states' => $states,
            'measurementPreferences' => AppMeasurementPolicy::read((array) ($selectedStore?->settings ?? [])),
        ])->header('Cache-Control', 'no-store, private')->header('Referrer-Policy', 'no-referrer');
    }

    private function googleAdsLinks(string $token, string $property): array
    {
        $ids = []; $page = '';
        for ($i = 0; $i < 3; $i++) {
            $response = Http::withToken($token)->timeout(15)->get('https://analyticsadmin.googleapis.com/v1alpha/'.$property.'/googleAdsLinks', array_filter(['pageSize' => 200, 'pageToken' => $page]));
            if (!$response->successful()) throw new \RuntimeException('Advertising links unavailable.');
            foreach ($response->json('googleAdsLinks', []) as $link) {
                if (preg_match('/^[0-9]{1,20}$/D', (string) ($link['customerId'] ?? ''))) $ids[] = (string) $link['customerId'];
            }
            $page = (string) $response->json('nextPageToken', '');
            if ($page === '') return array_values(array_unique($ids));
        }
        throw new \RuntimeException('Advertising link list incomplete.');
    }
}
