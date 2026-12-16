"""Check the Facebook integration in a compiled Android APK without logging SDK values."""
import re
import subprocess
from pathlib import Path


def _dump(aapt, *args):
    try:
        return subprocess.run(
            [str(aapt), 'dump', *args], capture_output=True, check=True,
            encoding='utf-8', errors='replace', timeout=90,
        ).stdout
    except (OSError, subprocess.SubprocessError):
        raise ValueError('Could not inspect Android login settings with aapt.') from None


def _application_entries(xml):
    """Read only direct children of <application>, keeping each node's attributes together."""
    parents = []
    entries = []
    attrs = None
    for line in xml.splitlines():
        element = re.match(r'^(\s*)E:\s+(\S+)', line)
        if element:
            depth = len(element[1])
            while parents and parents[-1][0] >= depth:
                parents.pop()
            attrs = None
            if [tag for _, tag in parents] == ['manifest', 'application']:
                attrs = {}
                entries.append((element[2], attrs))
            parents.append((depth, element[2]))
        elif attrs is not None:
            attr = re.match(r'\s*A:\s+android:(name|enabled|value)(?:\(0x[\da-fA-F]+\))?\s*=\s*(.+)', line)
            if attr:
                if attr[1] in attrs:
                    raise ValueError('Duplicate Android manifest attribute.')
                attrs[attr[1]] = attr[2].split(' (Raw:', 1)[0].strip()
    return entries


def _facebook_references(xml):
    entries = _application_entries(xml)

    def get(tag, name, key):
        matches = [a.get(key) for t, a in entries if t == tag and a.get('name') == f'"{name}"']
        if len(matches) != 1 or not matches[0]:
            raise ValueError('Missing or ambiguous Facebook declaration in the Android manifest.')
        return matches[0]

    for flag in (get('activity', 'com.facebook.FacebookActivity', 'enabled'),
                 get('meta-data', 'com.facebook.sdk.AutoInitEnabled', 'value')):
        if not re.fullmatch(r'\(type 0x12\)0x(?:f{8}|0*1)', flag, re.I):
            raise ValueError('Native Facebook login is disabled in the Android manifest.')

    refs = {}
    for field, name in (('app_id', 'ApplicationId'), ('client_token', 'ClientToken')):
        ref = get('meta-data', 'com.facebook.sdk.' + name, 'value')
        if not re.fullmatch(r'@0x[\da-fA-F]{8}', ref):
            raise ValueError('Invalid Android Facebook resource reference.')
        refs[field] = ref[1:].lower()
    if refs['app_id'] == refs['client_token']:
        raise ValueError('Conflicting Android Facebook resource references.')
    return refs


def verify_facebook(apk: Path, aapt: Path, expected: dict) -> bool:
    """Compare every compiled SDK string variant with the store's frozen public settings."""
    if not isinstance(expected, dict) or not all(
            isinstance(expected.get(k), str) and expected[k] for k in ('app_id', 'client_token')):
        raise ValueError('Missing public Facebook build settings.')
    refs = _facebook_references(_dump(aapt, 'xmltree', str(apk), 'AndroidManifest.xml'))
    lines = _dump(aapt, '--values', 'resources', str(apk)).splitlines()
    found = set()
    for index, line in enumerate(lines):
        resource = re.match(
            r'\s*resource\s+(0x[\da-fA-F]{8})\s+\S+:string/facebook_(app_id|client_token):', line)
        if not resource:
            continue
        field = resource[2]
        value = (re.fullmatch(r'\s*\(string(?:8|16)?\)\s+"([^"]*)"\s*', lines[index + 1])
                 if index + 1 < len(lines) else None)
        if refs[field] != resource[1].lower() or not value or value[1] != expected[field]:
            raise ValueError('The APK Facebook settings do not match this store.')
        found.add(field)
    if found != refs.keys():
        raise ValueError('The APK is missing required Facebook resources.')
    return True
