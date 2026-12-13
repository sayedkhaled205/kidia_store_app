"""Resolve one existing Apple build. Only the pinned internal group may be associated."""
import json
import os
from pathlib import Path
import re
import signal
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener


APP = '6811573655'
BUNDLE = 'app.mobishop.d983d98ad8afd98ad8a7d8b3d8aad988d8b1'
VERSION = '1.0.0'
BUILD = '386'
GROUP = '3c3b6b6c-7538-4e1b-a7d1-cc5e35a323f1'
GROUP_NAME = 'Kidia QA'
API_ROOT = 'https://api.appstoreconnect.apple.com/v1'
BRANCH = 'codex/kidia-386-existing-20261214'
WORKFLOW = 'kidia-testflight-existing-386'
UPLOADER_JOB = '6b1f2a8ae3969f39e3185714'
UPLOADER_SOURCE = '827a060763ac7543f666592e149af120fe8cf7b6'
NATIVE_SOURCE = '4dc4a69189e806d8b057f20f9c2077fc4f9656f1'
NATIVE_JOB = '6b1f23866796d153591a7565'
MEMBERS = '/betaGroups/' + GROUP + '/relationships/builds'
UUID = r'[a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}'
MAX_SECONDS = 180
INTEGRATION_FIELDS = ('APP_STORE_CONNECT_KEY_IDENTIFIER', 'APP_STORE_CONNECT_ISSUER_ID',
                      'APP_STORE_CONNECT_PRIVATE_KEY')


class DeliveryError(ValueError):
    """Only fixed, credential-free error codes may leave this module."""


def require(condition, code):
    if not condition:
        raise DeliveryError(code)


def exclusive_json(path, data):
    with path.open('x', encoding='utf-8') as stream:
        os.chmod(path, 0o600)
        json.dump(data, stream, sort_keys=True, indent=2)
        stream.write('\n')


def strict_json(pairs):
    obj = {}
    for key, value in pairs:
        require(key not in obj, 'ambiguous_apple_json')
        obj[key] = value
    return obj


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *_args, **_kwargs):
        raise DeliveryError('apple_redirect_refused')


def sdk_credentials():
    try:
        from codemagic.tools.app_store_connect.arguments import Types
        arguments = (Types.KeyIdentifierArgument, Types.IssuerIdArgument, Types.PrivateKeyArgument)
        resolved = [argument.from_environment_variable_default() for argument in arguments]
        require(all(value is not None and isinstance(value.value, str) and value.value for value in resolved),
                'integration_credentials_missing')
        return tuple(value.value for value in resolved)
    except Exception as error:
        raise DeliveryError('integration_key_resolution_failed_' + type(error).__name__) from None


class AppleAPI:
    """Use the installed vendor JWT implementation without HTTP/file logging."""
    def __init__(self, credentials):
        self.posted = False
        self.allowed_id = None
        try:
            from codemagic.apple.app_store_connect import AppStoreConnectApiClient
            self.client = AppStoreConnectApiClient(
                *credentials, log_requests=False, unauthorized_request_retries=0,
                server_error_retries=0, enable_jwt_cache=False)
            self.opener = build_opener(NoRedirect())
        except Exception as error:
            raise DeliveryError('sdk_client_init_failed_' + type(error).__name__) from None

    def request(self, method, path, parameters=None, body=None):
        require(method in ('GET', 'POST') and path.startswith('/')
                and '?' not in path and '#' not in path, 'invalid_api_request')
        if method == 'POST':
            require(not self.posted and path == MEMBERS and parameters is None and self.allowed_id
                    and re.fullmatch(UUID, self.allowed_id)
                    and body == {'data': [{'type': 'builds', 'id': self.allowed_id}]},
                    'write_endpoint_refused')
            self.posted = True
        else:
            require(body is None and (path in ('/apps/' + APP, '/betaGroups/' + GROUP, '/builds', MEMBERS)
                    or re.fullmatch('/builds/' + UUID + '/buildBetaDetail', path)), 'read_endpoint_refused')
        suffix = '?' + urlencode(parameters) if parameters else ''
        try:
            headers = self.client.generate_auth_headers()
        except Exception as error:
            raise DeliveryError('sdk_auth_headers_failed_' + type(error).__name__) from None
        headers['Accept'] = 'application/json'
        data = None if body is None else json.dumps(body).encode()
        if data is not None:
            headers['Content-Type'] = 'application/json'
        request = Request(API_ROOT + path + suffix, data=data, headers=headers, method=method)
        try:
            with self.opener.open(request, timeout=12) as response:
                raw = response.read(2 * 1024 * 1024 + 1)
            require(len(raw) <= 2 * 1024 * 1024, 'apple_response_too_large')
            return json.loads(raw, object_pairs_hook=strict_json) if raw else {}
        except HTTPError as error:
            raise DeliveryError('apple_http_' + str(error.code)) from None
        except URLError:
            raise DeliveryError('apple_transport_error') from None


