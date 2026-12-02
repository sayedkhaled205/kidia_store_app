package app.woomobile.measurement;

import android.content.Context;
import android.os.Bundle;
import com.facebook.FacebookSdk;
import com.facebook.appevents.AppEventsLogger;
import com.google.firebase.FirebaseApp;
import com.google.firebase.perf.FirebasePerformance;
import com.google.firebase.perf.metrics.Trace;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.math.BigDecimal;
import java.util.Currency;
import java.util.List;
import java.util.Map;
import java.util.HashMap;
import java.util.UUID;
import org.json.JSONArray;
import org.json.JSONObject;

public final class MeasurementPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private MethodChannel channel;
    private Context context;
    private boolean enabled = false;
    private final Map<String, Trace> traces = new HashMap<>();
    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "app.woomobile/measurement");
        channel.setMethodCallHandler(this);
        // Never alter authentication callbacks, Graph version or SDK app ID.
        AppEventsLogger.setFlushBehavior(AppEventsLogger.FlushBehavior.EXPLICIT_ONLY);
    }
    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        enabled = false;
        traces.clear();
        channel.setMethodCallHandler(null);
        context = null;
    }
    @Override public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        try {
            switch (call.method) {
                case "traceStart": {
                    String name = call.argument("name");
                    boolean ready = false;
                    for (FirebaseApp app : FirebaseApp.getApps(context)) {
                        if (app.getName().equals(FirebaseApp.DEFAULT_APP_NAME)) { ready = true; break; }
                    }
                    if (!ready || traces.size() >= 16 || !("product_load".equals(name) || "catalog_load".equals(name)) ||
                        !FirebasePerformance.getInstance().isPerformanceCollectionEnabled()) {
                        result.success(null); return;
                    }
                    Trace trace = FirebasePerformance.getInstance().newTrace(name);
                    String handle = UUID.randomUUID().toString();
                    trace.start(); traces.put(handle, trace);
                    result.success(handle); return;
                }
                case "traceFinish": {
                    String handle = call.argument("handle");
                    Trace trace = traces.remove(handle);
                    // Removing a canceled trace without stop never queues its
                    // metric; the SDK's listeners hold only weak references.
                    if (trace != null && Boolean.TRUE.equals(call.argument("send")) &&
                        FirebasePerformance.getInstance().isPerformanceCollectionEnabled()) trace.stop();
                    result.success(null); return;
                }
                case "requestPermission": result.success(true); return;
                case "configure": {
                    enabled = false;
                    traces.clear();
                    if (FacebookSdk.isInitialized()) {
                        FacebookSdk.setAutoLogAppEventsEnabled(false);
                        FacebookSdk.setAdvertiserIDCollectionEnabled(false);
                        AppEventsLogger.setFlushBehavior(AppEventsLogger.FlushBehavior.EXPLICIT_ONLY);
                        String requested = call.argument("app_id");
                        enabled = Boolean.TRUE.equals(call.argument("enabled"))
                            && requested != null && requested.matches("[1-9][0-9]{0,63}")
                            && requested.equals(FacebookSdk.getApplicationId())
                            // SDK18 may honor Events Manager's remote automatic-events setting.
                            // Require it OFF rather than pretending local=false overrides it.
                            && !FacebookSdk.getAutoLogAppEventsEnabled();
                    }
                    result.success(enabled); return;
                }
                case "event": {
                    if (!enabled || !FacebookSdk.isInitialized() || FacebookSdk.getAutoLogAppEventsEnabled()) {
                        result.success(null); return;
                    }
                    String name = call.argument("name");
                    String mapped = switch (name == null ? "" : name) {
                        case "view_item" -> "fb_mobile_content_view";
                        case "add_to_cart" -> "fb_mobile_add_to_cart";
                        case "begin_checkout" -> "fb_mobile_initiated_checkout";
                        case "purchase" -> "fb_mobile_purchase";
                        default -> null;
                    };
                    String currency = call.argument("currency");
                    Number rawValue = call.argument("value");
                    List<?> items = call.argument("items");
                    if (mapped == null || currency == null || !currency.matches("[A-Z]{3}") ||
                        rawValue == null || !Double.isFinite(rawValue.doubleValue()) || rawValue.doubleValue() < 0 ||
                        items == null || items.isEmpty() || items.size() > 200) throw new IllegalArgumentException();
                    JSONArray contents = new JSONArray();
                    int quantity = 0;
                    for (Object raw : items) {
                        if (!(raw instanceof Map<?, ?> item)) throw new IllegalArgumentException();
                        Object id = item.get("item_id"), count = item.get("quantity");
                        if (!(id instanceof String) || !((String)id).matches("[a-zA-Z0-9:_-]{1,100}") ||
                            !(count instanceof Integer) || (Integer)count < 1 || (Integer)count > 100000) throw new IllegalArgumentException();
                        contents.put(new JSONObject().put("id", id).put("quantity", count));
                        quantity += (Integer)count;
                    }
                    String order = call.argument("transaction_id");
                    if ("purchase".equals(name) ? order == null || !order.matches("[a-zA-Z0-9_-]{1,100}") : order != null)
                        throw new IllegalArgumentException();
                    Bundle params = new Bundle();
                    params.putString("fb_currency", currency);
                    params.putString("fb_content_type", "product");
                    params.putString("fb_content", contents.toString());
                    params.putInt("fb_num_items", quantity);
                    if (order != null) params.putString("fb_order_id", order);
                    AppEventsLogger logger = AppEventsLogger.newLogger(context);
                    if ("purchase".equals(name)) logger.logPurchase(BigDecimal.valueOf(rawValue.doubleValue()), Currency.getInstance(currency), params);
                    else logger.logEvent(mapped, rawValue.doubleValue(), params);
                    logger.flush();
                    result.success(null); return;
                }
                default: result.notImplemented();
            }
        } catch (Exception ignored) {
            enabled = false;
            result.error("measurement_unavailable", "Measurement is unavailable.", null);
        }
    }
}
