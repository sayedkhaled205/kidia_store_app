"""Select the new Kidia listing in a clean, single-platform job.

Use --show to inspect IDs offline. Without --show we check the store's
current native login settings before writing any job variables. No upload.
"""
import argparse
import json
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from prepare_native_auth_build import fetch_public_config, prepare

PROFILE = Path(__file__).with_name("kidia-new-android.json")


def identity(target, env, profile=PROFILE):
    # Existing Android checkout consumes this same file with --dart-define-from-file.
    spec = json.loads(profile.read_text(encoding="utf-8"))
    if spec.get("STORE_URL") != "https://kidiastore.com" or spec.get("STORE_PLATFORM") != "woocommerce":
        raise ValueError("Wrong store")
    if spec.get("PUSH_CONFIG_URL") != spec["STORE_URL"] + "/wp-json/mobishop/v1/push/config":
        raise ValueError("Missing or incorrect Kidia PUSH_CONFIG_URL")
    app = spec["KIDIA_ANDROID_APPLICATION_ID"]
    if app != "com.kidiastore.app":
        raise ValueError("Unexpected Kidia identity")
    # Both native jobs pass PUSH_CONFIG_URL as a separate Flutter define.
    values = {"STORE_URL": spec["STORE_URL"], "STORE_PLATFORM": spec["STORE_PLATFORM"],
              "PUSH_CONFIG_URL": spec["PUSH_CONFIG_URL"],
              "KIDIA_NATIVE_APP_ID": app}
    if target == "ios":
        values.update(IOS_BUNDLE_ID=app, APPLE_SIGN_IN_REQUIRED="true")
        other = ("ANDROID_APPLICATION_ID", "ORG_GRADLE_PROJECT_APPLICATION_ID",
                 "MOBISHOP_REQUIRED_ANDROID_LOGIN")
    elif target == "android":
        values.update(ANDROID_APPLICATION_ID=app, ORG_GRADLE_PROJECT_APPLICATION_ID=app,
                      MOBISHOP_ANDROID_BUILD_MODE="release", MOBISHOP_REQUIRE_RELEASE_SIGNING="true",
                      MOBISHOP_REQUIRED_ANDROID_LOGIN="google,facebook_native")
        other = ("IOS_BUNDLE_ID", "MOBISHOP_QA_KEYSTORE_PATH", "MOBISHOP_QA_CERT_SHA256", "MOBISHOP_QA_KEYSTORE")
    else:
        raise ValueError("Unknown platform")
    for key, val in values.items():
        if env.get(key) and env[key] != val:
            raise ValueError("Conflicting " + key)
    if any(env.get(key) for key in other):
        raise ValueError("Choose a clean single-platform job")
    return values


def check_login(values, env, fetcher=fetch_public_config):
    # Keep the existing store's auth settings intact. A new bundle must
    # have matching clients before attempting an archive.
    context = {**env, **values}
    if context.get("NATIVE_AUTH_CONFIG_JSON") or context.get("NATIVE_AUTH_CONFIG_FILE"):
        raise ValueError("Check the live store configuration, not an override")

    with TemporaryDirectory() as tmp:
        prepare(context, Path(tmp) / "auth.json", fetcher=fetcher)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=["android", "ios"])
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--show", action="store_true")
    group.add_argument("--env-file", type=Path)
    args = parser.parse_args()
    values = identity(args.target, os.environ)
    if args.show:
        print(json.dumps(values, indent=2))
        return
    try:
        check_login(values, os.environ)
    except Exception:
        raise SystemExit("Stop before build. Check Kidia native sign-in settings for " + args.target) from None
    if args.env_file:
        with args.env_file.open("a", encoding="utf-8") as output:
            for name, value in values.items():
                output.write("\n" + name + "=" + value)
            output.write("\n")
    print("Store sign-in settings match. Platform registrations and signing still require verification.")


if __name__ == "__main__":
    main()
