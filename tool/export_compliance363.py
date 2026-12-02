"""Prepare one exact, explicitly approved declaration for an existing build only."""
import json
import os
from pathlib import Path
import re
import time
from urllib.error import HTTPError, URLError
from urllib.request import Request

import resume_testflight363 as existing
from distribute_testflight363 import API_ROOT, AppleAPI, DeliveryError, exclusive_json, preflight, require, sdk_credentials

APPROVAL = 'APPROVE_EXISTING_363_NON_EXEMPT_ENCRYPTION_FALSE'
IPA_SHA256 = 'fa4dd9a73d3141c62a9c80b2284eac0bd253e024e463415f39b14a21d86dad08'
PAYLOAD = {'data': {'type': 'builds', 'id': existing.APPLE_BUILD,
                    'attributes': {'usesNonExemptEncryption': False}}}


def configuration(environment):
    metadata = existing.configuration({**environment, 'EXISTING_TESTFLIGHT_MODE': 'inspect'})
    require(metadata['ipa_sha256'] == IPA_SHA256, 'declaration_ipa_pin_mismatch')
    mode = environment.get('EXPORT_COMPLIANCE_MODE', 'inspect')
    require(mode in ('inspect', 'declare'), 'declaration_mode_invalid')
    approved = environment.get('APPLE363_ENCRYPTION_APPROVAL') == APPROVAL
    require(mode != 'declare' or approved, 'explicit_declaration_approval_required')
    return {**metadata, 'compliance_mode': mode, 'approval_sentinel_verified': approved}


class DeclarationAPI(AppleAPI):
    def declare_false(self, approval):
        require(approval == APPROVAL, 'explicit_declaration_approval_required')
        try:
            headers = self.client.generate_auth_headers()
        except Exception as error:
            raise DeliveryError('declaration_auth_headers_failed_' + type(error).__name__) from None
        headers.update({'Accept': 'application/json', 'Content-Type': 'application/json'})
        request = Request(API_ROOT + '/builds/' + existing.APPLE_BUILD,
                          data=json.dumps(PAYLOAD).encode(), headers=headers, method='PATCH')
        try:
            with self.opener.open(request, timeout=30) as response:
                raw = response.read(1048577)
            require(len(raw) <= 1048576, 'declaration_response_oversize_uncertain')
        except HTTPError as error:
            raise DeliveryError('declaration_http_' + str(error.code)) from None
        except URLError:
            raise DeliveryError('declaration_transport_uncertain') from None


def marker_metadata(metadata):
    return {key: metadata[key] for key in ('app_id', 'bundle_id', 'build_number', 'version',
                                          'apple_build_id', 'ipa_sha256')} | {
        'approved_change': {'usesNonExemptEncryption': False}, 'approval_sentinel_verified': True,
        'state': 'declaration_attempted_no_retry'}


def attempted_before(directory, metadata):
    path = directory / 'declaration-attempt.json'
    require(not path.is_symlink(), 'declaration_marker_symlink_refused')
    if not path.exists():
        return False
    require(path.is_file() and path.stat().st_size <= 65536, 'declaration_marker_invalid')
    require(json.loads(path.read_text()) == marker_metadata(metadata), 'declaration_marker_identity_mismatch')
    return True


def run(environment, directory, api, clock=time.monotonic, sleep=time.sleep):
    metadata = configuration(environment)
    require(not directory.is_symlink(), 'declaration_directory_symlink_refused')
    directory.mkdir(parents=True, exist_ok=True)
    require(not (directory / 'declaration-result.json').exists(), 'declaration_result_no_overwrite')
    preflight(api)
    attempted = attempted_before(directory, metadata); uncertain = attempted; failure = None
    observed = existing.inspect_existing(api)

    def finish(status, qa=None):
        current = {**observed, **({key: qa[key] for key in observed if key in qa} if qa else {})}
        result = {**metadata, **current, 'status': status, 'declaration_patch_attempted': attempted,
                  'declaration_patch_uncertain': uncertain, 'declaration_failure_code': failure,
                  'association_request_uncertain': bool(qa and qa.get('association_request_uncertain')),
                  'association_failure_code': qa.get('association_failure_code') if qa else None,
                  'verified': bool(qa and qa['verified']), 'testflight_group_confirmed': bool(qa and qa['verified'])}
        exclusive_json(directory / 'declaration-result.json', result)
        return result

    if metadata['compliance_mode'] == 'inspect':
        qa = None
        if observed['uses_non_exempt_encryption'] is False and observed['processing_state'] == 'VALID' \
                and observed['internal_build_state'] == 'IN_BETA_TESTING' and observed['group_association_verified']:
            qa = existing.inspect_or_resume({**environment, 'EXISTING_TESTFLIGHT_MODE': 'inspect'},
                                             directory / 'qa', api, clock=clock, sleep=sleep)
        return finish('testing_verified' if qa and qa['verified'] else 'inspection_only', qa)

    eligible = observed['processing_state'] == 'VALID' and observed['expired'] is False \
        and observed['internal_build_state'] == 'MISSING_EXPORT_COMPLIANCE' \
        and observed['uses_non_exempt_encryption'] is None
    if not attempted and eligible:
        # This private marker precedes the only PATCH. An uncertain result permits GET reconciliation only.
        exclusive_json(directory / 'declaration-attempt.json', marker_metadata(metadata))
        attempted = True
        try:
            api.declare_false(APPROVAL)
        except Exception as error:
            failure = str(error) if isinstance(error, DeliveryError) \
                and re.fullmatch(r'[a-z0-9_]{1,100}', str(error)) else 'declaration_result_uncertain'
            uncertain = re.fullmatch(r'declaration_http_4[0-9]{2}', failure) is None
    elif not attempted and observed['uses_non_exempt_encryption'] is not False:
        return finish('manual_action_required')

    deadline = clock() + 1200
    while True:
        observed = existing.inspect_existing(api)
        if observed['uses_non_exempt_encryption'] is True or observed['expired'] is not False:
            return finish('manual_action_required')
        if observed['uses_non_exempt_encryption'] is False and observed['processing_state'] == 'VALID' \
                and observed['internal_build_state'] in ('READY_FOR_BETA_TESTING', 'IN_BETA_TESTING'):
            qa = existing.inspect_or_resume({**environment, 'EXISTING_TESTFLIGHT_MODE': 'resume'},
                                             directory / 'qa', api, clock=clock, sleep=sleep)
            return finish('testing_verified' if qa['verified'] else qa['status'], qa)
        if observed['uses_non_exempt_encryption'] is None and failure \
                and re.fullmatch(r'declaration_http_4[0-9]{2}', failure):
            return finish('manual_action_required')
        if observed['processing_state'] not in ('VALID', 'PROCESSING') \
                or observed['internal_build_state'] not in ('MISSING_EXPORT_COMPLIANCE', 'PROCESSING',
                                                          'READY_FOR_BETA_TESTING', 'IN_BETA_TESTING'):
            return finish('manual_action_required')
        if clock() >= deadline:
            return finish('declaration_readback_timeout')
        sleep(20)


def main():
    configuration(os.environ)  # An unapproved declaration stops before credential resolution or any Apple request.
    return run(os.environ, Path('build/export-compliance363'), DeclarationAPI(sdk_credentials()))


if __name__ == '__main__':
    try:
        print(json.dumps(main(), sort_keys=True))
    except Exception as error:
        code = str(error) if isinstance(error, DeliveryError) else 'unexpected_' + type(error).__name__
        raise SystemExit('Existing build declaration stopped: ' + code) from None