def only_data(response):
    data = response.get('data')
    total = response.get('meta', {}).get('paging', {}).get('total')
    require(isinstance(data, list) and response.get('links', {}).get('next') is None
            and (total is None or (type(total) is int and total == len(data))),
            'unexpected_paginated_result')
    return data


def preflight(api):
    app = api.request('GET', '/apps/' + APP).get('data', {})
    require(app.get('type') == 'apps' and app.get('id') == APP
            and app.get('attributes', {}).get('bundleId') == BUNDLE, 'apple_app_mismatch')
    group = api.request('GET', '/betaGroups/' + GROUP, {'include': 'app'}).get('data', {})
    require(group.get('type') == 'betaGroups' and group.get('id') == GROUP
            and group.get('attributes', {}).get('name') == GROUP_NAME
            and group.get('attributes', {}).get('isInternalGroup') is True
            and group.get('relationships', {}).get('app', {}).get('data')
            == {'type': 'apps', 'id': APP}, 'apple_group_mismatch')


def builds(api):
    return api.request('GET', '/builds', {
        'filter[app]': APP, 'filter[version]': BUILD,
        'include': 'app,preReleaseVersion', 'limit': '200'})


def exact_build(response):
    rows = only_data(response)
    require(len(rows) <= 1, 'ambiguous_build386')
    if not rows:
        return None
    row = rows[0]
    attributes = row.get('attributes', {})
    relationships = row.get('relationships', {})
    prerelease = relationships.get('preReleaseVersion', {}).get('data', {})
    included = [item for item in response.get('included', [])
                if item.get('type') == 'preReleaseVersions' and item.get('id') == prerelease.get('id')]
    require(row.get('type') == 'builds' and re.fullmatch(UUID, row.get('id', ''))
            and attributes.get('version') == BUILD
            and relationships.get('app', {}).get('data') == {'type': 'apps', 'id': APP}
            and prerelease.get('type') == 'preReleaseVersions' and prerelease.get('id')
            and len(included) == 1
            and included[0].get('attributes', {}).get('version') == VERSION
            and included[0].get('attributes', {}).get('platform') == 'IOS', 'apple_build_identity_mismatch')
    require(attributes.get('expired') is False, 'apple_build_expired')
    state = attributes.get('processingState')
    require(state in ('PROCESSING', 'VALID'), 'apple_build_processing_failed')
    return row


def group_contains(api, build_id):
    path = '/betaGroups/' + GROUP + '/relationships/builds'
    parameters = {'limit': '200'}
    seen = set()
    for _ in range(5):
        response = api.request('GET', path, parameters)
        rows = response.get('data')
        require(isinstance(rows, list) and all(isinstance(r, dict) and r.get('type') == 'builds'
                and re.fullmatch(UUID, r.get('id', '')) for r in rows), 'invalid_group_membership')
        if any(r['id'].lower() == build_id.lower() for r in rows):
            return True
        next_url = response.get('links', {}).get('next')
        for row in rows:
            identity = row['id'].lower()
            require(identity not in seen, 'ambiguous_group_membership')
            seen.add(identity)
        if next_url is None:
            total = response.get('meta', {}).get('paging', {}).get('total')
            require(total is None or (type(total) is int and total == len(seen)), 'incomplete_group_membership')
            return False
        parsed = urlsplit(next_url)
        require(parsed.scheme == 'https' and parsed.netloc == 'api.appstoreconnect.apple.com'
                and parsed.path == '/v1' + path and not parsed.fragment,
                'unexpected_group_pagination')
        from urllib.parse import parse_qsl
        pairs = parse_qsl(parsed.query, strict_parsing=True)
        parameters = dict(pairs)
        require(len(parameters) == len(pairs) and set(parameters) <= {'cursor', 'limit'}
                and parameters.get('cursor'), 'unexpected_group_pagination')
    raise DeliveryError('group_membership_page_limit')


def beta_state(api, build_id):
    row = api.request('GET', '/builds/' + build_id + '/buildBetaDetail').get('data', {})
    require(row.get('type') == 'buildBetaDetails', 'missing_build_beta_details')
    state = row.get('attributes', {}).get('internalBuildState')
    require(isinstance(state, str) and re.fullmatch('[A-Z_]{1,64}', state), 'invalid_beta_state')
    return state



