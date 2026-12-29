"""Run with python -B tool/combined-build/test_kidia_listing.py."""
from pathlib import Path
import json
import plistlib
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from kidia_listing import identity, check_login, PROFILE
from configure_ios_store import configure
from native_build_defines81 import native_defines
from prepare_native_auth_build import prepare

APP = "com.kidiastore.app"
STORE = "https://kidiastore.com"
OLD = "app.mobishop.d983d98ad8afd98ad8a7d8b3d8aad988d8b1"


def response(bundle=APP, target="ios"):
    app_id = ("1:178883900252:ios:af3d9c845fe6c1111c4799" if target == "ios"
              else "1:178883900252:android:bbf54dbcf07b42371c4799")
    return {
        "version": 1, "enabled": True,
        "methods": {"apple": target == "ios", "google": True, "facebook_native": True, "phone_otp": True},
        "facebook": {"app_id": "2083626725497986", "client_token": "example_only_for_testing"},
        "google": {"ios_client_id": "178883900252-98ncs6ro6r432uugd8p31tasbqgdqhje.apps.googleusercontent.com" if target == "ios" else None,
                   "server_client_id": "178883900252-qqktvge0gfuimet3j9lsp3gesi27hhi3.apps.googleusercontent.com"},
        "firebase": {"appId": app_id, "projectId": "kidia-otp", **({"iosBundleId": bundle} if target == "ios" else {})},
        "ios_phone_callback": {"iosBundleId": bundle, "appId": app_id} if target == "ios" else None,
    }


