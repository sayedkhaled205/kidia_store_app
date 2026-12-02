"""Inspect or associate the already uploaded, pinned Apple build. Never upload IPA."""
import json
import os
from pathlib import Path
import re
import time

from distribute_testflight360 import (APP, BUNDLE, BUILD, VERSION, GROUP, GROUP_NAME,
                                     AppleAPI, DeliveryError, builds, exclusive_json,
                                     group_contains, only_data, preflight, require, sdk_credentials)

APPLE_BUILD = '3e436485-2327-4c88-89a5-30f01aeace65'


def configuration(environment):
    mode = environment.get('EXISTING_TESTFLIGHT_MODE', 'inspect')
    require(mode in ('inspect', 'resume'), 'existing_mode_invalid')
    require(environment.get('EXPECTED_APPLE_BUILD_ID') == APPLE_BUILD, 'existing_apple_build_pin_mismatch')
    checksum = environment.get('SIGNED_IPA_SHA256', '')
    require(isinstance(checksum, str) and re.fullmatch(r'[a-f0-9]{64}', checksum), 'existing_ipa_checksum_invalid')
    return {'mode': mode, 'app_id': APP, 'bundle_id': BUNDLE, 'build_number': BUILD, 'version': VERSION,
            'apple_build_id': APPLE_BUILD, 'group_id': GROUP, 'group_name': GROUP_NAME, 'internal_group': True,
            'ipa_sha256': checksum, 'app_review_submission': False, 'beta_review_submission': False,
            'existing_uploaded_build_only': True, 'upload_attempts': 0, 'rebuild': False}


def state_value(value):
    require(value is None or (isinstance(value, str) and len(value) <= 80
            and re.fullmatch(r'[A-Za-z0-9_ -]+', value)), 'invalid_apple_state_field')
    return value


def inspect_existing(api):
    response = builds(api); rows = only_data(response)
    require(len(rows) == 1, 'existing360_missing_or_ambiguous')
    row = rows[0]; attributes = row.get('attributes', {}); relationships = row.get('relationships', {})
    version = relationships.get('preReleaseVersion', {}).get('data', {})
    included = [item for item in response.get('included', []) if item.get('type') == 'preReleaseVersions'
                and item.get('id') == version.get('id')]
    require(row.get('type') == 'builds' and row.get('id') == APPLE_BUILD and attributes.get('version') == BUILD
            and relationships.get('app', {}).get('data') == {'type': 'apps', 'id': APP}
            and len(included) == 1 and included[0].get('attributes', {}).get('version') == VERSION
            and included[0].get('attributes', {}).get('platform') == 'IOS', 'existing_apple_build_identity_mismatch')
    detail = api.request('GET', '/builds/' + APPLE_BUILD + '/buildBetaDetail').get('data', {})
    require(detail.get('type') == 'buildBetaDetails', 'existing_beta_details_missing')
    beta = detail.get('attributes', {})
    encryption = attributes.get('usesNonExemptEncryption'); expired = attributes.get('expired')
    require(encryption is None or type(encryption) is bool, 'existing_encryption_field_invalid')
    require(expired is None or type(expired) is bool, 'existing_expiry_field_invalid')
    return {'processing_state': state_value(attributes.get('processingState')),
            'internal_build_state': state_value(beta.get('internalBuildState')),
            'external_build_state': state_value(beta.get('externalBuildState')),
            'uses_non_exempt_encryption': encryption, 'expired': expired,
            'group_association_verified': group_contains(api, APPLE_BUILD)}


def association_attempt_exists(directory, metadata):
    path = directory / 'association-attempt.json'
    require(not path.is_symlink(), 'association_marker_symlink_refused')
    if not path.exists():
        return False
    require(path.is_file() and path.stat().st_size <= 65536, 'association_marker_invalid')
    existing = json.loads(path.read_text())
    require(existing == {key: value for key, value in metadata.items() if key != 'mode'},
            'association_marker_identity_mismatch')
    return True


def finish(directory, metadata, observed, status, *, verified=False, uncertain=False, failure=None):
    result = {**metadata, **observed, 'status': status, 'verified': verified,
              'testflight_group_confirmed': verified, 'association_request_uncertain': uncertain,
              'association_failure_code': failure, 'manual_action_required': status == 'manual_action_required'}
    exclusive_json(directory / 'inspection-result.json', result)
    if verified:
        exclusive_json(directory / 'distribution-result.json', result)
    return result


def inspect_or_resume(environment, directory, api, clock=time.monotonic, sleep=time.sleep):
    metadata = configuration(environment)
    require(not directory.is_symlink(), 'inspection_directory_symlink_refused')
    directory.mkdir(parents=True, exist_ok=True)
    require(not (directory / 'inspection-result.json').exists()
            and not (directory / 'distribution-result.json').exists(), 'existing_inspection_result_no_overwrite')
    preflight(api)
    attempted = association_attempt_exists(directory, metadata)
    uncertain = attempted; failure = None; deadline = clock() + 1200
    while True:
        observed = inspect_existing(api)
        processing = observed['processing_state']; state = observed['internal_build_state']
        ready = processing == 'VALID' and observed['expired'] is False
        if ready and state == 'IN_BETA_TESTING' and observed['group_association_verified']:
            preflight(api)
            return finish(directory, metadata, observed, 'testing_verified', verified=True,
                          uncertain=uncertain, failure=failure)
        if observed['expired'] is not False or processing not in ('PROCESSING', 'VALID') \
                or state not in ('PROCESSING', 'READY_FOR_BETA_TESTING', 'IN_BETA_TESTING'):
            return finish(directory, metadata, observed, 'manual_action_required', uncertain=uncertain, failure=failure)
        if metadata['mode'] == 'inspect':
            return finish(directory, metadata, observed, 'ready_for_association' if ready and state != 'PROCESSING'
                          else 'processing', uncertain=uncertain, failure=failure)
        if clock() >= deadline:
            return finish(directory, metadata, observed, 'poll_timeout', uncertain=uncertain, failure=failure)
        if ready and state in ('READY_FOR_BETA_TESTING', 'IN_BETA_TESTING') \
                and not observed['group_association_verified'] and not attempted:
            preflight(api)
            exclusive_json(directory / 'association-attempt.json',
                           {key: value for key, value in metadata.items() if key != 'mode'})
            attempted = True
            try:
                api.request('POST', '/betaGroups/' + GROUP + '/relationships/builds',
                            body={'data': [{'type': 'builds', 'id': APPLE_BUILD}]})
            except Exception as error:
                uncertain = True
                failure = str(error) if isinstance(error, DeliveryError) \
                    and re.fullmatch(r'[a-z0-9_]{1,100}', str(error)) else 'association_result_uncertain'
        sleep(20)


def main():
    configuration(os.environ)  # Reject an unpinned invocation before resolving any credentials.
    return inspect_or_resume(os.environ, Path('build/existing-testflight360'), AppleAPI(sdk_credentials()))


if __name__ == '__main__':
    try:
        print(json.dumps(main(), sort_keys=True))
    except Exception as error:
        code = str(error) if isinstance(error, DeliveryError) else 'unexpected_' + type(error).__name__
        raise SystemExit('Existing TestFlight inspection stopped: ' + code) from None
