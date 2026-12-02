import Flutter
import UIKit
import FirebaseAnalytics
import FirebasePerformance

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // SDK collection choices persist between processes. Recheck the store and
    // device choice in Dart before allowing this launch to collect measurements.
    Analytics.setAnalyticsCollectionEnabled(false)
    Performance.sharedInstance().isDataCollectionEnabled = false
    Performance.sharedInstance().isInstrumentationEnabled = false
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
