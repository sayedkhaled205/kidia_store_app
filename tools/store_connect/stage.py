"""Run from a SHA-256 pinned local bundle under the WooMobile API root.
The loader supplies z (an in-memory ZipFile), mode and bundle_sha.
Preflight and activation independently pin all replaced files. No DB changes.
"""
import hashlib
import json
import os
from pathlib import Path
import pwd
import re
import stat
import subprocess
import tempfile

root = Path('/home/woomobile/woomobile-api')
if Path.cwd() != root or root.resolve() != root or mode not in ('check', 'apply', 'rollback', 'verify'):
    raise RuntimeError('Unexpected installation target')
account = pwd.getpwnam('woomobile')
php = '/opt/cpanel/ea-php83/root/usr/bin/php'
backup = Path('/root/woomobile-builder453-' + bundle_sha[:16])
manifest = json.loads(z.read('manifest.json'))
views = 'resources/views/portal/'
index = 'public/mobishop-builder-v26/index.html'
controller = 'app/Http/Controllers/Portal/StoreController.php'
odoo = views + 'odoo-connect.blade.php'
cards = views + 'integrations.blade.php'
before = dict(manifest['before'])
before.update({
    controller: '0b8739c5d6ffdbf58e36d0a5d58868302a6fb936a7c32e1cbe72d3f25451fcb3',
    odoo: '092de8237911ca6c95057698ae3019d7dc70197e3d642ecd94a0e04331552db0',
    cards: '04fcf9274b79e75b8a2d89ec1996f539543ef0fe8f38adc156bbfa2f1ef10e76',
    'public/account-integrations.css': '46cd9603da6090a5b982da761707c5b10d637749a609c3f4f93b81661cedd101',
})
def check(ok, msg):
    if not ok:
        raise RuntimeError(msg)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def local(name):
    p = root / name
    check(not name.startswith('/') and '..' not in p.parts and p.resolve() == p, 'Unsafe path ' + name)
    return p

def read(name, expected):
    data = local(name).read_bytes()
    check(sha(data) == expected, 'Changed baseline ' + name + ' ' + sha(data))
    return data

def publish(name, data):
    path = local(name)
    cursor = root
    for step in Path(name).parts[:-1]:
        cursor = cursor / step
        if not cursor.is_dir():
            cursor.mkdir(mode=0o755)
            os.chown(cursor, account.pw_uid, account.pw_gid)
    old = path.stat() if path.exists() else None
    fd, temp = tempfile.mkstemp(dir=str(path.parent), prefix='.wm-staging-')
    try:
        with os.fdopen(fd, 'wb') as out:
            out.write(data)
            out.flush()
            os.fsync(fd)
            os.fchmod(fd, stat.S_IMODE(old.st_mode) if old else 0o644)
            os.fchown(fd, old.st_uid if old else account.pw_uid, old.st_gid if old else account.pw_gid)
        os.replace(temp, str(path))
    finally:
        if os.path.isfile(temp):
            os.unlink(temp)

def compile_php(name, body):
    if name.endswith('blade.php'):
        invocation = r"""require 'vendor/autoload.php'; $app=require 'bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
echo app('blade.compiler')->compileString(stream_get_contents(STDIN));"""
        body = subprocess.run(['runuser','-u','woomobile','--',php,'-r',invocation],
                              input=body, stdout=subprocess.PIPE, check=True).stdout
        check(b'<?php' in body or name.endswith('connection-help.blade.php'), 'Blade compilation failed')
    subprocess.run([php,'-n','-l'], input=body, check=True, stdout=subprocess.PIPE)

def prior(name):
    if mode in ('rollback','verify'):
        body = (backup / name).read_bytes()
        check(sha(body) == before[name], 'Backup mismatch')
        return body
    return read(name, before[name])

def inject(name, pattern, content, after=False):
    body = prior(name)
    hits = list(re.finditer(pattern, body, flags=re.I))
    check(len(hits) == 1, 'Expected exactly one insertion point ' + name)
    pos = hits[0].end() if after else hits[0].start()
    return body[:pos] + content + body[pos:]

delta = {k: z.read('delta/' + k) for k in manifest['files']}
for name, digest in manifest['files'].items():
    check(sha(delta[name]) == digest, name)
if manifest.get('web_only'):
    check(all(key.startswith('public/mobishop-builder-v26/') for key in delta), 'Only preview assets are allowed')
    before = manifest['before']
    replace = [index]
else:
    delta[odoo] = inject(odoo, br'<form\s+method="post"', b"@include('portal.odoo-connection-help')\n        ")
    delta[cards] = inject(cards, br'<link\b[^>]*account-integrations\.css[^>]*>',
        b'\n<style>\n' + z.read('cards.css') + b'\n</style>', after=True)
    replace = [cards, odoo, controller, index]
for rel, digest in manifest['tree'].items():
    body = read(manifest['old'] + '/' + rel, digest)
    delta.setdefault(manifest['new'] + '/' + rel, body)
order = [key for key in delta if key not in before] + replace
check(len(order) == len(delta), 'Unexpected existing path')
if mode in ('verify','rollback'):
    for key in order:
        read(key, sha(delta[key]))
    if mode == 'rollback':
        for key in reversed(replace):
            publish(key, prior(key))
        print('Restored prior routes, pages and index. Immutable resources retained.')
    else:
        print('Verified',len(order),'published files')
else:
    for key in before:
        read(key, before[key])
    for key in order:
        if key not in before and local(key).exists():
            read(key, sha(delta[key]))
        if key.endswith('.php'):
            compile_php(key, delta[key])
    print('Preflight passed', len(order), 'files, including compiled views')
    if mode == 'apply':
        backup.mkdir(mode=0o700)
        for key in replace:
            path = backup / key
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(prior(key))
        (backup / 'after.json').write_text(json.dumps({key: sha(delta[key]) for key in order}))
        edited = []
        try:
            for key in order:
                if key in before:
                    read(key, before[key])
                elif local(key).exists():
                    read(key, sha(delta[key]))
                    continue
                publish(key, delta[key])
                edited.append(key)
                read(key, sha(delta[key]))
            print('Activated. Backup', backup)
        except BaseException:
            for key in reversed(edited):
                if key in before:
                    read(key, sha(delta[key]))
                    publish(key, (backup / key).read_bytes())
            raise
