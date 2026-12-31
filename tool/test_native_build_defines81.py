"""Focused, offline Native generator contract; no Flutter builds or network."""
import base64
import copy
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

from native_build_defines81 import native_defines


ROOT = Path(__file__).resolve().parents[1]
FIXTURE = json.loads((ROOT / "test/core/app_design/app_design_provider_fixture58.json").read_text(encoding="utf-8"))


def foreign(platform="odoo"):
    bundle = copy.deepcopy(FIXTURE)
    store = "https://odoo.example.invalid" if platform == "odoo" else "https://design-fixture.myshopify.com"
    bundle.update(platform=platform, store_origin=store)
    encoded = base64.b64encode(json.dumps(bundle, ensure_ascii=False).encode()).decode()
    return {"STORE_PLATFORM": platform, "STORE_URL": store, "STORE_LOCALE": "ar", "APP_DESIGN_BUNDLE": encoded}, bundle


def brand_fixture(platform="woocommerce"):
    environment, bundle = foreign(platform)
    if platform == "woocommerce":
        environment["STORE_URL"] = bundle["store_origin"] = "https://woo.example.invalid"
    block = next(block for block in bundle["home"]["blocks"] if block["type"] == "product_grid")
    block["catalog_query"] = {"kind": "products", "mode": "brand", "brand_id": 7, "limit": 8, "sort": "newest"}
    return environment, bundle, block


def isolated_cli(directory):
    # The production CLI resolves prepared resources relative to __file__, not
    # cwd. Copy its unchanged modules so fixtures cannot read a customer build.
    tool = Path(directory) / "tool"
    tool.mkdir(parents=True)
    for name in ("native_build_defines81.py", "native_auth_build.py", "prepare_app_measurement.py"):
        shutil.copyfile(ROOT / "tool" / name, tool / name)
    return [sys.executable, str(tool / "native_build_defines81.py")]


