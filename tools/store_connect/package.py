"""Rebuild a versioned web-preview delta on the verified 448 editor, never a mobile release."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
from zipfile import ZipFile, ZIP_DEFLATED

here = Path(__file__).resolve().parent
diag, base, plugin = map(Path, sys.argv[1:4])
prior = Path(sys.argv[4]) if len(sys.argv) > 4 else None
static = diag / 'evidence/site'
candidate = diag / 'candidate'
web = diag / 'webbuild'
with ZipFile(base / 'preview/runtime448-preview-delta.zip') as archive:
    old = json.loads(archive.read('manifest.json'))

def digest(data):
    return hashlib.sha256(data).hexdigest()

def checked(data, expected):
    if digest(data) != expected:
        raise ValueError((expected, digest(data)))
    return data

def replace(data, before, after, count=1):
    if data.count(before) != count:
        raise ValueError(('Anchor changed', before, data.count(before)))
    return data.replace(before, after)

def js(name):
    return (here / name).read_text(encoding='utf-8').strip() + '\n'

def source(key):
    return (static / old[key]).read_bytes().decode('utf-8')

def check_web():
    for name in old['new_tree']:
        if name in ('.htaccess', 'index.html', 'main.dart.js'):
            continue
        prior = (base / 'webbuild' / name).read_bytes()
        built = (web / name).read_bytes()
        if name == 'flutter_bootstrap.js':
            prior = prior.replace(b'},{}]};', b'}]};')
        if prior != built:
            raise ValueError('Update preview assets explicitly: ' + name)

check_web()
index = checked((static / 'index.html').read_bytes(), old['after_index']).decode()
inspector = 'assets/preview-inspector-a8514cd28b33.js'
preview = (web / 'main.dart.js').read_bytes()
folder = 'assets/flutter-preview-runtime453-' + digest(preview)[:12]
prefix = 'public/mobishop-builder-v26/'
shutil.copytree(static, candidate, dirs_exist_ok=True)
files = {}
def asset(stem, content, ext='.js'):
    data = content.encode()
    path = stem + digest(data)[:12] + ext
    files[prefix + path] = data
    (candidate / path).write_bytes(data)
    if ext == '.js':
        subprocess.run(['node', '--check', str(candidate / path)], check=True)
    return path

child = source('child')
start = child.index("          const connect = Array.from(root.querySelectorAll('a,button')).find(function (node) { return node.textContent.trim() === 'Connect website'; });")
end = child.index('\n          }\n', start) + len('\n          }')
if 'setupLink.click()' not in child[start:end]:
    raise ValueError('Unexpected connect target')
child = child[:start] + "          WooConnect.bind(root, parent.document.documentElement.dataset.mobishopStore);" + child[end:]
child = replace(child, "label(store.license_plan, '—')", "WooConnect.plan(store.license_plan, document.documentElement.lang === 'ar')")
child = replace(child, "if (page === 'category') {", "if (page === 'category') {\n      WooConnect.category(layout, values);")
marker = "  async function hydrate(payload) {"
child = replace(child, marker, js('../builder_review/product-hydration.js') + '\n' +
                js('../builder_review/account-toolbar.js') + '\n' + marker)
marker = "    if (window.KidiaCategoryMenu) window.KidiaCategoryMenu.restore();"
child = replace(child, marker, "    if (screen === 'product-builder') restoreProductControls(root, hydratedFields);\n"
                "    if (screen === 'account-builder') showAccountToolbar(root);\n" + marker)
child = js('overview.js') + replace(child, old['new_dir'], folder, 2)
child_path = asset('assets/screen-frame-runtime453-', child)
frame = asset('screen-frame-runtime453-', replace(source('frame'), old['child'], child_path), '.html')
icon_js = asset('assets/app-icon-runtime453-', (static / 'assets/app-icon-v288.js').read_text(encoding='utf-8')
                + '\n' + js('../builder_review/icon-pencils.js'))
icon = asset('app-icon-runtime453-', replace((static / 'app-icon-v288.html').read_text(encoding='utf-8'),
             'assets/app-icon-v288.js?v=2', icon_js), '.html')
shell = replace(source('parent'), 'app-icon-v288.html?v=3', icon)
parent = asset('assets/central-runtime453-', replace(replace(shell, old['frame'], frame, 2), old['new_dir'], folder, 2))
new_inspector = asset('assets/preview-inspector-', js('../../tool/builder-assets/preview-inspector.js'))
index = replace(replace(index, old['parent'], parent), inspector, new_inspector).encode()
(candidate / 'index.html').write_bytes(index)
files[prefix + 'index.html'] = index
files[prefix + folder + '/main.dart.js'] = preview
files['public/downloads/wordpress/mobi2app-connector-1.46.150.zip'] = checked(
    plugin.read_bytes(), 'dfb8bea68211efe5de663bfe6b4aa0e2954ad7c583ad9c1b6a1c23c271edf710')
for path in (here / 'portal').rglob('*.php'):
    files[path.relative_to(here / 'portal').as_posix()] = path.read_bytes()

manifest = {
    'old': prefix + old['new_dir'], 'new': prefix + folder, 'tree': old['new_tree'],
    'before': {prefix + name: digest((static / name).read_bytes())
               for name in [old['child'], old['frame'], old['parent'], 'index.html', inspector,
                            'app-icon-v288.html', 'assets/app-icon-v288.js']},
    'files': {key: digest(value) for key, value in files.items()},
}
bundle = diag / 'wm-builder-connect453-final.zip'
if prior:
    # An incremental preview refresh must pin the already active version,
    # never overwrite portal or connector files with an earlier copy.
    with ZipFile(prior) as last:
        baseline = json.loads(last.read('manifest.json'))
    manifest['web_only'] = True
    manifest['before'].update({k: v for k, v in baseline['files'].items() if k.startswith(prefix)})
    files = {k: v for k, v in files.items() if k.startswith(prefix) and
             (k == prefix + 'index.html' or digest(v) != manifest['before'].get(k))}
    manifest['files'] = {key: digest(value) for key, value in files.items()}
    bundle = diag / 'wm-builder-453-toolbar.zip'
with ZipFile(bundle, 'w', compression=ZIP_DEFLATED) as f:
    for name, data in files.items():
        f.writestr('delta/' + name, data)
    f.writestr('manifest.json', json.dumps(manifest, sort_keys=True))
    f.write(here / 'cards.css', 'cards.css')
    f.write(here / 'stage.py', 'stage.py')
(diag / 'evidence' / ('toolbar.json' if prior else 'manifest.json')).write_text(
    json.dumps(manifest, indent=2), encoding='utf-8')
print(bundle, bundle.stat().st_size, digest(bundle.read_bytes()))
