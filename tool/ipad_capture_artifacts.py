"""Verify the 452 source, check the public design, and archive untouched simulator PNGs."""
import argparse
import base64
import hashlib
from io import BytesIO
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import time
from urllib.request import Request, urlopen
from zipfile import ZipFile, ZIP_STORED

CAPTURES = ['01-home', '02-categories', '03-products',
            '04-product-details', '05-product-gallery']
TARGETS = {
    'medium': (('iPhone 17 Pro', 'iPhone 16 Pro'), (1206, 2622)),
    'large': (('iPhone 17 Pro Max', 'iPhone 16 Pro Max'), (1320, 2868)),
}
TARGET_RUNTIME = 'com.apple.CoreSimulator.SimRuntime.iOS-26-5'
SOURCE_BASELINE = 'a90c881bec5dc711bff12f259faa2de8dc4fe279'
# SHA-256 over NUL-separated git ls-tree records in the 452 baseline, excluding only this QA overlay.
SOURCE_TREE = 'a3bddeb5f230a6eadfb3510527f7cf99483e4e37c2abd802ab62846f398267e8'
OVERLAY = {b'codemagic.yaml', b'integration_test/ipad_store_screenshots_test.dart',
           b'test_driver/ipad_store_screenshots_driver.dart', b'tool/ipad_capture_artifacts.py',
           b'tool/test_ipad_capture_artifacts.py'}
DESIGN_REVISION = 170
DESIGN_SHA = '4e59ec7b0ff9412249887f3ae525ad9b4d84853ba34db5c0f0f91d04406da622'
STORE = 'https://kidiastore.com'
DESIGN_URL = 'https://api.woomobile.app/v1/app-design/6990b322-e396-46bb-a188-a1e472b6bf64'


def require(condition, message):
    if not condition:
        raise ValueError(message)


def source_hash(tree):
    entries = (row for row in tree.split(b'\0') if row and row.split(b'\t', 1)[1] not in OVERLAY)
    return hashlib.sha256(b'\0'.join(entries)).hexdigest()


def verify_source():
    # Works with a shallow checkout. Never fetch another branch to validate the source.
    tree = subprocess.check_output(['git', 'ls-tree', '-rz', '--full-tree', 'HEAD'])
    require(source_hash(tree) == SOURCE_TREE, 'Checkout differs from Kidia 452 outside the five QA files')
    return subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip()


def check_design(data):
    encoded = data['bundle']
    require(str(data['revision']) == str(DESIGN_REVISION) and data['sha256'] == DESIGN_SHA and
            hashlib.sha256(encoded.encode('ascii')).hexdigest() == DESIGN_SHA,
            'Published design differs from revision 170')
    design = json.loads(base64.b64decode(encoded, validate=True))
    require(design['platform'] == 'woocommerce' and design['store_origin'].rstrip('/') == STORE,
            'Unexpected design identity')
    return encoded


def fetch_design():
    require(os.environ['APP_DESIGN_UPDATE_URL'] == DESIGN_URL and
            os.environ['APP_DESIGN_MIN_REVISION'] == str(DESIGN_REVISION) and
            os.environ['STORE_URL'] == STORE and os.environ['STORE_LOCALE'] == 'ar' and
            os.environ['BUILD_VERSION_CODE'] == '452', 'Unexpected storefront configuration')
    request = Request(DESIGN_URL, headers={'Accept': 'application/json', 'User-Agent': 'WooMobile-Native-Build/1.0'})
    for attempt in range(3):
        try:
            with urlopen(request, timeout=20) as response:
                require(response.geturl() == DESIGN_URL, 'Unexpected design redirect')
                return check_design(json.load(response))
        except OSError:
            if attempt == 2:
                raise
            time.sleep(3)


def target_form():
    form = os.environ.get('TARGET_FORM')
    require(form in TARGETS, 'TARGET_FORM must be medium or large')
    return form


def select(data):
    models, size = TARGETS[target_form()]
    devices = data['devices'].get(TARGET_RUNTIME, [])
    # simctl can list the previous generation first.
    for model in models:
        for device in devices:
            if device.get('isAvailable') and device['name'] == model:
                return {
                    'name': model, 'udid': device['udid'], 'runtime': TARGET_RUNTIME,
                    'deviceTypeIdentifier': device.get('deviceTypeIdentifier'),
                    'state': device.get('state'), 'expected_portrait_size': list(size),
                }
    raise ValueError(f'No available {" or ".join(models)} simulator on iOS 26.5')


def png_size(content, expected_size):
    require(len(content) >= 24 and content[:8] == b'\x89PNG\r\n\x1a\n' and
            content[12:16] == b'IHDR', 'Not a native PNG capture')
    size = struct.unpack('>II', content[16:24])
    require(size == expected_size, f'Unexpected capture size {size}, need portrait {expected_size}')
    return size


