"""Freeze public measurement identity from the existing, matching Push project.

Never provisions Firebase, changes sign-in, or downloads private credentials.
The generated native files stay outside version control.
"""
import json
import hashlib
import os
from pathlib import Path
import plistlib
import re
import sys
import shutil
from urllib.parse import urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def read_public(url):
    request = Request(url, headers={"Accept": "application/json",
                                    "User-Agent": "WooMobile-Native-Build/1.0"})
    with build_opener(NoRedirect).open(request, timeout=20) as response:
        body = response.read(131073)
    if len(body) > 131072:
        raise ValueError("Public app configuration is too large.")
    value = json.loads(body)
    if not isinstance(value, dict):
        raise ValueError("Invalid public app configuration.")
    return value


def validate_config(config, push, *, store, platform, application_id):
    if (config.get("schema_version") != 1 or config.get("store_origin") != store.rstrip("/")
            or config.get("platform") != platform):
        raise ValueError("Measurement configuration belongs to another store or platform.")
    options = config.get("firebase")
    if options is None:
        if push.get("firebaseOptions"):
            raise ValueError("The existing Push project must be verified before measurement can be built.")
        return None
    if (not isinstance(options, dict) or config.get("native_application_id") != application_id
            or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+", application_id)):
        raise ValueError("Firebase app registration does not match the build identity.")
    expected = push.get("firebaseOptions", {})
    for key in ("projectId", "appId", "messagingSenderId", "apiKey"):
        if not isinstance(options.get(key), str) or options[key] != expected.get(key):
            raise ValueError("Measurement and Push Firebase identities do not match.")
    if (not re.fullmatch(r"[a-z][a-z0-9-]{4,28}[a-z0-9]", options["projectId"])
            or not re.fullmatch(r"\d{1,20}", options["messagingSenderId"])
            or not re.fullmatch(r"1:" + options["messagingSenderId"] + ":" + platform + r":[a-f0-9]+", options["appId"])
            or not re.fullmatch(r"[A-Za-z0-9_-]{20,200}", options["apiKey"])):
        raise ValueError("Invalid public Firebase client options.")
    if platform == "ios" and options.get("iosBundleId") != application_id:
        raise ValueError("Firebase iOS registration does not match the bundle.")
    if 'storageBucket' in options and (not isinstance(options['storageBucket'], str)
            or not re.fullmatch(r'[a-z0-9][a-z0-9.\-]{2,220}', options['storageBucket'])):
        raise ValueError('Invalid Firebase storage bucket.')
    return {key: value for key, value in options.items()
            if key in {"projectId", "appId", "messagingSenderId", "apiKey", "storageBucket", "iosBundleId"}}


def android_document(options, package):
    return {"project_info": {"project_number": options["messagingSenderId"], "project_id": options["projectId"],
                             **({"storage_bucket": options["storageBucket"]} if options.get("storageBucket") else {})},
            "client": [{"client_info": {"mobilesdk_app_id": options["appId"], "android_client_info": {"package_name": package}},
                        "api_key": [{"current_key": options["apiKey"]}], "services": {}}], "configuration_version": "1"}


def ios_document(options, bundle):
    return {"API_KEY": options["apiKey"], "GCM_SENDER_ID": options["messagingSenderId"], "PLIST_VERSION": "1",
            "BUNDLE_ID": bundle, "PROJECT_ID": options["projectId"], "GOOGLE_APP_ID": options["appId"],
            "IS_ADS_ENABLED": False, "IS_ANALYTICS_ENABLED": False, "IS_GCM_ENABLED": True,
            "IS_APPINVITE_ENABLED": False, "IS_SIGNIN_ENABLED": False,
            **({"STORAGE_BUCKET": options["storageBucket"]} if options.get("storageBucket") else {})}


def prepare(environment, root, fetch=read_public):
    root = root.resolve()
    update = environment.get("APP_DESIGN_UPDATE_URL", "")
    output = root / "build/measurement/identity.json"
    output.parent.mkdir(parents=True, exist_ok=True)
    previous = json.loads(output.read_text(encoding='utf-8')) if output.exists() else {}
    for relative in ('android/app/google-services.json', 'ios/Runner/GoogleService-Info.plist'):
        target = (root / relative).resolve()
        if not target.is_relative_to(root):
            raise ValueError('Generated Firebase path leaves the workspace.')
        if target.exists():
            digest = hashlib.sha256(target.read_bytes()).hexdigest()
            if previous.get('artifacts', {}).get(relative) != digest:
                raise ValueError('Existing Firebase configuration is not owned by this build preparation.')
            backup = output.parent / 'previous' / (target.name + '.' + digest)
            backup.parent.mkdir(parents=True, exist_ok=True)
            if not backup.exists(): shutil.copy2(target, backup)
            target.unlink()
    # A failed fetch cannot leave an old successful identity usable by the next command.
    output.write_text(json.dumps({'schema_version':1,'prepared':False}), encoding='utf-8')
    identity = {"schema_version": 1, "prepared": True, "store": environment.get("STORE_URL", ""),
                "build_version_code": environment.get('BUILD_VERSION_CODE', ''),
                "measurement_supported": bool(update),
                "platforms": {}, "artifacts": {}}
    documents = {}
    if not update and not environment.get('PUSH_CONFIG_URL'):
        output.write_text(json.dumps(identity), encoding="utf-8")
        return identity  # Legacy/unconfigured preview; no new default project.
    if update and not re.fullmatch(r"https://api\.woomobile\.app/v1/app-design/[a-f0-9-]{36}", update):
        raise ValueError("Invalid central app identity endpoint.")
    store = environment.get("STORE_URL", "").rstrip("/")
    push_url = environment.get("PUSH_CONFIG_URL", "")
    push_uri = urlsplit(push_url)
    store_uri = urlsplit(store)
    if (push_uri.scheme != "https" or push_uri.username or push_uri.password or push_uri.query or push_uri.fragment
            or push_uri.port not in (None, 443) or push_uri.hostname not in {"api.woomobile.app", store_uri.hostname}):
        raise ValueError("Push configuration must use the configured store or central host.")
    endpoint = update.replace("/app-design/", "/app-integrations/")
    for platform, env_key in (("android", "ANDROID_APPLICATION_ID"), ("ios", "IOS_BUNDLE_ID")):
        application_id = environment.get(env_key, "")
        if not application_id:
            continue
        query = "?" + urlencode({"platform": platform})
        push = fetch(push_url + query)
        if update:
            config = fetch(endpoint + query)
        else:
            # Legacy Push retains its exact existing destination. In particular,
            # iOS receives that default plist before any named Auth app starts.
            # This compatibility path does not claim measurement readiness.
            config = {'schema_version':1, 'store_origin':store, 'platform':platform,
                      'native_application_id':application_id, 'firebase':push.get('firebaseOptions')}
        options = validate_config(config, push,
                                  store=store, platform=platform, application_id=application_id)
        if options is None:
            continue
        identity["platforms"][platform] = {"project": options["projectId"], "app": options["appId"],
                                          "sender": options["messagingSenderId"], "application_id": application_id}
        relative = "android/app/google-services.json" if platform == "android" else "ios/Runner/GoogleService-Info.plist"
        if platform == "android":
            documents[relative] = json.dumps(android_document(options, application_id)).encode('utf-8')
        else:
            documents[relative] = plistlib.dumps(ios_document(options, application_id))
    projects = {(p["project"], p["sender"]) for p in identity["platforms"].values()}
    if len(projects) > 1:
        raise ValueError("Android and iOS must use the same managed Push project.")
    for relative, content in documents.items():
        target = root / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content)
        identity['artifacts'][relative] = hashlib.sha256(content).hexdigest()
    output.write_text(json.dumps(identity), encoding="utf-8")
    return identity