class NativeBuildDefines81Tests(unittest.TestCase):
    def test_live_design_endpoint_is_public_and_cannot_replace_store_binding(self):
        environment, _ = foreign()
        endpoint = "https://api.woomobile.app/v1/app-design/063df377-fcf0-4256-a104-1977b6b117b7"
        result = native_defines(environment | {"APP_DESIGN_UPDATE_URL": endpoint})
        self.assertEqual(result["APP_DESIGN_UPDATE_URL"], endpoint)
        self.assertEqual(result["APP_DESIGN_BUNDLE"], environment["APP_DESIGN_BUNDLE"])
        for bad in (endpoint.replace("https:", "http:"), endpoint.replace("api.woomobile.app", "foreign.invalid"),
                    endpoint + "?token=private", endpoint + "#fragment", endpoint.replace("https://", "https://user:private@")):
            with self.subTest(endpoint=bad), self.assertRaises(ValueError):
                native_defines(environment | {"APP_DESIGN_UPDATE_URL": bad})
        with self.assertRaises(ValueError):
            native_defines({"STORE_URL": "https://woo.example", "APP_DESIGN_UPDATE_URL": endpoint})

    def test_optional_revision_floor_preserves_other_defines_and_exact_bundle(self):
        endpoint = "https://api.woomobile.app/v1/app-design/063df377-fcf0-4256-a104-1977b6b117b7"
        for platform in ("woocommerce", "shopify", "odoo"):
            environment, _ = foreign(platform)
            environment["APP_DESIGN_UPDATE_URL"] = endpoint
            expected = native_defines(environment)
            self.assertNotIn("APP_DESIGN_MIN_REVISION", expected)
            for floor in ("0", "120", "121"):
                with self.subTest(platform=platform, floor=floor):
                    actual = native_defines(environment | {"APP_DESIGN_MIN_REVISION": floor})
                    self.assertEqual(actual, expected | {"APP_DESIGN_MIN_REVISION": int(floor)})
                    self.assertIs(type(actual["APP_DESIGN_MIN_REVISION"]), int)
                    self.assertEqual(actual["APP_DESIGN_BUNDLE"], environment["APP_DESIGN_BUNDLE"])

    def test_revision_floor_rejects_non_integer_inputs_without_echoing_them(self):
        environment, _ = foreign()
        environment["APP_DESIGN_UPDATE_URL"] = "https://api.woomobile.app/v1/app-design/063df377-fcf0-4256-a104-1977b6b117b7"
        for floor in ("", "-1", "+1", "1.0", "1.5", "1e2", " 120", "120 ", "120\n", "ط¸طŒط¸آ¢ط¸آ ", "private-floor-sentinel", 120, 1.5, True, None):
            with self.subTest(kind=type(floor).__name__):
                with self.assertRaises(ValueError) as failure:
                    native_defines(environment | {"APP_DESIGN_MIN_REVISION": floor})
                self.assertNotIn("private-floor-sentinel", str(failure.exception))

    def test_explicit_revision_floor_requires_saved_bundle_and_live_endpoint(self):
        environment, _ = foreign()
        endpoint = "https://api.woomobile.app/v1/app-design/063df377-fcf0-4256-a104-1977b6b117b7"
        for floor in ("0", "120"):
            for missing in ("APP_DESIGN_BUNDLE", "APP_DESIGN_UPDATE_URL"):
                changed = environment | {"APP_DESIGN_UPDATE_URL": endpoint, "APP_DESIGN_MIN_REVISION": floor}
                changed.pop(missing)
                with self.subTest(floor=floor, missing=missing), self.assertRaises(ValueError):
                    native_defines(changed)
            with self.assertRaises(ValueError):
                native_defines({"STORE_URL": "https://woo.example", "APP_DESIGN_MIN_REVISION": floor})

    def test_only_explicit_qa_artifacts_join_test_notification_audience(self):
        environment = {"STORE_URL": "https://woo.example/"}
        self.assertIs(native_defines(environment | {"MOBISHOP_ANDROID_BUILD_MODE": "qa"})["APP_TEST_BUILD"], True)
        for mode in ("release", "", "unknown"):
            self.assertNotIn("APP_TEST_BUILD", native_defines(environment | {"MOBISHOP_ANDROID_BUILD_MODE": mode}))

    def test_existing_woo_defaults_and_no_private_environment_leak(self):
        actual = native_defines({"STORE_URL": "https://woo.example/store/", "MOBISHOP_CALLBACK_TOKEN": "private",
                                 "SHOPIFY_ADMIN_TOKEN": "shpat_private", "UNRELATED_SECRET": "private"})
        self.assertEqual(actual, {"STORE_PLATFORM": "woocommerce"})

    def test_odoo_and_shopify_preserve_saved_bundle_and_selectors_exactly(self):
        for platform in ("odoo", "shopify"):
            environment, bundle = foreign(platform)
            result = native_defines(environment)
            self.assertEqual(result["STORE_PLATFORM"], platform)
            self.assertEqual(result["APP_DESIGN_BUNDLE"], environment["APP_DESIGN_BUNDLE"])
            self.assertEqual(json.loads(base64.b64decode(result["APP_DESIGN_BUNDLE"])), bundle)
        # Selector83 is additive: pass the saved latest/parent selectors through.
        environment, bundle = foreign()
        for block in bundle["home"]["blocks"]:
            if block["type"] == "product_grid":
                block["catalog_query"].update(mode="latest", sort="newest")
            elif block["type"] == "category_grid":
                block["catalog_query"].update(mode="parent", parent_id=0, hide_empty=False)
        encoded = base64.b64encode(json.dumps(bundle).encode()).decode()
        self.assertEqual(native_defines(environment | {"APP_DESIGN_BUNDLE": encoded})["APP_DESIGN_BUNDLE"], encoded)

    def test_woo_brand_selector_preserves_normalized_bundle_exactly(self):
        # Match the public Woo producer and validateCatalogQuery58 in Flutter.
        for kind in ("product_grid", "product_carousel"):
            with self.subTest(kind=kind):
                environment, bundle, block = brand_fixture()
                block["type"] = kind
                encoded = base64.b64encode(json.dumps(bundle, ensure_ascii=False).encode()).decode()
                result = native_defines(environment | {"APP_DESIGN_BUNDLE": encoded})
                self.assertEqual(result["APP_DESIGN_BUNDLE"], encoded)

    def test_brand_selector_rejects_bad_types_other_platforms_and_extra_fields(self):
        cases = [
            ("missing_brand", "woocommerce", lambda b: b["catalog_query"].pop("brand_id")),
            ("missing_sort", "woocommerce", lambda b: b["catalog_query"].pop("sort")),
            ("wrong_sort", "woocommerce", lambda b: b["catalog_query"].update(sort="name")),
            ("wrong_kind", "woocommerce", lambda b: b["catalog_query"].update(kind="categories")),
            ("category_block", "woocommerce", lambda b: b.update(type="category_grid")),
            ("mixed_filter", "woocommerce", lambda b: b["catalog_query"].update(category_id=7)),
            ("unknown_field", "woocommerce", lambda b: b["catalog_query"].update(unsupported=1)),
            ("selector_in_data", "woocommerce", lambda b: b["data"].update(brand_id=7)),
            ("shopify", "shopify", lambda b: None),
            ("odoo", "odoo", lambda b: None),
        ]
        cases.extend((f"bad_id_{i}", "woocommerce", lambda b, value=value: b["catalog_query"].update(brand_id=value))
                     for i, value in enumerate((0, -7, "7", 7.0, True, None)))
        for case, platform, change in cases:
            with self.subTest(case=case):
                environment, bundle, block = brand_fixture(platform)
                change(block)
                encoded = base64.b64encode(json.dumps(bundle, ensure_ascii=False).encode()).decode()
                with self.assertRaisesRegex(ValueError, "Invalid public APP_DESIGN_BUNDLE"):
                    native_defines(environment | {"APP_DESIGN_BUNDLE": encoded})

    def test_woo_design_binds_to_the_exact_installation_folder(self):
        bundle = copy.deepcopy(FIXTURE)
        for path in ("/shop", "/store-b", "/%D9%85%D8%AA%D8%AC%D8%B1"):
            store = "https://woo.example.invalid" + path
            bundle.update(platform="woocommerce", store_origin=store)
            encoded = base64.b64encode(json.dumps(bundle).encode()).decode()
            environment = {"STORE_PLATFORM": "woocommerce", "STORE_URL": store + "/", "APP_DESIGN_BUNDLE": encoded}
            self.assertEqual(native_defines(environment)["APP_DESIGN_BUNDLE"], encoded)
            for other in ("https://woo.example.invalid", "https://woo.example.invalid/other"):
                with self.subTest(path=path, other=other), self.assertRaises(ValueError):
                    native_defines(environment | {"STORE_URL": other})

    def test_woo_build_rejects_ambiguous_folder_or_nonstandard_authority(self):
        for tail in (":9443/shop", "/shop//", "/shop%2fother", "/shop%5cother", "/shop%252fother", "/shop%0aother", "/shop/../other"):
            with self.subTest(tail=tail), self.assertRaises(ValueError):
                native_defines({"STORE_URL": "https://woo.example.invalid" + tail})

    def test_unknown_platform_missing_bundle_and_wrong_binding_fail_closed(self):
        environment, _ = foreign()
        for changes in ({"STORE_PLATFORM": ""}, {"STORE_PLATFORM": "magento"}, {"APP_DESIGN_BUNDLE": ""},
                        {"APP_DESIGN_BUNDLE": "not-base64"}, {"STORE_URL": "https://other.example.invalid"},
                        {"STORE_PLATFORM": "shopify", "STORE_URL": "https://design-fixture.myshopify.com"},
                        {"STORE_URL": "https://user:private@odoo.example.invalid"}):
            with self.subTest(changes=tuple(changes)), self.assertRaises(ValueError):
                native_defines(environment | changes)

    def test_public_shopify_configuration_is_explicit_and_private_tokens_rejected(self):
        environment, _ = foreign("shopify")
        settings = {"SHOPIFY_STOREFRONT_API_VERSION": "2026-10", "SHOPIFY_PUBLIC_STOREFRONT_TOKEN": 'public"fixture',
                    "SHOPIFY_LANGUAGE_CODE": "ar", "STORE_COUNTRY_CODE": "eg"}
        actual = native_defines(environment | settings)
        self.assertEqual(actual["SHOPIFY_LANGUAGE_CODE"], "AR")
        self.assertEqual(actual["STORE_COUNTRY_CODE"], "EG")
        self.assertEqual(actual["SHOPIFY_PUBLIC_STOREFRONT_TOKEN"], 'public"fixture')
        for token in ("shpat_private", "shpca_private", "shpss_private", "shpua_private", "Bearer private", "cs_private", "bad\ntoken"):
            with self.subTest(token=token.split("_")[0]), self.assertRaises(ValueError):
                native_defines(environment | {"SHOPIFY_PUBLIC_STOREFRONT_TOKEN": token})
        for changes in ({"SHOPIFY_STOREFRONT_API_VERSION": "unstable"}, {"STORE_COUNTRY_CODE": "EGP"},
                        {"SHOPIFY_LANGUAGE_CODE": "bad-language"}, {"STORE_URL": "https://custom.example.invalid"}):
            with self.subTest(changes=tuple(changes)), self.assertRaises(ValueError):
                native_defines(environment | changes)

    def test_bundle_rejects_private_fields_serialized_secrets_and_sensitive_asset_query(self):
        environment, bundle = foreign()
        for hidden in ({"admin_token": "private"}, {"layout_json": '{"session":"private"}'},
                       {"image_url": "https://cdn.example/image.png?consumer_key=private"},
                       {"label": "shpat_private"}, {"customer_email": "private"}):
            changed = copy.deepcopy(bundle)
            changed["pages"]["home"]["settings"].update(hidden)
            encoded = base64.b64encode(json.dumps(changed).encode()).decode()
            with self.subTest(hidden=tuple(hidden)), self.assertRaises(ValueError) as failure:
                native_defines(environment | {"APP_DESIGN_BUNDLE": encoded})
            self.assertNotIn("private", str(failure.exception))

    def test_bundle_never_removes_records_or_broadens_unsupported_selectors(self):
        environment, bundle = foreign()
        catalog = next(block for block in bundle["home"]["blocks"] if "catalog_query" in block)
        for change in (lambda block: block["data"].update(items=[{"name": "saved record"}]),
                       lambda block: block["catalog_query"].update(unsupported_filter="value"),
                       lambda block: block.pop("catalog_query")):
            changed = copy.deepcopy(bundle)
            block = next(block for block in changed["home"]["blocks"] if block["id"] == catalog["id"])
            change(block)
            encoded = base64.b64encode(json.dumps(changed).encode()).decode()
            with self.assertRaises(ValueError):
                native_defines(environment | {"APP_DESIGN_BUNDLE": encoded})

    def test_cli_writes_safe_json_and_fails_without_echoing_inputs(self):
        environment, _ = foreign("shopify")
        environment["SHOPIFY_PUBLIC_STOREFRONT_TOKEN"] = 'public"fixture'
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "defines.json"
            command = isolated_cli(directory) + ["--output", str(output)]
            success = subprocess.run(command, cwd=directory,
                                     env=environment, capture_output=True, text=True)
            self.assertEqual(success.returncode, 0, success.stderr)
            self.assertEqual(json.loads(output.read_text(encoding="utf-8")), native_defines(environment))
            failure = subprocess.run(command, cwd=directory,
                                     env=environment | {"APP_DESIGN_BUNDLE": "private-input-sentinel"}, capture_output=True, text=True)
            self.assertNotEqual(failure.returncode, 0)
            self.assertNotIn("private-input-sentinel", failure.stdout + failure.stderr)

    def test_cli_packages_integer_revision_floor_and_redacts_invalid_input(self):
        environment, _ = foreign()
        environment |= {"APP_DESIGN_UPDATE_URL": "https://api.woomobile.app/v1/app-design/063df377-fcf0-4256-a104-1977b6b117b7",
                        "APP_DESIGN_MIN_REVISION": "120"}
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "defines.json"
            command = isolated_cli(directory) + ["--output", str(output)]
            success = subprocess.run(command, cwd=directory, env=environment, capture_output=True, text=True)
            self.assertEqual(success.returncode, 0, success.stderr)
            actual = json.loads(output.read_text(encoding="utf-8"))
            self.assertEqual(actual["APP_DESIGN_MIN_REVISION"], 120)
            self.assertIs(type(actual["APP_DESIGN_MIN_REVISION"]), int)
            self.assertEqual(actual, native_defines(environment))
            failure = subprocess.run(command, env=environment | {"APP_DESIGN_MIN_REVISION": "private-floor-sentinel"},
                                     cwd=directory, capture_output=True, text=True)
            self.assertNotEqual(failure.returncode, 0)
            self.assertNotIn("private-floor-sentinel", failure.stdout + failure.stderr)

    def test_cli_isolates_caller_resources_but_rejects_foreign_identity_in_its_own_root(self):
        environment, _ = foreign()
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            isolated = root / "isolated"
            output = isolated / "defines.json"
            command = isolated_cli(isolated) + ["--output", str(output)]
            caller_identity = root / "build/measurement/identity.json"
            caller_identity.parent.mkdir(parents=True)
            prepared = json.dumps({"schema_version": 1, "prepared": True,
                                  "store": "https://other.example.invalid", "build_version_code": "fixture"})
            caller_identity.write_text(prepared, encoding="utf-8")
            success = subprocess.run(command, cwd=root, env=environment, capture_output=True, text=True)
            self.assertEqual(success.returncode, 0, success.stderr)
            self.assertEqual(json.loads(output.read_text(encoding="utf-8")), native_defines(environment))
            owned_identity = isolated / "build/measurement/identity.json"
            owned_identity.parent.mkdir(parents=True)
            owned_identity.write_text(prepared, encoding="utf-8")
            output.unlink()
            failure = subprocess.run(command, cwd=root, env=environment, capture_output=True, text=True)
            self.assertNotEqual(failure.returncode, 0)
            self.assertIn("Prepared measurement identity does not match this build.", failure.stderr)
            self.assertFalse(output.exists())
            self.assertEqual(caller_identity.read_text(encoding="utf-8"), prepared)
            self.assertEqual(owned_identity.read_text(encoding="utf-8"), prepared)

    def test_every_native_build_uses_the_same_preflight_and_json_file(self):
        workflow = (ROOT / "codemagic.yaml").read_text(encoding="utf-8")
        builds = [step for step in re.split(r"(?m)^      - name:", workflow) if "flutter build " in step]
        # Include the iOS config-only dependency preparation: it must use the
        # exact same merchant inputs as all fourteen artifact build steps.
        if '  kidia-ipa-471:' in workflow:
            self.assertEqual(len(builds), 1)
            self.assertIn('flutter build ipa --release', builds[0])
            self.assertNotIn('--config-only', builds[0])
            self.assertEqual(workflow.count('publishing:'), 1)
            self.assertTrue(workflow.rstrip().endswith('    publishing:\n      app_store_connect:\n        auth: integration\n        submit_to_testflight: false\n        submit_to_app_store: true\n        cancel_previous_submissions: false\n        release_type: MANUAL'))
            self.assertEqual(workflow.count('triggering:'), 1)
            trigger = workflow.split('    triggering:', 1)[1].split('    integrations:', 1)[0]
            self.assertEqual(trigger.strip(), """events:
        - push
      branch_patterns:
        - pattern: 'codex/kidia-ios-471-20261231'
          include: true
          source: true""")
            self.assertIn('test "$CM_BRANCH" = codex/kidia-ios-471-20261231', workflow)
            self.assertIn('    max_build_duration: 17', workflow)
            self.assertEqual(workflow.count('app_store_connect: Kidia TestFlight Build'), 1)
        else:
            self.assertEqual(len(builds), 15)
            self.assertEqual(sum('--config-only' in step for step in builds), 1)
        for step in builds:
            preflight = 'python3 tool/native_build_defines81.py --output "${CM_BUILD_DIR:?}/.mobishop-native-defines.json"'
            if 'flutter build ios --simulator' in step:
                simulator = workflow.split('  mobishop-ios-simulator-check:', 1)[1]
                self.assertIn(preflight, simulator)
                self.assertLess(simulator.index(preflight), simulator.index('flutter build ios'))
            else:
                self.assertIn(preflight, step)
                self.assertLess(step.index("python3 tool/native_build_defines81.py"), step.index("flutter build "))
            self.assertIn('--dart-define-from-file="${CM_BUILD_DIR:?}/.mobishop-native-defines.json"', step)
            self.assertIn('--dart-define="STORE_URL=$STORE_URL"', step)


if __name__ == "__main__":
    unittest.main()