def check_report(report):
    require(report.get('data') == 'live public endpoints' and report.get('source') == SOURCE_BASELINE and
            report.get('build_source') == 452 and report.get('published_design_revision') == DESIGN_REVISION,
            'Unexpected app or data source')
    require(report.get('orders') == report.get('payments') == report.get('account_submissions') == 0,
            'Unexpected non-browsing action')
    require(report.get('home_hero_loaded') is True, 'Missing decoded home hero')
    for name, images, texts in zip(CAPTURES, [3, 3, 2, 1, 1], [4, 4, 4, 4, 0]):
        frame = report[name]
        require(frame['stable_frames'] >= 3 and frame['visible_decoded_images'] >= images and
                frame['visible_text_blocks'] >= texts, f'Incomplete screenshot for {name}')


def collect_pngs(directory, expected_size):
    # Use the same Pillow installation as the existing 452 icon builder. Never resave images.
    from PIL import Image

    rows = []
    pixels = set()
    for name in CAPTURES:
        file = directory / (name + '.png')
        content = file.read_bytes()
        width, height = png_size(content, expected_size)
        with Image.open(BytesIO(content), formats=['PNG']) as image:
            image.load()
            require(image.n_frames == 1, f'Unexpected animated PNG {name}')
            rgb = image.convert('RGB')
            require(any(high - low > 30 for low, high in rgb.getextrema()), f'Blank image {name}')
            pixels.add(hashlib.sha256(rgb.tobytes()).digest())
        rows.append(dict(file=file.name, width=width, height=height,
                         sha256=hashlib.sha256(content).hexdigest()))
    require(len(pixels) == len(CAPTURES), 'Repeated screenshots')
    return rows


def package(directory):
    form = target_form()
    models, size = TARGETS[form]
    commit = verify_source()
    build_id = os.environ.get('CM_BUILD_ID') or os.environ.get('FCI_BUILD_ID', '')
    require(re.fullmatch(r'[A-Za-z0-9_-]{6,100}', build_id), 'Missing provider build ID')
    require(not (directory / 'diagnostic-timeout.png').exists(), 'A screen timed out')
    check_report(json.loads((directory / 'capture-report.json').read_text()))
    device = json.loads((directory / 'device.json').read_text())
    require(device['name'] in models and device['runtime'] == TARGET_RUNTIME and
            device['expected_portrait_size'] == list(size) and
            device['udid'] == os.environ['IOS_TEST_DEVICE'], 'Wrong capture device')
    require(hashlib.sha256(Path('.kidia-design452').read_bytes()).hexdigest() == DESIGN_SHA,
            'Saved design changed')
    defines = json.loads(Path('.mobishop-native-defines.json').read_text())
    require(hashlib.sha256(defines['APP_DESIGN_BUNDLE'].encode('ascii')).hexdigest() == DESIGN_SHA and
            str(defines['APP_DESIGN_MIN_REVISION']) == str(DESIGN_REVISION), 'Unexpected compiled design')
    rows = collect_pngs(directory, size)
    result = dict(source=SOURCE_BASELINE, source_build=452, qa_overlay_commit=commit,
                  ci_build_id=build_id, published_design_revision=DESIGN_REVISION,
                  published_design_sha256=DESIGN_SHA, design_bundle_origin=STORE,
                  method='Flutter integration_test native iOS UIWindow on iPhone Simulator, original PNG bytes',
                  device=device, toolchain={'flutter': '3.47.8', 'xcode': '26.5'}, files=rows)
    (directory / 'manifest.json').write_text(json.dumps(result, indent=2))
    files = [row['file'] for row in rows] + ['manifest.json', 'device.json', 'capture-report.json',
                                            'flutter-version.txt', 'xcode-version.txt']
    target = directory.parent / f'Kidia-iPhone-{form}-build452-originals.zip'
    pending = target.with_suffix('.partial')
    with ZipFile(pending, 'w', compression=ZIP_STORED) as archive:
        for name in files:
            archive.write(directory / name, name)
    with ZipFile(pending) as archive:
        require(archive.namelist() == files and archive.testzip() is None, 'Archive integrity check failed')
    pending.replace(target)
    print(f'Verified five original {size[0]}x{size[1]} PNGs. Archive SHA-256:',
          hashlib.sha256(target.read_bytes()).hexdigest())


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('action', choices=['prepare', 'select', 'verify'])
    parser.add_argument('path', type=Path)
    args = parser.parse_args()
    if args.action == 'prepare':
        verify_source()
        args.path.write_text(fetch_design(), encoding='ascii')
        print('Verified Kidia 452 source and published design 170')
    elif args.action == 'select':
        device = select(json.loads(args.path.read_text()))
        output = Path('build/ipad-store-screenshots')
        output.mkdir(parents=True, exist_ok=True)
        (output / 'device.json').write_text(json.dumps(device))
        print(device['udid'])
    else:
        package(args.path)


if __name__ == '__main__':
    main()
