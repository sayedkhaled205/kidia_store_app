"""Verify/archive iOS symbols and synchronously upload to the frozen Firebase app."""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys


def uuids(path):
    output = subprocess.check_output(["dwarfdump", "--uuid", str(path)], text=True)
    values = set(re.findall(r"UUID: ([A-Fa-f0-9-]{36})", output))
    if not values:
        raise ValueError("No Mach-O UUID found.")
    return {value.upper() for value in values}


def run(root):
    receipt = root / 'build/measurement/ios-symbols-verification.json'
    if receipt.exists(): receipt.unlink()
    symbol_zip = root / 'build/measurement/ios-dSYMs.zip'
    if symbol_zip.exists(): symbol_zip.unlink()
    identity_file = root / "build/measurement/identity.json"
    if not identity_file.exists():
        return
    identity = json.loads(identity_file.read_text(encoding="utf-8"))
    if identity.get('prepared') is not True:
        raise ValueError('Measurement preparation did not finish.')
    if identity.get('measurement_supported') is False:
        return  # Legacy Push resources alone do not enable crash reporting.
    ios = identity.get("platforms", {}).get("ios")
    if not ios:
        return
    archive = root / "build/ios/archive/Runner.xcarchive"
    apps = list((archive / "Products/Applications").glob("*.app"))
    if len(apps) != 1:
        raise ValueError("Expected one archived iOS app.")
    with (apps[0] / "Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    if info["CFBundleIdentifier"] != ios["application_id"]:
        raise ValueError("Archived app does not match the verified Firebase app.")
    version = os.environ.get('BUILD_VERSION_CODE', '')
    if not version or identity.get('build_version_code') != version or str(info.get('CFBundleVersion')) != version:
        raise ValueError('Archived version does not match this build.')
    with (apps[0] / 'GoogleService-Info.plist').open('rb') as stream:
        firebase = plistlib.load(stream)
    for key, expected in {'PROJECT_ID':ios['project'], 'GOOGLE_APP_ID':ios['app'],
                          'GCM_SENDER_ID':ios['sender'], 'BUNDLE_ID':ios['application_id']}.items():
        if firebase.get(key) != expected:
            raise ValueError('Archived Firebase resources do not match the frozen identity.')
    binary = apps[0] / info["CFBundleExecutable"]
    dsym = archive / "dSYMs" / (apps[0].name + ".dSYM") / "Contents/Resources/DWARF" / info["CFBundleExecutable"]
    binary_ids = uuids(binary)
    if binary_ids != uuids(dsym):
        raise ValueError("iOS crash symbols do not match the archived app.")
    flutter_binary = apps[0] / 'Frameworks/App.framework/App'
    flutter_dsym = archive / 'dSYMs/App.framework.dSYM/Contents/Resources/DWARF/App'
    flutter_ids = uuids(flutter_binary)
    if flutter_ids != uuids(flutter_dsym):
        raise ValueError('Flutter AOT symbols do not match the archived app.')
    candidates = [p for p in (root / "build/ios").rglob("upload-symbols")
                  if p.parent.name == "Crashlytics" and p.parent.parent.name == "firebase-ios-sdk"]
    if len(candidates) != 1:
        raise ValueError("Could not identify the resolved Firebase SPM symbol uploader.")
    uploader = candidates[0]
    output = root / "build/measurement"
    shutil.make_archive(str(output / "ios-dSYMs"), "zip", archive / "dSYMs")
    # upload-symbols blocks until completion; Crashlytics/run starts background
    # work and therefore cannot be used as proof that symbol delivery finished.
    subprocess.run([str(uploader), "-ai", ios["app"], "-p", "ios", str(archive / "dSYMs")],
                   check=True, timeout=240, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    receipt.write_text(json.dumps({
        "application_id": ios["application_id"], "firebase_app_id": ios["app"],
        "binary_uuids": sorted(binary_ids), "upload_completed": True,
        'build_version_code': version, 'flutter_uuids': sorted(flutter_ids),
        "uploader_sha256": hashlib.sha256(uploader.read_bytes()).hexdigest(),
    }, indent=2), encoding="utf-8")


if __name__ == "__main__":
    try:
        run(Path(__file__).resolve().parent.parent)
        print("Measurement symbols verified for configured platforms.")
    except Exception:
        print("Crash symbol verification/upload did not complete. See retained archive; do not report diagnostics as verified.", file=sys.stderr)
        sys.exit(1)