def build_defines(environment, root):
    path = root / "build/measurement/identity.json"
    if not path.exists():
        return {}
    identity = json.loads(path.read_text(encoding="utf-8"))
    if (identity.get("schema_version") != 1 or identity.get('prepared') is not True
            or identity.get("store") != environment.get("STORE_URL", "")
            or identity.get('build_version_code') != environment.get('BUILD_VERSION_CODE', '')):
        raise ValueError("Prepared measurement identity does not match this build.")
    for relative, digest in identity.get('artifacts', {}).items():
        if relative not in {'android/app/google-services.json', 'ios/Runner/GoogleService-Info.plist'}:
            raise ValueError('Unexpected measurement artifact.')
        target = root / relative
        if not target.is_file() or hashlib.sha256(target.read_bytes()).hexdigest() != digest:
            raise ValueError('Prepared native Firebase resource changed.')
    result = {"MEASUREMENT_BUILD": identity.get('measurement_supported', True) is True}
    platforms = identity.get("platforms", {})
    for platform in ("android", "ios"):
        record = platforms.get(platform)
        if record:
            expected = environment.get("ANDROID_APPLICATION_ID" if platform == "android" else "IOS_BUNDLE_ID")
            if record["application_id"] != expected:
                raise ValueError("Prepared measurement application identity changed.")
            result["MEASUREMENT_FIREBASE_" + platform.upper() + "_APP_ID"] = record["app"]
            result["MEASUREMENT_FIREBASE_PROJECT_ID"] = record["project"]
            result["MEASUREMENT_FIREBASE_SENDER_ID"] = record["sender"]
    return result


if __name__ == "__main__":
    try:
        prepare(os.environ, Path(__file__).resolve().parent.parent)
        print("Public measurement build identity prepared.")
    except Exception:
        print("Could not verify the existing Firebase app identity. No app will be released from this attempt.", file=sys.stderr)
        sys.exit(1)
