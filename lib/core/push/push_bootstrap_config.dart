final class PushBootstrapConfig {
  const PushBootstrapConfig({
    required this.enabled,
    required this.clientReady,
    required this.registrationUrl,
    required this.eventsUrl,
    required this.firebase,
  });

  factory PushBootstrapConfig.fromJson(Map<String, dynamic> json) {
    final Object? rawOptions = json['firebaseOptions'];
    return PushBootstrapConfig(
      enabled: json['enabled'] == true,
      clientReady: json['clientReady'] == true,
      registrationUrl: _httpsUrl(json['registrationUrl']),
      eventsUrl: _httpsUrl(json['eventsUrl']),
      firebase: rawOptions is Map<String, dynamic>
          ? FirebaseClientOptions.fromJson(rawOptions)
          : null,
    );
  }

  final bool enabled;
  final bool clientReady;
  final Uri? registrationUrl;
  final Uri? eventsUrl;
  final FirebaseClientOptions? firebase;

  bool get canRegister =>
      enabled &&
      clientReady &&
      registrationUrl != null &&
      firebase?.isComplete == true;

  static Uri? _httpsUrl(Object? value) {
    final Uri? uri = Uri.tryParse(value is String ? value.trim() : '');
    return uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri
        : null;
  }
}

final class FirebaseClientOptions {
  const FirebaseClientOptions({
    required this.apiKey,
    required this.appId,
    required this.messagingSenderId,
    required this.projectId,
    this.storageBucket,
    this.iosBundleId,
  });

  factory FirebaseClientOptions.fromJson(Map<String, dynamic> json) {
    // This store still serves the original clients to installed versions.
    // Use the registered replacement only in this store's signed new build.
    const listing = String.fromEnvironment('KIDIA_NATIVE_APP_ID');
    const store = String.fromEnvironment('STORE_URL');
    const project = 'wm-kidiastoreco-81f8bc4c';
    const sender = '639793502497';
    const newAndroid = '1:639793502497:android:6711dd3777b36a42548660';
    const newIos = '1:639793502497:ios:d1635b812b68d018548660';
    var id = _text(json['appId']);
    var bundle = _nullableText(json['iosBundleId']);
    if (listing == 'com.kidiastore.app' &&
        store == 'https://kidiastore.com' &&
        json['projectId'] == project &&
        json['messagingSenderId'] == sender) {
      if (id == '1:639793502497:android:d0a3108e9f86633c548660' &&
          const String.fromEnvironment('MEASUREMENT_FIREBASE_ANDROID_APP_ID') == newAndroid) {
        id = newAndroid;
      } else if (id == '1:639793502497:ios:421255c1b7155396548660' &&
          bundle == 'app.mobishop.d983d98ad8afd98ad8a7d8b3d8aad988d8b1' &&
          const String.fromEnvironment('MEASUREMENT_FIREBASE_IOS_APP_ID') == newIos) {
        id = newIos;
        bundle = listing;
      }
    }
    final FirebaseClientOptions options = FirebaseClientOptions(
      apiKey: _text(json['apiKey']),
      appId: id,
      messagingSenderId: _text(json['messagingSenderId']),
      projectId: _text(json['projectId']),
      storageBucket: _nullableText(json['storageBucket']),
      iosBundleId: bundle,
    );
    return options.isComplete ? options : const FirebaseClientOptions.empty();
  }

  const FirebaseClientOptions.empty()
    : apiKey = '',
      appId = '',
      messagingSenderId = '',
      projectId = '',
      storageBucket = null,
      iosBundleId = null;

  final String apiKey;
  final String appId;
  final String messagingSenderId;
  final String projectId;
  final String? storageBucket;
  final String? iosBundleId;

  bool supportsPlatform(String platform) =>
      isComplete && appId.contains(':$platform:');

  bool get isComplete =>
      apiKey.isNotEmpty &&
      appId.isNotEmpty &&
      messagingSenderId.isNotEmpty &&
      projectId.isNotEmpty;

  static String _text(Object? value) => value is String ? value.trim() : '';

  static String? _nullableText(Object? value) {
    final String text = _text(value);
    return text.isEmpty ? null : text;
  }
}
