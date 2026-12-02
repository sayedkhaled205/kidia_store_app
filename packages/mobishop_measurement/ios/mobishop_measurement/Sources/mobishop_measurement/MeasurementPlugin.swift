import Flutter
import UIKit
import FBSDKCoreKit
import AppTrackingTransparency
import FirebaseCore
import FirebasePerformance

public final class MeasurementPlugin: NSObject, FlutterPlugin {
  private var enabled = false
  private var traces: [String: Trace] = [:]
  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    enabled = false
    traces.removeAll()
  }
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "app.woomobile/measurement", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(MeasurementPlugin(), channel: channel)
    AppEvents.shared.flushBehavior = .explicitOnly
  }
  private var allowed: Bool {
    if #available(iOS 14, *) { return ATTrackingManager.trackingAuthorizationStatus == .authorized }
    return false
  }
  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "traceStart":
      guard FirebaseApp.app() != nil, traces.count < 16,
            let name = args["name"] as? String, ["product_load", "catalog_load"].contains(name),
            Performance.sharedInstance().isDataCollectionEnabled,
            let trace = Performance.sharedInstance().trace(name: name) else { result(nil); return }
      let handle = UUID().uuidString
      trace.start(); traces[handle] = trace
      result(handle)
    case "traceFinish":
      guard let handle = args["handle"] as? String,
            let trace = traces.removeValue(forKey: handle) else { result(nil); return }
      // Releasing without stop discards the custom metric and its observer.
      if args["send"] as? Bool == true && FirebaseApp.app() != nil && Performance.sharedInstance().isDataCollectionEnabled { trace.stop() }
      result(nil)
    case "requestPermission":
      if #available(iOS 14, *) {
        guard UIApplication.shared.applicationState == .active else { result(false); return }
        ATTrackingManager.requestTrackingAuthorization { status in
          DispatchQueue.main.async { result(status == .authorized) }
        }
      } else { result(false) }
    case "configure":
      enabled = false
      traces.removeAll()
      Settings.shared.isAutoLogAppEventsEnabled = false
      Settings.shared.isAdvertiserIDCollectionEnabled = false
      AppEvents.shared.flushBehavior = .explicitOnly
      if let appID = args["app_id"] as? String,
         appID.range(of: "^[1-9][0-9]{0,63}$", options: .regularExpression) != nil {
        enabled = args["enabled"] as? Bool == true && allowed &&
          appID == Settings.shared.appID && !Settings.shared.isAutoLogAppEventsEnabled
      }
      result(enabled)
    case "event":
      guard enabled && allowed && !Settings.shared.isAutoLogAppEventsEnabled else { result(nil); return }
      let events = ["view_item":"fb_mobile_content_view", "add_to_cart":"fb_mobile_add_to_cart",
                    "begin_checkout":"fb_mobile_initiated_checkout", "purchase":"fb_mobile_purchase"]
      guard let name = args["name"] as? String, let mapped = events[name],
            let currency = args["currency"] as? String,
            currency.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil,
            let value = args["value"] as? Double, value.isFinite && value >= 0,
            let items = args["items"] as? [[String:Any]], !items.isEmpty && items.count <= 200 else {
        result(FlutterError(code:"invalid_event", message:"Invalid measurement event.", details:nil)); return
      }
      var contents = [[String:Any]]()
      var quantity = 0
      for item in items {
        guard let id = item["item_id"] as? String,
              id.range(of:"^[a-zA-Z0-9:_-]{1,100}$", options:.regularExpression) != nil,
              let count = item["quantity"] as? Int, count > 0 && count <= 100000 else {
          result(FlutterError(code:"invalid_event", message:"Invalid measurement event.", details:nil)); return
        }
        contents.append(["id":id, "quantity":count]); quantity += count
      }
      let order = args["transaction_id"] as? String
      guard name == "purchase" ? order?.range(of:"^[a-zA-Z0-9_-]{1,100}$", options:.regularExpression) != nil : order == nil,
            let data = try? JSONSerialization.data(withJSONObject:contents),
            let content = String(data:data, encoding:.utf8) else {
        result(FlutterError(code:"invalid_event", message:"Invalid measurement event.", details:nil)); return
      }
      var params: [AppEvents.ParameterName:Any] = [
        AppEvents.ParameterName(rawValue:"fb_currency"):currency,
        AppEvents.ParameterName(rawValue:"fb_content_type"):"product",
        AppEvents.ParameterName(rawValue:"fb_content"):content,
        AppEvents.ParameterName(rawValue:"fb_num_items"):quantity]
      if let order { params[AppEvents.ParameterName(rawValue:"fb_order_id")] = order }
      if name == "purchase" { AppEvents.shared.logPurchase(amount: value, currency:currency, parameters:params) }
      else { AppEvents.shared.logEvent(AppEvents.Name(rawValue:mapped), valueToSum:value, parameters:params) }
      AppEvents.shared.flush()
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }
}
