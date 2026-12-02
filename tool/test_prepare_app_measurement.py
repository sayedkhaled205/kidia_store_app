import copy
import json
from pathlib import Path
import plistlib
import tempfile
import unittest
from prepare_app_measurement import validate_config, android_document, ios_document, prepare, build_defines


def fixture(platform="android"):
    package = "app.example.store"
    options = {"apiKey": "public_client_key_123456789", "projectId": "managed-store-project", "messagingSenderId": "123456",
               "appId": "1:123456:" + platform + ":abcd", **({"iosBundleId": package} if platform == "ios" else {})}
    config = {"schema_version": 1, "platform": platform, "store_origin": "https://shop.test",
              "native_application_id": package, "firebase": options}
    return config, {"firebaseOptions": options.copy()}


class MeasurementBuildTest(unittest.TestCase):
    def environment(self):
        return {'STORE_URL':'https://shop.test', 'BUILD_VERSION_CODE':'360',
                'APP_DESIGN_UPDATE_URL':'https://api.woomobile.app/v1/app-design/6990b322-e396-46bb-a188-a1e472b6bf64',
                'PUSH_CONFIG_URL':'https://shop.test/wp-json/mobishop/v1/push/config',
                'ANDROID_APPLICATION_ID':'app.example.store', 'IOS_BUNDLE_ID':'app.example.store'}

    @staticmethod
    def fetch(url):
        config, push = fixture('ios' if url.endswith('=ios') else 'android')
        return config if '/app-integrations/' in url else push

    def test_failed_reprepare_invalidates_previous_resources_and_receipt(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); env = self.environment()
            prepare(env, root, self.fetch)
            def unavailable(url): raise OSError('offline')
            with self.assertRaises(OSError): prepare(env, root, unavailable)
            self.assertFalse((root/'android/app/google-services.json').exists())
            self.assertFalse((root/'ios/Runner/GoogleService-Info.plist').exists())
            self.assertEqual(len(list((root/'build/measurement/previous').iterdir())), 2)
            with self.assertRaises(ValueError): build_defines(env, root)

    def test_no_project_removes_previous_owned_files(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); env = self.environment()
            prepare(env, root, self.fetch)
            def no_project(url):
                if '/app-integrations/' not in url: return {}
                config = self.fetch(url); config['firebase'] = None
                return config
            prepare(env, root, no_project)
            self.assertEqual(build_defines(env, root), {'MEASUREMENT_BUILD':True})
            self.assertFalse((root/'android/app/google-services.json').exists())
            self.assertFalse((root/'ios/Runner/GoogleService-Info.plist').exists())

    def test_other_platform_mismatch_commits_no_native_files(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); env = self.environment()
            def mismatch(url):
                value = self.fetch(url)
                if '/app-integrations/' in url and url.endswith('=ios'):
                    value['native_application_id'] = 'app.other.store'
                return value
            with self.assertRaises(ValueError): prepare(env, root, mismatch)
            self.assertFalse((root/'android/app/google-services.json').exists())
            self.assertFalse((root/'ios/Runner/GoogleService-Info.plist').exists())
            with self.assertRaises(ValueError): build_defines(env, root)

    def test_never_overwrites_unowned_native_configuration(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); target = root/'android/app/google-services.json'
            target.parent.mkdir(parents=True); target.write_bytes(b'existing-auth-config')
            with self.assertRaises(ValueError): prepare(self.environment(), root, self.fetch)
            self.assertEqual(target.read_bytes(), b'existing-auth-config')

    def test_defines_reject_changed_native_resource_and_version(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); env = self.environment()
            prepare(env, root, self.fetch)
            with self.assertRaises(ValueError): build_defines(env | {'BUILD_VERSION_CODE':'361'}, root)
            (root/'android/app/google-services.json').write_text('{}')
            with self.assertRaises(ValueError): build_defines(env, root)

    def test_nested_optional_configuration_is_not_exported(self):
        for value in ({'secret':'not-public'}, ['bucket'], 123):
            config, push = fixture(); config['firebase']['storageBucket'] = value
            with self.assertRaises(ValueError):
                validate_config(config, push, store='https://shop.test', platform='android', application_id='app.example.store')

    def test_legacy_push_cannot_be_silently_disabled_by_missing_identity(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            env = self.environment() | {'APP_DESIGN_UPDATE_URL':''}
            fetched = []
            def fetch(url):
                fetched.append(url)
                return self.fetch(url)
            identity = prepare(env, root, fetch)
            self.assertFalse(identity['measurement_supported'])
            self.assertTrue(all('/push/config?' in url for url in fetched))
            self.assertFalse(build_defines(env, root)['MEASUREMENT_BUILD'])
            plist = plistlib.loads((root/'ios/Runner/GoogleService-Info.plist').read_bytes())
            self.assertEqual(plist['GOOGLE_APP_ID'], fixture('ios')[1]['firebaseOptions']['appId'])
            self.assertFalse(plist['IS_ANALYTICS_ENABLED'])

    def test_legacy_ios_bundle_mismatch_never_commits_native_resources(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            env = self.environment() | {'APP_DESIGN_UPDATE_URL':''}
            def fetch(url):
                result = self.fetch(url)
                if url.endswith('=ios'): result['firebaseOptions']['iosBundleId'] = 'app.other.store'
                return result
            with self.assertRaises(ValueError): prepare(env, root, fetch)
            self.assertFalse((root/'android/app/google-services.json').exists())
            self.assertFalse((root/'ios/Runner/GoogleService-Info.plist').exists())

    def test_matching_public_configs_generate_native_resources(self):
        for platform in ("android", "ios"):
            config, push = fixture(platform)
            options = validate_config(config, push, store="https://shop.test", platform=platform, application_id="app.example.store")
            if platform == "android":
                self.assertEqual(android_document(options, "app.example.store")["client"][0]["client_info"]["android_client_info"]["package_name"], "app.example.store")
            else:
                plist = ios_document(options, "app.example.store")
                self.assertFalse(plist["IS_ANALYTICS_ENABLED"])
                self.assertFalse(plist["IS_SIGNIN_ENABLED"])
                self.assertEqual(plistlib.loads(plistlib.dumps(plist))["GOOGLE_APP_ID"], options["appId"])

    def test_wrong_store_platform_package_and_project_fail(self):
        for field, value in (("store_origin", "https://other.test"), ("platform", "ios"), ("native_application_id", "app.other.store")):
            config, push = fixture(); config[field] = value
            with self.assertRaises(ValueError):
                validate_config(config, push, store="https://shop.test", platform="android", application_id="app.example.store")
        for field in ("appId", "projectId", "messagingSenderId", "apiKey"):
            config, push = fixture(); config["firebase"][field] = "different"
            with self.assertRaises(ValueError):
                validate_config(config, push, store="https://shop.test", platform="android", application_id="app.example.store")

    def test_missing_registered_identity_never_falls_back_to_auth(self):
        config, push = fixture(); config["firebase"] = None
        with self.assertRaises(ValueError):
            validate_config(config, push, store="https://shop.test", platform="android", application_id="app.example.store")
        self.assertIsNone(validate_config(config, {}, store="https://shop.test", platform="android", application_id="app.example.store"))

    def test_prepare_preserves_native_auth_and_returns_public_only_defines(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            env = {"STORE_URL": "https://shop.test", "APP_DESIGN_UPDATE_URL": "https://api.woomobile.app/v1/app-design/6990b322-e396-46bb-a188-a1e472b6bf64",
                   "PUSH_CONFIG_URL": "https://shop.test/wp-json/mobishop/v1/push/config",
                   "ANDROID_APPLICATION_ID": "app.example.store", "IOS_BUNDLE_ID": "app.example.store",
                   "NATIVE_AUTH_GOOGLE_SERVICES_PLIST": "do-not-read"}
            def fetch(url):
                config, push = fixture("ios" if url.endswith("=ios") else "android")
                return config if "/app-integrations/" in url else push
            prepare(env, root, fetch)
            definitions = build_defines(env, root)
            self.assertEqual(definitions["MEASUREMENT_FIREBASE_IOS_APP_ID"], "1:123456:ios:abcd")
            self.assertNotIn("apiKey", json.dumps(definitions))
            self.assertEqual(env["NATIVE_AUTH_GOOGLE_SERVICES_PLIST"], "do-not-read")
            self.assertTrue((root / "android/app/google-services.json").exists())
            changed = env | {"STORE_URL": "https://other.test"}
            with self.assertRaises(ValueError): build_defines(changed, root)

    def test_rejects_untrusted_push_destination_before_fetch(self):
        with tempfile.TemporaryDirectory() as directory:
            env = {"STORE_URL": "https://shop.test", "APP_DESIGN_UPDATE_URL": "https://api.woomobile.app/v1/app-design/6990b322-e396-46bb-a188-a1e472b6bf64",
                   "PUSH_CONFIG_URL": "https://other.test/config", "ANDROID_APPLICATION_ID": "app.example.store"}
            with self.assertRaises(ValueError): prepare(env, Path(directory), lambda _: self.fail("Unexpected network"))


if __name__ == "__main__": unittest.main()
