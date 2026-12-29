import plistlib
import copy
import hashlib
import json
import tempfile
import unittest
from pathlib import Path
from configure_ios_store import configure, _google_auth_settings, _apply_google_auth, _apply_firebase_auth_callback
from native_auth_build import apple_required, from_environment
from configure_ios_store import _apply_kidia_export_declaration


class StoreIdentityTest(unittest.TestCase):
    def test_firebase_callback_rejects_invalid_input_and_preserves_providers(self):
        for value in ('https://invalid.example', '1:123:android:abc', '1:123:ios:abc/other', 123):
            with self.subTest(value=value), self.assertRaises(ValueError):
                _apply_firebase_auth_callback({}, {'firebase': {'appId': value}})
        info = {'CFBundleURLTypes': [{'CFBundleURLSchemes': ['mobishop-store-app', 'fb123']} ]}
        auth = {'firebase': {'appId': '1:123:ios:abc'}}
        _apply_firebase_auth_callback(info, auth)
        _apply_firebase_auth_callback(info, auth)
        self.assertEqual(len(info['CFBundleURLTypes']), 2)
        self.assertEqual(info['CFBundleURLTypes'][0]['CFBundleURLSchemes'], ['mobishop-store-app', 'fb123'])
        empty = {}
        _apply_firebase_auth_callback(empty, None)
        self.assertEqual(empty, {})

    def test_phone_callback_uses_explicit_auth_app_even_before_remote_activation(self):
        # Native FirebaseOptions has no OAuth client ID, so phone auth uses the
        # encoded app ID callback, independently of Google Sign-In's callback.
        for nested in (False, True):
            with self.subTest(nested=nested), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                project = root / 'ios/Runner.xcodeproj/project.pbxproj'
                project.parent.mkdir(parents=True)
                project.write_text('PRODUCT_BUNDLE_IDENTIFIER = com.example.mobishopStoreApp;\n' * 3)
                info_path = root / 'ios/Runner/Info.plist'
                info_path.parent.mkdir()
                info_path.write_bytes(plistlib.dumps({'CFBundleURLTypes': [{'CFBundleURLSchemes': ['mobishop-store-app']}]}))
                firebase = {'appId': '1:123456:ios:abc123', 'iosBundleId': 'com.customer.store'}
                auth = {'methods': {'phone_otp': False}, 'firebase': {'ios': firebase} if nested else firebase,
                        'google': {'ios_client_id': '123-ios.apps.googleusercontent.com'}}
                configure(root, 'com.customer.store', 'AB12345678', 'Store', native_auth=auth)
                schemes = [s for e in plistlib.loads(info_path.read_bytes())['CFBundleURLTypes'] for s in e['CFBundleURLSchemes']]
                self.assertEqual(schemes.count('app-1-123456-ios-abc123'), 1)
                self.assertIn('mobishop-store-app', schemes)
                self.assertIn('com.googleusercontent.apps.123-ios', schemes)

    def test_apple_capability_requires_boolean_and_explicit_input(self):
        for value in ([], {"methods": []}, {"methods": {"apple": "true"}}, {"methods": {"apple": 1}}):
            with self.subTest(value=value), self.assertRaises(ValueError):
                apple_required(value)
        for env in ({"APPLE_SIGN_IN_REQUIRED": "true"}, {"APPLE_SIGN_IN_REQUIRED": "true", "NATIVE_AUTH_CONFIG_JSON": "{}"}, {"APPLE_SIGN_IN_REQUIRED": "1"}):
            with self.subTest(env=env), self.assertRaises(ValueError):
                from_environment(env)

    def test_apple_entitlement_is_explicit_and_missing_file_fails_without_writes(self):
        for enabled, has_file, signed in ((True, True, True), (False, True, True), (True, False, True), (True, True, False)):
            with self.subTest(enabled=enabled, has_file=has_file, signed=signed), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                project = root / "ios/Runner.xcodeproj/project.pbxproj"
                project.parent.mkdir(parents=True)
                project.write_text("PRODUCT_BUNDLE_IDENTIFIER = com.example.mobishopStoreApp;\n" * 3)
                info = root / "ios/Runner/Info.plist"
                info.parent.mkdir()
                info.write_bytes(plistlib.dumps({"CFBundleVersion": "$(FLUTTER_BUILD_NUMBER)"}))
                entitlement = info.parent / "Runner.entitlements"
                if has_file:
                    entitlement.write_bytes(plistlib.dumps({"aps-environment": "production", "com.apple.developer.applesignin": ["Default"]}))
                before = (project.read_bytes(), info.read_bytes())
                if not has_file:
                    with self.assertRaises(ValueError):
                        configure(root, "com.customer.store", "AB12345678", "Store", native_auth={"methods": {"apple": enabled}})
                    self.assertEqual((project.read_bytes(), info.read_bytes()), before)
                    continue
                configure(root, "com.customer.store", "AB12345678" if signed else None, "Store", signing_required=signed, native_auth={"methods": {"apple": enabled}})
                result = plistlib.loads(entitlement.read_bytes())
                self.assertEqual(result["aps-environment"], "production")
                self.assertEqual(result.get("com.apple.developer.applesignin"), ["Default"] if enabled else None)

    def test_identity_and_reject_partial_rewrite(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            project = root / "ios/Runner.xcodeproj/project.pbxproj"
            project.parent.mkdir(parents=True)
            project.write_text("PRODUCT_BUNDLE_IDENTIFIER = com.example.mobishopStoreApp;\n" * 3)
            info = root / "ios/Runner/Info.plist"
            info.parent.mkdir()
            info.write_bytes(plistlib.dumps({"CFBundleVersion": "$(FLUTTER_BUILD_NUMBER)", "UIBackgroundModes": ["remote-notification"]}))
            configure(root, "com.example.kidia", "AB12345678", "كيديا ستور")
            self.assertEqual(project.read_text().count("DEVELOPMENT_TEAM = AB12345678;"), 3)
            result = plistlib.loads(info.read_bytes())
            self.assertEqual(result["CFBundleDisplayName"], "كيديا ستور")
            self.assertEqual(result["UIBackgroundModes"], ["remote-notification"])
            self.assertEqual(result["CFBundleVersion"], "$(FLUTTER_BUILD_NUMBER)")
            before = project.read_bytes()
            with self.assertRaises(ValueError):
                configure(root, "com.example.kidia", "AB12345678", "كيديا")
            self.assertEqual(project.read_bytes(), before)

    def test_invalid_identity(self):
        for bundle, team, name in [("bad;identity", "AB12345678", "Kidia"), ("com.example.kidia", "invalid", "Kidia"), ("com.example.kidia", "AB12345678", "")]:
            with self.assertRaises(ValueError):
                configure(Path("nonexistent"), bundle, team, name)

    def test_simulator_identity_has_no_signing_team(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            project = root / "ios/Runner.xcodeproj/project.pbxproj"
            project.parent.mkdir(parents=True)
            project.write_text("PRODUCT_BUNDLE_IDENTIFIER = com.example.mobishopStoreApp;\n" * 3)
            info = root / "ios/Runner/Info.plist"
            info.parent.mkdir()
            info.write_bytes(plistlib.dumps({"CFBundleVersion": "$(FLUTTER_BUILD_NUMBER)"}))
            configure(root, "com.customer.simulator", None, "Customer store", signing_required=False)
            self.assertEqual(project.read_text().count("PRODUCT_BUNDLE_IDENTIFIER = com.customer.simulator;"), 3)
            self.assertNotIn("DEVELOPMENT_TEAM", project.read_text())
            self.assertEqual(plistlib.loads(info.read_bytes())["CFBundleDisplayName"], "Customer store")

    def test_unsigned_mode_cannot_accept_team(self):
        with self.assertRaises(ValueError):
            configure(Path("nonexistent"), "com.customer.store", "AB12345678", "Store", signing_required=False)
        with self.assertRaises(ValueError):
            configure(Path("nonexistent"), "com.customer.store", None, "Store")

    def test_explicit_native_google_adds_callback_preserving_existing_schemes(self):
        info = {"CFBundleURLTypes": [{"CFBundleURLSchemes": ["mobishop-store-app"]}]}
        auth = {"google": {"ios_client_id": "123-ios.apps.googleusercontent.com", "server_client_id": "123-web.apps.googleusercontent.com", "ios_bundle_id": "com.customer.store"}}
        _apply_google_auth(info, _google_auth_settings("com.customer.store", auth))
        self.assertEqual(info["GIDClientID"], "123-ios.apps.googleusercontent.com")
        self.assertEqual(info["GIDServerClientID"], "123-web.apps.googleusercontent.com")
        self.assertEqual(info["CFBundleURLTypes"][0]["CFBundleURLSchemes"], ["mobishop-store-app"])
        self.assertEqual(info["CFBundleURLTypes"][1]["CFBundleURLSchemes"], ["com.googleusercontent.apps.123-ios"])
        _apply_google_auth(info, _google_auth_settings("com.customer.store", auth))
        self.assertEqual(len(info["CFBundleURLTypes"]), 2)

    def test_explicit_auth_plist_has_matching_bundle_and_project(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "GoogleService-Info.plist"
            data = {"BUNDLE_ID": "com.customer.store", "PROJECT_ID": "merchant-auth", "CLIENT_ID": "123-ios.apps.googleusercontent.com", "REVERSED_CLIENT_ID": "com.googleusercontent.apps.123-ios"}
            path.write_bytes(plistlib.dumps(data))
            settings = _google_auth_settings("com.customer.store", {"firebase": {"projectId": "merchant-auth"}}, path)
            self.assertEqual(settings["scheme"], "com.googleusercontent.apps.123-ios")
            for bad in ({"BUNDLE_ID": "com.other.store"}, {"PROJECT_ID": "push-only-project"}, {"REVERSED_CLIENT_ID": "com.googleusercontent.apps.foreign"}):
                path.write_bytes(plistlib.dumps({**data, **bad}))
                with self.assertRaises(ValueError):
                    _google_auth_settings("com.customer.store", {"firebase": {"projectId": "merchant-auth"}}, path)

    def test_no_auth_input_does_not_infer_google_from_push(self):
        self.assertIsNone(_google_auth_settings("com.customer.store", {"firebase": {"projectId": "managed-push", "appId": "1:123:ios:push"}}))
        self.assertIsNone(_google_auth_settings("com.customer.store"))

    def test_rejects_unsafe_or_mismatched_google_configuration(self):
        for google in (
            {"server_client_id": "123-web.apps.googleusercontent.com"},
            {"ios_client_id": "https://evil.example"},
            {"ios_client_id": "123-ios.apps.googleusercontent.com", "ios_bundle_id": "com.other.store"},
            {"ios_client_id": "123-ios.apps.googleusercontent.com", "server_client_id": "invalid"},
        ):
            with self.assertRaises(ValueError):
                _google_auth_settings("com.customer.store", {"google": google})
        settings = _google_auth_settings("com.customer.store", {"google": {"ios_client_id": "123-ios.apps.googleusercontent.com"}})
        with self.assertRaises(ValueError):
            _apply_google_auth({"GIDClientID": "another.apps.googleusercontent.com"}, settings)
        with self.assertRaises(ValueError):
            _apply_google_auth({"CFBundleURLTypes": [{"CFBundleURLSchemes": ["com.googleusercontent.apps.foreign"]}]}, settings)

    def test_google_failure_does_not_partially_change_project_identity(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            project = root / "ios/Runner.xcodeproj/project.pbxproj"
            project.parent.mkdir(parents=True)
            project.write_text("PRODUCT_BUNDLE_IDENTIFIER = com.example.mobishopStoreApp;\n" * 3)
            info = root / "ios/Runner/Info.plist"
            info.parent.mkdir()
            info.write_bytes(plistlib.dumps({"CFBundleVersion": "$(FLUTTER_BUILD_NUMBER)"}))
            before_project, before_info = project.read_bytes(), info.read_bytes()
            with self.assertRaises(ValueError):
                configure(root, "com.customer.store", "AB12345678", "Store", native_auth={"google": {"ios_client_id": "invalid"}})
            self.assertEqual(project.read_bytes(), before_project)
            self.assertEqual(info.read_bytes(), before_info)


class KidiaExportDeclarationTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.approval = json.loads((Path(__file__).parent / "kidia_ios_export_approval.json").read_text())
        self.approval["pins"] = {}
        for relative in ("pubspec.yaml", "pubspec.lock", "packages/fixture/ios/fixture.podspec"):
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"reviewed fixture dependency\n")
            self.approval["pins"][relative] = hashlib.sha256(path.read_bytes()).hexdigest()
        self.record = self.root / "tool/kidia_ios_export_approval.json"
        self.record.parent.mkdir()
        self.save_approval()
        self.project = self.root / "ios/Runner.xcodeproj/project.pbxproj"
        self.project.parent.mkdir(parents=True)
        self.project.write_text("PRODUCT_BUNDLE_IDENTIFIER = com.example.mobishopStoreApp;\n" * 3)
        self.plist = self.root / "ios/Runner/Info.plist"
        self.plist.parent.mkdir()
        self.info = {"UIBackgroundModes": ["remote-notification"], "CFBundleVersion": "$(FLUTTER_BUILD_NUMBER)",
                     "CFBundleURLTypes": [{"CFBundleURLSchemes": ["existing-auth-callback"]}]}
        self.plist.write_bytes(plistlib.dumps(self.info))

    def save_approval(self):
        self.record.write_text(json.dumps(self.approval), encoding="utf-8")

    def apply(self, info, **changes):
        identity = {"bundle": self.approval["bundle_id"], "team": self.approval["team_id"],
                    "store_url": self.approval["store_origin"]} | changes
        _apply_kidia_export_declaration(info, self.root, **identity)

    def configure(self, **changes):
        args = {"bundle": self.approval["bundle_id"], "team": self.approval["team_id"],
                "store_url": self.approval["store_origin"]} | changes
        configure(self.root, name="Kidia", **args)
        return plistlib.loads(self.plist.read_bytes())

    def test_approved_kidia_profile_sets_boolean_and_preserves_other_fields(self):
        info = copy.deepcopy(self.info)
        self.apply(info)
        self.assertIs(info.pop("ITSAppUsesNonExemptEncryption"), False)
        self.assertEqual(info, self.info)
        result = self.configure()
        self.assertIs(result["ITSAppUsesNonExemptEncryption"], False)
        for key, value in self.info.items():
            self.assertEqual(result[key], value)

    def test_unified_listing_uses_the_same_reviewed_inputs_only(self):
        app = "com.kidiastore.app"
        self.assertIs(self.configure(bundle=app)["ITSAppUsesNonExemptEncryption"], False)
        def declaration(**changes):
            info = copy.deepcopy(self.info)
            self.apply(info, **changes)
            return info

        for changes in ({"store_url": "https://other.example"}, {"team": "AB12345678"},
                        {"bundle": app + ".qa"}):
            self.assertNotIn("ITSAppUsesNonExemptEncryption", declaration(**({"bundle": app} | changes)))
        for field, value in (("reviewed_listing_id", "com.example.alternate"),
                             ("bundle_id", app), ("uses_non_exempt_encryption", True)):
            prior = self.approval[field]
            self.approval[field] = value
            self.save_approval()
            self.assertNotIn("ITSAppUsesNonExemptEncryption", declaration(bundle=app))
            self.approval[field] = prior
        self.save_approval()
        (self.root / "pubspec.lock").write_text("changed dependency")
        self.assertNotIn("ITSAppUsesNonExemptEncryption", declaration(bundle=app))

    def test_other_or_missing_store_bundle_team_never_gets_declaration(self):
        for changes in ({"store_url": None}, {"store_url": "https://other.example"},
                        {"store_url": "https://kidiastore.com/"}, {"store_url": "https://kidiastore.com?other"},
                        {"bundle": "com.other.store"}, {"team": "AB12345678"}):
            with self.subTest(changes=changes):
                info = copy.deepcopy(self.info)
                self.apply(info, **changes)
                self.assertEqual(info, self.info)

    def test_existing_declaration_or_code_is_never_overwritten(self):
        for value in (True, False, "true", 1):
            info = self.info | {"ITSAppUsesNonExemptEncryption": value}
            expected = copy.deepcopy(info)
            self.apply(info)
            self.assertEqual(info, expected)
        info = self.info | {"ITSEncryptionExportComplianceCode": "existing-code"}
        self.apply(info)
        self.assertNotIn("ITSAppUsesNonExemptEncryption", info)

    def test_missing_approval_does_not_fail_configuration(self):
        self.record.unlink()
        self.assertNotIn("ITSAppUsesNonExemptEncryption", self.configure())

    def test_changed_native_dependency_does_not_fail_configuration(self):
        (self.root / "packages/fixture/ios/fixture.podspec").write_text("changed SDK")
        self.assertNotIn("ITSAppUsesNonExemptEncryption", self.configure())

    def test_missing_dependency_never_carries_previous_approval(self):
        (self.root / "pubspec.lock").unlink()
        info = copy.deepcopy(self.info)
        self.apply(info)
        self.assertEqual(info, self.info)

    def test_simulator_does_not_receive_signed_app_declaration(self):
        self.assertNotIn("ITSAppUsesNonExemptEncryption", self.configure(team=None, signing_required=False))

    def test_malformed_or_differently_scoped_approval_is_ignored(self):
        approved = copy.deepcopy(self.approval)
        for patch in ({"uses_non_exempt_encryption": True}, {"uses_non_exempt_encryption": 0},
                      {"schema_version": True}, {"profile": "other"}, {"store_origin": "https://other.example"},
                      {"pins": {}}, {"pins": {"pubspec.lock": "0" * 64}},
                      {"pins": {"pubspec.yaml": "bad", "pubspec.lock": "0" * 64}}):
            with self.subTest(patch=patch):
                self.approval = approved | patch
                self.save_approval()
                info = copy.deepcopy(self.info)
                _apply_kidia_export_declaration(info, self.root, approved["bundle_id"], approved["team_id"], approved["store_origin"])
                self.assertEqual(info, self.info)
        self.record.write_text("invalid json")
        self.approval = approved
        info = copy.deepcopy(self.info)
        self.apply(info)
        self.assertEqual(info, self.info)

    def test_profile_cannot_read_outside_build_root(self):
        self.approval["pins"]["../outside"] = "0" * 64
        self.save_approval()
        info = copy.deepcopy(self.info)
        self.apply(info)
        self.assertEqual(info, self.info)


if __name__ == "__main__":
    unittest.main()