def observe(api, result):
    preflight(api)
    row = exact_build(builds(api))
    require(row is not None, 'apple_build386_missing')
    require(result['apple_build_id'] in (None, row['id']), 'apple_build_changed')
    attrs = row['attributes']
    value = attrs.get('usesNonExemptEncryption')
    result.update(apple_build_id=row['id'], processing_state=attrs['processingState'],
                  expired=False, uses_non_exempt_encryption=value if type(value) is bool else None,
                  internal_build_state=None, group_association_verified=False)
    if attrs['processingState'] != 'VALID':
        return 'waiting'
    state = beta_state(api, row['id'])
    result['internal_build_state'] = state
    member = group_contains(api, row['id'])
    result['group_association_verified'] = member
    require(value is False, 'apple_encryption_declaration_mismatch')
    require(state in ('PROCESSING', 'READY_FOR_BETA_TESTING', 'IN_BETA_TESTING'),
            'apple_beta_state_requires_manual_action')
    if member and state == 'IN_BETA_TESTING':
        return 'verified'
    if state == 'PROCESSING' or member:
        return 'waiting'
    return 'eligible'


def reconcile(api, result, marker, clock=time.monotonic, sleep=time.sleep):
    deadline = clock() + MAX_SECONDS
    while clock() < deadline:
        outcome = observe(api, result)
        if (outcome == 'eligible' and result['mode'] == 'associate'
                and not result['association_attempted']):
            # Re-read the exact app, group, unique UUID, encryption, beta state and membership.
            outcome = observe(api, result)
            if outcome == 'eligible':
                require(clock() < deadline - 15, 'lookup_deadline_before_association')
                build_id = result['apple_build_id']
                exclusive_json(marker, dict(apple_build_id=build_id, group_id=GROUP))
                result['association_attempted'] = True
                result['association_request_uncertain'] = True
                api.allowed_id = build_id
                try:
                    api.request('POST', MEMBERS, body={'data': [{'type': 'builds', 'id': build_id}]})
                    result['association_request_uncertain'] = False
                except Exception:
                    # A timed out write may have reached Apple. Never repeat it.
                    pass
                finally:
                    api.allowed_id = None
                continue
        if outcome == 'verified':
            require(clock() < deadline, 'lookup_deadline')
            result['verified'] = True
            return
        if result['mode'] == 'inspect':
            return
        sleep(max(0, min(12, deadline - clock())))
    raise DeliveryError('lookup_deadline')


def lookup(environment, directory, api_factory=None, clock=time.monotonic, sleep=time.sleep):
    mode = environment.get('KIDIA_386_MODE', 'inspect')
    source = environment.get('KIDIA_LOOKUP_HEAD', '')
    result = dict(mode=mode if mode in ('associate', 'inspect') else None,
                  source=source if re.fullmatch('[0-9a-f]{40}', source) else None,
                  app_id=APP, bundle_id=BUNDLE, build_number=BUILD, version=VERSION,
                  group_id=GROUP, group_name=GROUP_NAME, internal_group=True,
                  prior_upload_build_id=UPLOADER_JOB, prior_upload_source=UPLOADER_SOURCE,
                  native_source=NATIVE_SOURCE, native_provider_id=NATIVE_JOB,
                  apple_build_id=None, expired=None, processing_state=None, internal_build_state=None,
                  uses_non_exempt_encryption=None, group_association_verified=False,
                  association_attempted=False, association_request_uncertain=False, verified=False,
                  ipa_upload_attempts=0, encryption_writes=0, app_review_submission=False,
                  beta_review_submission=False, rebuild=False, failure_code=None)
    final = directory / 'lookup-result.json'
    marker = directory / 'association-attempt.json'
    directory.mkdir(mode=0o700, parents=True, exist_ok=False)
    try:
        require(result['mode'] is not None, 'invalid_lookup_mode')
        require(result['source'] is not None and source != UPLOADER_SOURCE
                and environment.get('CM_BRANCH') == BRANCH, 'unexpected_lookup_source')
        api = api_factory() if api_factory is not None else AppleAPI(sdk_credentials())
        reconcile(api, result, marker, clock, sleep)
    except Exception as exc:
        code = str(exc) if isinstance(exc, DeliveryError) else 'unexpected_lookup_error'
        result['failure_code'] = code if re.fullmatch('[a-zA-Z0-9_]{1,100}', code) else 'lookup_error'
        result['verified'] = False
    exclusive_json(final, result)
    return result


def timed_out(_signum, _frame):
    raise DeliveryError('lookup_deadline')


if __name__ == '__main__':
    if len(sys.argv) != 1:
        raise SystemExit('unexpected_lookup_arguments')
    signal.signal(signal.SIGALRM, timed_out)
    signal.alarm(MAX_SECONDS)
    try:
        receipt = lookup(os.environ, Path('build/lookup386'))
    except Exception:
        raise SystemExit('lookup_receipt_error') from None
    finally:
        signal.alarm(0)
    print(json.dumps(receipt, sort_keys=True))
    if receipt['failure_code'] or (receipt['mode'] == 'associate' and not receipt['verified']):
        raise SystemExit('lookup_incomplete')
