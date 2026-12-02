"""CAS deployment of optional measurement settings; never changes store data."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

ROOT = Path('/home/woomobile/woomobile-api')
PACKAGE = Path(__file__).resolve().parent
BACKUP = Path('/root/kidia-native-measurement-backup-20261202')
PHP = '/opt/cpanel/ea-php83/root/usr/bin/php'
MANIFEST = json.loads((PACKAGE / 'manifest.json').read_text())


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None


def safe_target(relative):
    path = ROOT / relative
    if Path(relative).is_absolute() or '..' in Path(relative).parts or path.is_symlink() or not path.resolve().is_relative_to(ROOT.resolve()):
        raise RuntimeError('Unsafe deployment path')
    return path


def rows():
    for entry in MANIFEST['files']:
        candidate = PACKAGE / 'backend' / entry['path']
        if sha(candidate) != entry['after']:
            raise RuntimeError('Candidate integrity mismatch: ' + entry['path'])
        yield entry, safe_target(entry['path']), candidate


def state():
    targets = list(rows())
    if all(sha(path) == entry['after'] for entry, path, _ in targets):
        return 'after'
    if all(sha(path) == entry['before'] for entry, path, _ in targets):
        return 'before'
    raise RuntimeError('Live source changed; reconcile before writing.')


def checked(command, environment=None):
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True,
                            env={**os.environ, **(environment or {})})
    if result.returncode:
        (PACKAGE / 'last-failure-private.log').write_text(result.stdout + result.stderr)
        os.chmod(PACKAGE / 'last-failure-private.log', 0o600)
        raise RuntimeError('Command failed; details retained in private package directory.')
    return result.stdout


def write(path, data, metadata):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + '.measurement-tmp')
    with temporary.open('xb') as stream:
        stream.write(data)
    os.chmod(temporary, metadata['mode'])
    os.chown(temporary, metadata['uid'], metadata['gid'])
    os.replace(temporary, path)


def verify_completed_activation():
    receipt_path = PACKAGE / 'deployment.json'
    before_path = BACKUP / 'before.json'
    if not receipt_path.is_file() or not before_path.is_file():
        raise RuntimeError('Source is after but activation is unconfirmed; inspect the interrupted deployment.')
    receipt = json.loads(receipt_path.read_text())
    before = json.loads(before_path.read_text())
    cache = Path(before['cache']['path'])
    if cache.is_symlink() or not cache.resolve().is_relative_to((ROOT / 'bootstrap/cache').resolve()):
        raise RuntimeError('Unexpected completed route cache path')
    expected_routes = {'portal.integrations.measurement', 'api.app-integrations.config'}
    if (receipt.get('deployed') is not True or receipt.get('state') != 'after'
            or before['manifest'] != MANIFEST
            or sha(cache) != receipt.get('route_cache_sha256')
            or not expected_routes.issubset({r.get('name') for r in receipt.get('routes', [])})):
        raise RuntimeError('Completed activation changed; inspect before retrying.')


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else 'status'
    if mode not in ('status', 'preflight', 'apply'):
        raise RuntimeError('Unknown operation')
    current = state()
    for dependency in MANIFEST['dependencies']:
        if sha(safe_target(dependency['path'])) != dependency['sha256']:
            raise RuntimeError('Dependency changed: ' + dependency['path'])
    if mode == 'status':
        print(json.dumps({'state': current, 'files': len(MANIFEST['files'])}))
        return
    for entry, _, candidate in rows():
        if candidate.suffix == '.php' and not candidate.name.endswith('.blade.php'):
            checked([PHP, '-l', str(candidate)])
    checked(['unshare', '--net', '--', PHP, str(PACKAGE / 'preflight-laravel.php'), str(ROOT)])
    result = json.loads((PACKAGE / 'preflight-output/result.json').read_text())
    if result.get('passed') is not True:
        raise RuntimeError('Preflight did not pass')
    if current == 'after' and mode == 'apply':
        verify_completed_activation()
    if mode == 'preflight' or current == 'after':
        print(json.dumps({'preflight': True, 'checks': len(result['checks']), 'state': current}))
        return
    # Read the actual cache path without booting services or running providers.
    cache_info = json.loads(checked([PHP, '-r',
        "require 'vendor/autoload.php'; $app=require 'bootstrap/app.php'; "
        "(new Illuminate\\Foundation\\Bootstrap\\LoadEnvironmentVariables)->bootstrap($app); "
        "echo json_encode(['path'=>$app->getCachedRoutesPath(),'cached'=>is_file($app->getCachedRoutesPath())]);"]))
    cache = Path(cache_info['path'])
    if cache.is_symlink() or not cache.resolve().is_relative_to((ROOT / 'bootstrap/cache').resolve()):
        raise RuntimeError('Unexpected route cache path')
    if BACKUP.exists():
        raise RuntimeError('Backup already exists; inspect previous attempt before retrying')
    BACKUP.mkdir(mode=0o700)
    cache_before = sha(cache)
    cache_metadata = None
    if cache_info['cached']:
        cached_stat = cache.stat()
        cache_metadata = {'mode': cached_stat.st_mode & 0o777, 'uid': cached_stat.st_uid, 'gid': cached_stat.st_gid}
        shutil.copy2(cache, BACKUP / 'route-cache.php')
    baseline = ROOT.stat()
    metadata = {}
    for entry, path, _ in rows():
        stat = path.stat() if path.exists() else baseline
        metadata[entry['path']] = {'mode': stat.st_mode & 0o777 if path.exists() else 0o644,
                                    'uid': stat.st_uid, 'gid': stat.st_gid, 'existed': path.exists()}
        if path.exists():
            saved = BACKUP / entry['path']
            saved.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, saved)
    record = {'manifest': MANIFEST, 'metadata': metadata, 'cache': cache_info, 'cache_sha256': cache_before, 'cache_metadata': cache_metadata}
    (BACKUP / 'before.json').write_text(json.dumps(record, indent=2))
    completed = []
    cache_written = False
    cache_after = cache_before
    try:
        if state() != 'before' or sha(cache) != cache_before:
            raise RuntimeError('Concurrent change before deployment')
        for dependency in MANIFEST['dependencies']:
            if sha(safe_target(dependency['path'])) != dependency['sha256']:
                raise RuntimeError('Dependency changed during preflight')
        # New classes before controller/view, then routes; the view has a route-exists guard.
        priority = lambda row: (0 if row[0]['before'] is None else 2 if row[0]['path'].startswith('routes/') else 1, row[0]['path'])
        for entry, path, candidate in sorted(rows(), key=priority):
            if sha(path) != entry['before']:
                raise RuntimeError('Concurrent source change during deployment')
            write(path, candidate.read_bytes(), metadata[entry['path']])
            completed.append((entry, path))
        if sha(cache) != cache_before:
            raise RuntimeError('Concurrent route cache change')
        candidate_cache = PACKAGE / 'route-cache-candidate.php'
        if candidate_cache.exists() or candidate_cache.is_symlink():
            raise RuntimeError('Private route candidate already exists; inspect previous attempt')
        route_environment = {'APP_ROUTES_CACHE': str(candidate_cache)}
        if cache_info['cached']:
            checked([PHP, 'artisan', 'route:cache'], route_environment)
            cache_after = sha(candidate_cache)
            if cache_after is None:
                raise RuntimeError('Private route cache was not generated')
        registered = []
        for prefix, expected in [('account/integrations', 'portal.integrations.measurement'), ('v1/app-integrations', 'api.app-integrations.config')]:
            routes = json.loads(checked([PHP, 'artisan', 'route:list', '--path=' + prefix, '--json'], route_environment))
            if not any(route.get('name') == expected for route in routes):
                raise RuntimeError('Route registration not confirmed')
            registered.extend(routes)
        if state() != 'after':
            raise RuntimeError('Post-deployment source mismatch')
        if sha(cache) != cache_before:
            raise RuntimeError('Concurrent route cache change before activation')
        if cache_info['cached']:
            if sha(candidate_cache) != cache_after:
                raise RuntimeError('Private route cache changed before activation')
            write(cache, candidate_cache.read_bytes(), cache_metadata)
            cache_written = True
    except Exception:
        # Validate the entire rollback set before changing its first file.
        if sha(cache) != (cache_after if cache_written else cache_before):
            raise RuntimeError('Rollback stopped: concurrent route cache edit')
        for entry, path in completed:
            if sha(path) != entry['after']:
                raise RuntimeError('Rollback stopped: concurrent source edit')
            meta = metadata[entry['path']]
            if meta['existed'] and sha(BACKUP / entry['path']) != entry['before']:
                raise RuntimeError('Backup integrity mismatch')
        if cache_written:
            if sha(cache) != cache_after:
                raise RuntimeError('Rollback stopped: concurrent route cache edit')
            if sha(BACKUP / 'route-cache.php') != cache_before:
                raise RuntimeError('Route cache backup integrity mismatch')
            write(cache, (BACKUP / 'route-cache.php').read_bytes(), cache_metadata)
        retained = []
        for entry, path in reversed(completed):
            meta = metadata[entry['path']]
            if meta['existed']:
                write(path, (BACKUP / entry['path']).read_bytes(), meta)
            else:
                # An already-running request can still reference a new class.
                # Leave unreferenced new classes until a reviewed cleanup.
                retained.append(entry['path'])
        (PACKAGE / 'rollback.json').write_text(json.dumps({'restored_existing_files': True,
            'retained_new_files': retained, 'retry_requires_review': True}, indent=2))
        raise
    receipt = {'deployed': True, 'state': state(), 'time': time.time(), 'backup': str(BACKUP),
               'files': len(completed), 'route_cache_sha256': sha(cache), 'routes': registered,
               'store_settings_written': False, 'design_changed': False}
    (PACKAGE / 'deployment.json').write_text(json.dumps(receipt, indent=2))
    print(json.dumps(receipt))


if __name__ == '__main__':
    main()
