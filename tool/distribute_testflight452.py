"""Upload one verified existing IPA, then verify its exact internal QA delivery.

No native build, review submission, compliance declaration, or tester changes.
Credentials stay in the existing runner integration and vendor authentication.
"""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener
import zipfile


APP = '6811573655'
BUNDLE = 'app.mobishop.d983d98ad8afd98ad8a7d8b3d8aad988d8b1'
VERSION = '1.0.0'
BUILD = '452'
GROUP = '3c3b6b6c-7538-4e1b-a7d1-cc5e35a323f1'
GROUP_NAME = 'Kidia QA'
API_ROOT = 'https://api.appstoreconnect.apple.com/v1'
PUBLISH_COMMAND = ('app-store-connect', 'publish', '--path',
                   'build/verified-testflight/app.ipa', '--altool-retries', '1',
                   '--disable-jwt-cache', '--silent')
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


def prepared_identity(environment, ipa):
    require(environment.get('IOS_BUNDLE_ID') == BUNDLE
            and environment.get('BUILD_VERSION_CODE') == BUILD
            and environment.get('BUILD_VERSION_NAME') == VERSION,
            'requested_identity_mismatch')
    checksum = environment.get('SIGNED_IPA_SHA256', '')
    require(re.fullmatch('[a-f0-9]{64}', checksum), 'invalid_ipa_checksum')
    require(ipa.is_file() and not ipa.is_symlink(), 'prepared_ipa_missing')
    digest = hashlib.sha256()
    with ipa.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(chunk)
    require(digest.hexdigest() == checksum, 'prepared_ipa_checksum_mismatch')
    with zipfile.ZipFile(ipa) as archive:
        names = [name for name in archive.namelist()
                 if re.fullmatch(r'Payload/[^/]+\.app/Info\.plist', name)]
        require(len(names) == 1 and archive.getinfo(names[0]).file_size < 1024 * 1024,
                'prepared_ipa_identity_invalid')
        info = plistlib.loads(archive.read(names[0]))
    require(info.get('CFBundleIdentifier') == BUNDLE
            and str(info.get('CFBundleVersion')) == BUILD
            and info.get('CFBundleShortVersionString') == VERSION,
            'prepared_ipa_identity_mismatch')
    require(info.get('ITSAppUsesNonExemptEncryption') is False,
            'prepared_ipa_encryption_declaration_mismatch')
    return checksum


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
            require(path == '/betaGroups/' + GROUP + '/relationships/builds',
                    'write_endpoint_refused')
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
            with self.opener.open(request, timeout=30) as response:
                raw = response.read(2 * 1024 * 1024 + 1)
            require(len(raw) <= 2 * 1024 * 1024, 'apple_response_too_large')
            return json.loads(raw) if raw else {}
        except HTTPError as error:
            raise DeliveryError('apple_http_' + str(error.code)) from None
        except URLError:
            raise DeliveryError('apple_transport_error') from None


