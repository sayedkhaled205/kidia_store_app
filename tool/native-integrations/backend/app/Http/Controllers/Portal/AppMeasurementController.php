<?php
namespace App\Http\Controllers\Portal;

use App\Http\Controllers\Controller;
use App\Models\Store;
use App\Services\AppMeasurement;
use App\Support\AppMeasurementPolicy;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

final class AppMeasurementController extends Controller
{
    public function update(Request $request, Store $store)
    {
        abort_unless((string) $store->user_id === (string) $request->user()->id, 404);
        $input = $request->validate([
            'version' => ['required', 'integer', 'min:0'], 'lang' => ['required', 'in:ar,en'],
            'analytics' => ['sometimes', 'boolean'], 'advertising' => ['sometimes', 'boolean'],
            'crashes' => ['sometimes', 'boolean'], 'performance' => ['sometimes', 'boolean'],
            'meta_manual_events_only' => ['sometimes', 'boolean'],
            'meta_app_id' => ['nullable', 'string', 'regex:/^[1-9][0-9]{0,63}$/D'],
        ]);
        $ar = $input['lang'] === 'ar';
        $prefs = ['meta_app_id' => $input['meta_app_id'] ?? ''];
        foreach (['analytics','advertising','crashes','performance','meta_manual_events_only'] as $key) $prefs[$key] = $request->boolean($key);
        if ($prefs['advertising'] && (!$prefs['meta_manual_events_only'] || $prefs['meta_app_id'] === '')) {
            throw ValidationException::withMessages(['advertising' => $ar ? 'أدخل App ID وأكّد إيقاف الأحداث التلقائية في Meta أولًا.' : 'Enter the App ID and confirm automatic events are off in Meta first.']);
        }
        DB::transaction(function () use ($request, $store, $input, $prefs, $ar) {
            $locked = Store::whereKey($store->id)->lockForUpdate()->firstOrFail();
            abort_unless((string) $locked->user_id === (string) $request->user()->id, 404);
            abort_unless($locked->connection_status === 'connected', 409);
            // Saving preferences never provisions a project, grants a permission,
            // changes Auth/Push identities or publishes an application design.
            try {
                $locked->settings = AppMeasurementPolicy::replace((array) $locked->settings, $prefs, (int) $input['version']);
            } catch (\DomainException $e) {
                throw ValidationException::withMessages(['version' => $ar ? 'الإعدادات اتغيّرت في صفحة تانية. أعد تحميل الصفحة قبل الحفظ.' : 'Settings changed in another page. Reload before saving.']);
            }
            $locked->save();
        });
        return redirect()->route('portal.integrations', ['store' => $store->public_id, 'lang' => $input['lang']])
            ->with('status', $ar ? 'تم حفظ اختيارات الربط. الإرسال يحتاج نسخة تطبيق داعمة وموافقة العميل؛ وصول الأحداث لم يُختبر بعد.' : 'Preferences saved. Sending needs a supporting app and customer consent; incoming events have not been verified.');
    }

    public function config(Request $request, Store $store, AppMeasurement $measurement)
    {
        abort_unless($store->connection_status === 'connected', 404);
        $input = $request->validate(['platform' => ['required', 'in:android,ios']]);
        return response()->json($measurement->publicConfig($store, $input['platform']))
            ->header('Cache-Control', 'no-store, private');
    }
}
