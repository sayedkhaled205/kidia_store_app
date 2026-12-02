"""Prepare exact source candidates from reviewed live exports; never deploy."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tarfile


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--baseline', type=Path, required=True)
    parser.add_argument('--hub-baseline', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    source = Path(__file__).resolve().parent
    output = args.output.resolve()
    if output.exists():
        raise SystemExit('Use a new package directory; existing packages are immutable.')
    backend = output / 'backend'
    shutil.copytree(source / 'backend', backend)
    routes = (source / 'route-additions.php').read_text(encoding='utf-8')
    post = routes[routes.index('Route::post'):routes.index('// GET belongs')].strip()
    get = routes[routes.index('Route::get'):].strip()
    for relative, addition in [('routes/web.php', post), ('routes/woomobile.php', get)]:
        target = backend / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        before = (args.baseline / relative).read_bytes()
        if b'AppMeasurementController' in before:
            raise SystemExit('Baseline already contains measurement routes; reconcile it first.')
        target.write_bytes(before.rstrip() + b'\n\n// App measurement v1 routes.\n' + addition.encode('utf-8') + b'\n')
    files = []
    for candidate in sorted(backend.rglob('*')):
        if not candidate.is_file():
            continue
        relative = candidate.relative_to(backend).as_posix()
        baseline = args.baseline / relative
        if not baseline.is_file():
            baseline = args.hub_baseline / relative
        files.append({'path': relative, 'before': sha(baseline), 'after': sha(candidate)})
    dependencies = []
    for relative in ['app/Services/ConnectedStorePush.php', 'app/Services/StoreNotifications.php', 'bootstrap/app.php']:
        baseline = args.baseline / relative
        if not baseline.is_file():
            raise SystemExit('Missing reviewed dependency: ' + relative)
        dependencies.append({'path': relative, 'sha256': sha(baseline)})
    # Audited via the server terminal: provider boot must only register listeners.
    # Pin those exact bytes too, so later bootstrap changes invalidate deployment.
    provider_review = json.loads((args.baseline / 'provider-review.json').read_text(encoding='utf-8'))
    provider_paths = {'bootstrap/providers.php', 'app/Providers/AppServiceProvider.php'}
    if not provider_review.get('reviewed') or {p['path'] for p in provider_review['files']} != provider_paths:
        raise SystemExit('Missing reviewed application provider inventory.')
    for entry in provider_review['files']:
        digest = entry['sha256']
        if len(digest) != 64 or any(c not in '0123456789abcdef' for c in digest):
            raise SystemExit('Invalid reviewed provider hash.')
        dependencies.append({'path': entry['path'], 'sha256': digest})
    manifest = {'files': files, 'dependencies': dependencies}
    (output / 'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    for name in ['preflight-laravel.php', 'view-fixtures.json', 'manage_backend.py']:
        shutil.copy2(source / name, output / name)
    archive = output.with_suffix('.tar.gz')
    with tarfile.open(archive, 'w:gz') as bundle:
        for path in sorted(output.rglob('*')):
            if path.is_file():
                bundle.add(path, arcname=path.relative_to(output).as_posix(), recursive=False)
    print(json.dumps({'package': str(archive), 'sha256': sha(archive), 'bytes': archive.stat().st_size,
                      'files': len(files), 'deployed': False}))


if __name__ == '__main__':
    main()