def only_data(response):
    data = response.get('data')
    require(isinstance(data, list) and not response.get('links', {}).get('next'),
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
    require(len(rows) <= 1, 'ambiguous_build452')
    if not rows:
        return None
    row = rows[0]
    attributes = row.get('attributes', {})
    relationships = row.get('relationships', {})
    prerelease = relationships.get('preReleaseVersion', {}).get('data', {})
    included = [item for item in response.get('included', [])
                if item.get('type') == 'preReleaseVersions' and item.get('id') == prerelease.get('id')]
    require(row.get('type') == 'builds' and re.fullmatch(r'[A-Za-z0-9-]+', row.get('id', ''))
            and attributes.get('version') == BUILD
            and relationships.get('app', {}).get('data') == {'type': 'apps', 'id': APP}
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
    for _ in range(5):
        response = api.request('GET', path, parameters)
        rows = response.get('data')
        require(isinstance(rows, list), 'invalid_group_membership')
        if {'type': 'builds', 'id': build_id} in rows:
            return True
        next_url = response.get('links', {}).get('next')
        if not next_url:
            return False
        parsed = urlsplit(next_url)
        require(parsed.scheme == 'https' and parsed.netloc == 'api.appstoreconnect.apple.com'
                and parsed.path == '/v1' + path and not parsed.fragment,
                'unexpected_group_pagination')
        from urllib.parse import parse_qsl
        parameters = dict(parse_qsl(parsed.query, strict_parsing=True))
    raise DeliveryError('group_membership_page_limit')


def beta_state(api, build_id):
    row = api.request('GET', '/builds/' + build_id + '/buildBetaDetail').get('data', {})
    require(row.get('type') == 'buildBetaDetails', 'missing_build_beta_details')
    state = row.get('attributes', {}).get('internalBuildState')
    require(state in ('PROCESSING', 'READY_FOR_BETA_TESTING', 'IN_BETA_TESTING'),
            'apple_beta_state_requires_manual_action')
    return state


def cli_publish(credentials):
    # Do not let inherited CLI option variables enable extra publishing actions.
    environment = {key: value for key, value in os.environ.items()
                   if not key.startswith('APP_STORE_CONNECT_') or key in INTEGRATION_FIELDS}
    environment.update(zip(INTEGRATION_FIELDS, credentials))
    try:
        result = subprocess.run(PUBLISH_COMMAND, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                timeout=900, check=False, env=environment)
    except (OSError, subprocess.TimeoutExpired):
        raise DeliveryError('upload_attempt_uncertain_inspect_only') from None
    require(result.returncode == 0, 'upload_attempt_failed_inspect_only')


def deliver(environment, directory, api, publisher,
            clock=time.monotonic, sleep=time.sleep):
    checksum = prepared_identity(environment, directory / 'app.ipa')
    require(not any(directory.glob('distribution-*.json')), 'previous_attempt_inspect_only')
    preflight(api)
    require(not only_data(builds(api)), 'build452_already_exists_inspect_only')
    metadata = {'app_id': APP, 'bundle_id': BUNDLE, 'build_number': BUILD,
                'version': VERSION, 'group_id': GROUP, 'group_name': GROUP_NAME,
                'internal_group': True, 'ipa_sha256': checksum,
                'ipa_uses_non_exempt_encryption': False,
                'app_review_submission': False, 'beta_review_submission': False}
    exclusive_json(directory / 'distribution-attempt.json', metadata)
    stage = 'upload'
    build_id = None
    associated_once = False
    association_uncertain = False
    try:
        print("Starting single verified upload to TestFlight", flush=True)
        publisher()
        print("Transport accepted, waiting for Apple processing", flush=True)
        stage = 'processing'
        deadline = clock() + 1200
        while clock() < deadline:
            row = exact_build(builds(api))
            if row:
                require(build_id is None or build_id == row['id'], 'apple_build_changed')
                if build_id is None: print('Apple build 452 found', row['id'], flush=True)
                build_id = row['id']
                if row['attributes']['processingState'] == 'VALID':
                    require(row['attributes'].get('usesNonExemptEncryption') is False,
                            'apple_encryption_declaration_mismatch')
                    state = beta_state(api, build_id)
                    present = group_contains(api, build_id)
                    if not present and not associated_once and state != 'PROCESSING':
                        preflight(api)
                        exclusive_json(directory / 'distribution-association.json',
                                       {**metadata, 'apple_build_id': build_id})
                        print('Associating verified build with Kidia QA', flush=True)
                        associated_once = True
                        stage = 'association'
                        try:
                            api.request('POST', '/betaGroups/' + GROUP + '/relationships/builds',
                                        body={'data': [{'type': 'builds', 'id': build_id}]})
                        except DeliveryError:
                            association_uncertain = True
                    if present and state == 'IN_BETA_TESTING':
                        preflight(api)
                        final = {**metadata, 'apple_build_id': build_id, 'verified': True,
                                 'processing_state': 'VALID', 'internal_build_state': state,
                                 'group_association_verified': True,
                                 'uses_non_exempt_encryption': row['attributes']['usesNonExemptEncryption'],
                                 'association_request_uncertain': association_uncertain}
                        exclusive_json(directory / 'distribution-result.json', final)
                        return final
            sleep(20)
        raise DeliveryError('apple_processing_or_group_timeout_inspect_only')
    except Exception as error:
        code = str(error) if isinstance(error, DeliveryError) else 'unexpected_' + type(error).__name__
        exclusive_json(directory / 'distribution-failure.json', {
            **metadata, 'verified': False, 'stage': stage, 'apple_build_id': build_id,
            'failure_code': code, 'no_automatic_reupload': True})
        raise DeliveryError(code) from None


def main(arguments=(), directory=Path('build/verified-testflight')):
    require(tuple(arguments) in ((), ('--verify-only',)), 'invalid_delivery_arguments')
    if arguments:
        ipa = directory / 'app.ipa'
        checksum = prepared_identity(os.environ, ipa)
        return {'app_id': APP, 'bundle_id': BUNDLE, 'build_number': BUILD,
                'version': VERSION, 'ipa_sha256': checksum, 'ipa_bytes': ipa.stat().st_size,
                'ipa_uses_non_exempt_encryption': False, 'artifact_identity_verified': True,
                'verify_only': True, 'upload_attempted': False}
    credentials = sdk_credentials()
    return deliver(os.environ, directory, AppleAPI(credentials),
                   publisher=lambda: cli_publish(credentials))


if __name__ == '__main__':
    try:
        result = main(sys.argv[1:])
        print(json.dumps(result, sort_keys=True))
    except Exception as error:
        code = str(error) if isinstance(error, DeliveryError) else 'unexpected_' + type(error).__name__
        raise SystemExit('TestFlight delivery stopped: ' + code) from None
