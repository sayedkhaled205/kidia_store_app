import Flutter
import UIKit
import Photos
import ImageIO
import StoreKit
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
    let updates = FlutterMethodChannel(
      name: "app.woomobile/store_update",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    updates.setMethodCallHandler { call, result in
      guard call.method == "check" || call.method == "installedBuild" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard Bundle.main.appStoreReceiptURL?.lastPathComponent != "sandboxReceipt",
            let id = Bundle.main.bundleIdentifier,
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
      else {
        result(nil)
        return
      }
      if call.method == "installedBuild" {
        result("ios:\(id):\(version):\(build)")
        return
      }
      Task { @MainActor in
        // Device language and location can differ from the Apple account's store.
        guard let region = await StoreKit.Storefront.current?.countryCode else {
          result(nil)
          return
        }
        result(["bundleId": id, "version": version, "region": region,
                "os": UIDevice.current.systemVersion])
      }
    }
    let photos = FlutterMethodChannel(
      name: "app.woomobile/product_photos",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    photos.setMethodCallHandler { call, result in
      guard call.method == "save" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let data = (call.arguments as? FlutterStandardTypedData)?.data,
            let image = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(image) > 0 else {
        result(FlutterError(code: "invalid", message: nil, details: nil))
        return
      }
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        guard status == .authorized || status == .limited else {
          DispatchQueue.main.async {
            result(FlutterError(code: "denied", message: nil, details: nil))
          }
          return
        }
        // Photos doesn't accept WebP as an asset on all supported iOS releases.
        // Keep the original pixel dimensions when converting that format.
        var resource = data
        if let type = CGImageSourceGetType(image), type as String == "org.webmproject.webp",
           let png = UIImage(data: data)?.pngData() {
          resource = png
        }
        let photo = resource
        PHPhotoLibrary.shared().performChanges({
          PHAssetCreationRequest.forAsset().addResource(with: .photo, data: photo, options: nil)
        }) { success, _ in
          DispatchQueue.main.async {
            if success {
              result(true)
            } else {
              result(FlutterError(code: "save_failed", message: nil, details: nil))
            }
          }
        }
      }
    }
  }
}