class ListingTest(unittest.TestCase):
    def test_new_store_ids_match(self):
        a, i = identity("android", {}), identity("ios", {})
        self.assertEqual(APP, a["ANDROID_APPLICATION_ID"])
        self.assertEqual(APP, a["ORG_GRADLE_PROJECT_APPLICATION_ID"])
        self.assertEqual(APP, i["IOS_BUNDLE_ID"])
        self.assertEqual("true", a["MOBISHOP_REQUIRE_RELEASE_SIGNING"])
        self.assertNotIn("IOS_BUNDLE_ID", a)
        self.assertNotIn("ANDROID_APPLICATION_ID", i)
        self.assertEqual(APP, json.loads(PROFILE.read_bytes())["KIDIA_ANDROID_APPLICATION_ID"])

    def test_push_config_matches_in_profile_and_both_native_jobs(self):
        expected = STORE + "/wp-json/mobishop/v1/push/config"
        self.assertEqual(expected, json.loads(PROFILE.read_bytes())["PUSH_CONFIG_URL"])
        for target in ("android", "ios"):
            for env in ({}, {"PUSH_CONFIG_URL": ""}, {"PUSH_CONFIG_URL": expected}):
                with self.subTest(target=target, env=env):
                    self.assertEqual(expected, identity(target, env)["PUSH_CONFIG_URL"])
            with self.subTest(target=target), self.assertRaisesRegex(ValueError, "PUSH_CONFIG_URL"):
                identity(target, {"PUSH_CONFIG_URL": "https://wrong.invalid/push/config"})

    def test_invalid_push_profile_is_rejected_before_build(self):
        with tempfile.TemporaryDirectory() as tmp:
            profile = Path(tmp) / "profile.json"
            spec = json.loads(PROFILE.read_bytes())
            del spec["PUSH_CONFIG_URL"]
            for change in ({}, {"PUSH_CONFIG_URL": ""}, {"PUSH_CONFIG_URL": STORE + "/wrong"}):
                profile.write_text(json.dumps({**spec, **change}), encoding="utf-8")
                for target in ("android", "ios"):
                    with self.subTest(target=target, change=change), self.assertRaisesRegex(ValueError, "PUSH_CONFIG_URL"):
                        identity(target, {}, profile)

    def test_wrong_store_qa_and_old_profiles_are_rejected(self):
        for target, env in [
            ("ios", {"IOS_BUNDLE_ID": OLD}),
            ("ios", {"STORE_URL": "https://wrong.invalid"}),
            ("android", {"MOBISHOP_ANDROID_BUILD_MODE": "qa"}),
            ("android", {"ANDROID_APPLICATION_ID": APP + ".qa"}),
            ("android", {"ORG_GRADLE_PROJECT_APPLICATION_ID": "old.app"}),
            ("android", {"IOS_BUNDLE_ID": OLD}),
            ("android", {"MOBISHOP_QA_KEYSTORE_PATH": "/fake/path"}),
            ("android", {"MOBISHOP_REQUIRE_RELEASE_SIGNING": "false"}),
        ]:
            with self.subTest(target=target, key=next(iter(env))), self.assertRaises(ValueError):
                identity(target, env)

    def test_current_login_is_not_reused_for_new_ios_bundle(self):
        with self.assertRaisesRegex(ValueError, "bundle"):
            check_login(identity("ios", {}), {}, lambda url: response(OLD))

    def test_matching_new_provider_settings(self):
        for target in ("ios", "android"):
            with self.subTest(target=target):
                seen = []
                values = identity(target, {})
                check_login(values, {}, lambda url: seen.append(url) or response(target=target))
                self.assertEqual(len(seen), 1)
                self.assertIn("platform=" + target, seen[0])
                self.assertIn("&client_app_id=" + APP, seen[0])
                self.assertEqual(APP, native_defines({**values, "APPLE_SIGN_IN_REQUIRED": "false"})["KIDIA_NATIVE_APP_ID"])

    def test_legacy_profile_omits_selector(self):
        with tempfile.TemporaryDirectory() as tmp:
            calls = []
            env = {"STORE_URL": STORE, "IOS_BUNDLE_ID": OLD}
            prepare(env, Path(tmp)/"auth.json", lambda url: calls.append(url) or response(OLD))
            self.assertEqual([STORE + "/wp-json/mobishop/v1/auth/native/config?platform=ios&ios_phone_callback_version=1"], calls)
            self.assertNotIn("KIDIA_NATIVE_APP_ID", native_defines(env))

    def test_refuse_client_drift(self):
        for target in ("android", "ios"):
            for field, key, value in [
                ("firebase", "projectId", "different"), ("firebase", "appId", "1:100:ios:123abc"),
                ("google", "server_client_id", "100-other.apps.googleusercontent.com"),
                ("methods", "phone_otp", False),
            ] + ([("google", "ios_client_id", "100-old.apps.googleusercontent.com"),
                  ("ios_phone_callback", "iosBundleId", OLD), ("methods", "apple", False)] if target == "ios" else []):
                config = response(target=target)
                config[field][key] = value
                with self.subTest(target=target, key=key), self.assertRaises(ValueError):
                    check_login(identity(target, {}), {}, lambda url: config)

    def test_cross_store_mismatches_fail_before_network(self):
        for env in [{"STORE_URL": "https://wrong.invalid"}, {"ANDROID_APPLICATION_ID": APP+".qa"},
                    {"IOS_BUNDLE_ID": OLD}, {"MOBISHOP_ANDROID_BUILD_MODE": "qa"},
                    {"KIDIA_NATIVE_APP_ID": APP+".qa"}, {"NATIVE_AUTH_CONFIG_JSON": "{}"}]:
            with self.subTest(key=next(iter(env))), self.assertRaises(ValueError):
                check_login({**identity("android", {}), **env}, {}, lambda url: self.fail("Expected offline rejection"))

    def test_disabled_or_wrong_provider(self):
        for target in ("ios", "android"):
            for section, name, val in [("facebook", "app_id", "12345"), ("methods", "google", False),
                                       ("methods", "facebook_native", False)]:
                config = response(target=target)
                config[section][name] = val
                with self.subTest(target=target, name=name), self.assertRaises(ValueError):
                    check_login(identity(target, {}), {}, lambda url: config)

    def test_real_ios_project_configs_no_inherited_export_approval(self):
        source = PROFILE.parents[2]
        with tempfile.TemporaryDirectory() as d:
            stage = Path(d)
            project = "ios/Runner.xcodeproj/project.pbxproj"
            for rel in (project, "ios/Runner/Info.plist", "ios/Runner/Runner.entitlements",
                        "tool/kidia_ios_export_approval.json"):
                (stage/rel).parent.mkdir(exist_ok=True, parents=True)
                shutil.copyfile(source/rel, stage/rel)
            bundle = identity("ios", {})["IOS_BUNDLE_ID"]
            configure(stage, bundle, "AC7BML9GL6", "Kidia Store", store_url=STORE)
            text = (stage/project).read_text(encoding="utf-8")
            self.assertEqual(3, text.count("PRODUCT_BUNDLE_IDENTIFIER = " + APP + ";"))
            self.assertNotIn(OLD, text)
            self.assertNotIn("ITSAppUsesNonExemptEncryption", plistlib.loads((stage/"ios/Runner/Info.plist").read_bytes()))


if __name__ == "__main__":
    unittest.main()
