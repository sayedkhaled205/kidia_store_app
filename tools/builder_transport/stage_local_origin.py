"""Prepare the four portal files for review. Never edit a live site or its route list."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
SERVICE = "app/Services/"
TRANSPORT = SERVICE + "BuilderStoreRequest.php"
STATE = SERVICE + "BuilderApplicationState.php"
MEDIA = SERVICE + "BuilderMediaLibrary.php"
PORTAL = "app/Http/Controllers/Portal/DashboardController.php"
BASE = {
    TRANSPORT: "4c32918f6f92fc521d9ac0e353dfeb8780d4fc7c3d80f80a656c01ff9a682791",
    STATE: "211f9ae41c085088d06d213d7e62488305874914fe4a277946a978c1777ee3dd",
    MEDIA: "d159ffdab7d509db978771dbe0083382fd5f652f50efe463eb4cc0b1fc00d873",
    PORTAL: "8cde0ecbebf36ab65140f5e5f91de3acbd480e7fc781a0ea4432e2716c1746de",
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def once(text, old, new):
    if text.count(old) != 1:
        raise ValueError("Reconcile the live code before staging")
    return text.replace(old, new)


def controller(text):
    lines = text.splitlines(keepends=True)
    changes = 0
    for i, line in enumerate(lines):
        if 'BuilderStoreRequest::class)->send(' not in line:
            continue
        if '->get($base.' in line and '->withOptions($transportOptions)' in line:
            lines[i] = once(line, ', 20)->throw();', ', 20, $store)->throw();')
            changes += 1
        elif 'function (array $options) use ($store, $base, $page)' in line:
            end = next(j for j in range(i+1, i+12) if '}, $budget)->throw();' in lines[j])
            lines[end] = once(lines[end], '}, $budget)->throw();', '}, $budget, $store)->throw();')
            changes += 1
    if changes != 3:
        raise ValueError("Expected two Woo catalog calls and a brand request")
    return ''.join(lines)


def media(text):
    # Preserve the existing media deadline and no-redirect policy.
    return once(text, "->withOptions(['allow_redirects'=>false])",
                "->withOptions(['allow_redirects'=>false] + BuilderStoreRequest::originOptions($store))")


def stage(root, output, php):
    if output.exists():
        raise ValueError("Select a fresh private staging directory")
    original = {}
    for name, fingerprint in BASE.items():
        data = (root/name).read_bytes()
        if digest(data) != fingerprint:
            raise ValueError("Live file changed: "+name+" "+digest(data))
        original[name] = data
    pending = {
        TRANSPORT: (HERE/'backend/BuilderStoreRequest.php').read_bytes(),
        STATE: (HERE/'backend/BuilderApplicationState.php').read_bytes(),
        MEDIA: media(original[MEDIA].decode()).encode(),
        PORTAL: controller(original[PORTAL].decode()).encode(),
    }
    output.mkdir(mode=0o700)
    for folder, files in [('before', original), ('after', pending)]:
        for path, data in files.items():
            dest = output/folder/Path(path).name
            dest.parent.mkdir(exist_ok=True, mode=0o700)
            dest.write_bytes(data)
            subprocess.run([php, '-l', str(dest)], check=True, stdout=subprocess.DEVNULL)
    result = {'before': BASE, 'after': {path:digest(data) for path,data in pending.items()}}
    (output/'hashes.json').write_text(json.dumps(result,indent=2))
    print("Matched all baselines and checked syntax of all originals and candidates.")


if __name__ == "__main__":
    stage(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve(), sys.argv[3])
