"""Pure delivery gates: no SDK credentials, network, publisher, or Apple writes."""
from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
from types import ModuleType
import unittest
from unittest.mock import patch
import zipfile

import distribute_testflight360 as delivery


APPLE_BUILD = 'a87c724d-274a-4033-b4ba-f68f84ec0360'


class FakeAPI:
    def __init__(self):
        self.calls = []
        self.existing = False
        self.uploaded = False
        self.member = False
        self.group_name = delivery.GROUP_NAME
        self.internal = True
        self.group_app = delivery.APP
        self.bundle = delivery.BUNDLE
        self.processing = 'VALID'
        self.beta = 'READY_FOR_BETA_TESTING'
        self.expired = False
        self.version = delivery.VERSION
        self.platform = 'IOS'
        self.post_uncertain = False
        self.post_no_effect = False
        self.discover_after = 0
        self.list_reads = 0

    def request(self, method, path, parameters=None, body=None):
        self.calls.append((method, path, parameters, body))
        if path == '/apps/' + delivery.APP:
            return {'data': {'type': 'apps', 'id': delivery.APP,
                             'attributes': {'bundleId': self.bundle}}}
        if path == '/betaGroups/' + delivery.GROUP:
            return {'data': {'type': 'betaGroups', 'id': delivery.GROUP,
                             'attributes': {'name': self.group_name, 'isInternalGroup': self.internal},
                             'relationships': {'app': {'data': {'type': 'apps', 'id': self.group_app}}}}}
        if path == '/builds':
            self.list_reads += 1
            present = self.existing or (self.uploaded and self.list_reads > self.discover_after)
            return {'data': [{'type': 'builds', 'id': APPLE_BUILD,
                             'attributes': {'version': delivery.BUILD, 'expired': self.expired,
                                            'processingState': self.processing},
                             'relationships': {'app': {'data': {'type': 'apps', 'id': delivery.APP}},
                                               'preReleaseVersion': {'data': {'type': 'preReleaseVersions',
                                                                             'id': 'version360'}}}}] if present else [],
                    'included': [{'type': 'preReleaseVersions', 'id': 'version360',
                                  'attributes': {'version': self.version, 'platform': self.platform}}]}
        if path == '/builds/' + APPLE_BUILD + '/buildBetaDetail':
            return {'data': {'type': 'buildBetaDetails', 'id': 'detail360',
                             'attributes': {'internalBuildState': 'IN_BETA_TESTING' if self.member else self.beta}}}
        if path == '/betaGroups/' + delivery.GROUP + '/relationships/builds':
            if method == 'POST':
                assert body == {'data': [{'type': 'builds', 'id': APPLE_BUILD}]}
                if not self.post_no_effect:
                    self.member = True
                if self.post_uncertain:
                    raise delivery.DeliveryError('apple_transport_error')
                return {}
            return {'data': [{'type': 'builds', 'id': APPLE_BUILD}] if self.member else []}
        raise AssertionError('Unexpected endpoint')


class DeliveryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.directory = Path(self.temporary.name)
        self.ipa = self.directory / 'app.ipa'
        with zipfile.ZipFile(self.ipa, 'w') as archive:
            archive.writestr('Payload/Kidia.app/Info.plist', plistlib.dumps({
                'CFBundleIdentifier': delivery.BUNDLE, 'CFBundleVersion': delivery.BUILD,
                'CFBundleShortVersionString': delivery.VERSION}))
        self.environment = {'IOS_BUNDLE_ID': delivery.BUNDLE, 'BUILD_VERSION_CODE': delivery.BUILD,
                            'BUILD_VERSION_NAME': delivery.VERSION,
                            'SIGNED_IPA_SHA256': hashlib.sha256(self.ipa.read_bytes()).hexdigest()}
        self.api = FakeAPI()
        self.now = 0
        self.uploads = 0

    def tearDown(self):
        self.temporary.cleanup()

    def publish(self):
        self.uploads += 1
        self.api.uploaded = True

    def sleep(self, seconds):
        self.now += seconds

    def run_delivery(self, publisher=None):
        return delivery.deliver(self.environment, self.directory, self.api,
                                publisher or self.publish, lambda: self.now, self.sleep)

    def post_count(self):
        return sum(call[0] == 'POST' for call in self.api.calls)

    def test_exact_internal_delivery_one_upload_and_one_association(self):
        result = self.run_delivery()
        self.assertTrue(result['verified'])
        self.assertEqual(result['apple_build_id'], APPLE_BUILD)
        self.assertEqual(result['internal_build_state'], 'IN_BETA_TESTING')
        self.assertEqual((self.uploads, self.post_count()), (1, 1))
        self.assertFalse(result['app_review_submission'])
        self.assertFalse(result['beta_review_submission'])

    def test_existing360_refuses_upload_even_when_expired(self):
        self.api.existing = True
        self.api.expired = True
        with self.assertRaisesRegex(delivery.DeliveryError, 'build360_already_exists_inspect_only'):
            self.run_delivery()
        self.assertEqual((self.uploads, self.post_count()), (0, 0))
        self.assertFalse((self.directory / 'distribution-attempt.json').exists())

    def test_wrong_group_name_internal_app_or_bundle_refuses_before_upload(self):
        for field, value in [('group_name', 'KidiaQA'), ('internal', False),
                             ('group_app', 'anotherapp'), ('bundle', 'wrong.bundle')]:
            with self.subTest(field=field):
                api = deepcopy(self.api)
                setattr(api, field, value)
                with self.assertRaises(delivery.DeliveryError):
                    delivery.deliver(self.environment, self.directory, api, self.publish)
        self.assertEqual(self.uploads, 0)

    def test_prepared_checksum_mismatch_refuses_api_and_upload(self):
        self.environment['SIGNED_IPA_SHA256'] = '0' * 64
        with self.assertRaisesRegex(delivery.DeliveryError, 'checksum_mismatch'):
            self.run_delivery()
        self.assertEqual(self.api.calls, [])
        self.assertEqual(self.uploads, 0)

    def test_wrong_build_environment_refuses_api(self):
        self.environment['BUILD_VERSION_CODE'] = '359'
        with self.assertRaisesRegex(delivery.DeliveryError, 'requested_identity_mismatch'):
            self.run_delivery()
        self.assertEqual(self.api.calls, [])

    def test_missing_then_discovered_build_is_get_polled(self):
        self.api.discover_after = 3
        self.run_delivery()
        self.assertGreaterEqual(self.now, 40)
        self.assertEqual((self.uploads, self.post_count()), (1, 1))

    def test_upload_failure_is_not_retried_and_second_run_refuses(self):
        def uncertain():
            self.uploads += 1
            raise delivery.DeliveryError('upload_attempt_uncertain_inspect_only')
        with self.assertRaisesRegex(delivery.DeliveryError, 'uncertain_inspect_only'):
            self.run_delivery(uncertain)
        with self.assertRaisesRegex(delivery.DeliveryError, 'previous_attempt_inspect_only'):
            self.run_delivery()
        self.assertEqual((self.uploads, self.post_count()), (1, 0))

    def test_ambiguous_association_is_reconciled_by_get_not_reposted(self):
        self.api.post_uncertain = True
        result = self.run_delivery()
        self.assertTrue(result['association_request_uncertain'])
        self.assertEqual((self.uploads, self.post_count()), (1, 1))

    def test_beta_processing_is_get_polled_before_only_association(self):
        original = self.api.request
        def request(method, path, parameters=None, body=None):
            if method == 'POST':
                self.assertGreaterEqual(self.now, 40)
            result = original(method, path, parameters, body)
            if path.endswith('/buildBetaDetail') and self.now < 40:
                result['data']['attributes']['internalBuildState'] = 'PROCESSING'
            return result
        self.api.request = request
        self.run_delivery()
        self.assertEqual((self.uploads, self.post_count()), (1, 1))

    def test_association_not_effective_times_out_without_repost(self):
        self.api.post_uncertain = True
        self.api.post_no_effect = True
        with self.assertRaisesRegex(delivery.DeliveryError, 'timeout_inspect_only'):
            self.run_delivery()
        self.assertEqual((self.uploads, self.post_count()), (1, 1))
        self.assertEqual(self.now, 1200)

    def test_valid_without_beta_testing_never_claims_success(self):
        original = self.api.request
        def request(method, path, parameters=None, body=None):
            result = original(method, path, parameters, body)
            if path.endswith('/buildBetaDetail'):
                result['data']['attributes']['internalBuildState'] = 'READY_FOR_BETA_TESTING'
            return result
        self.api.request = request
        with self.assertRaisesRegex(delivery.DeliveryError, 'timeout_inspect_only'):
            self.run_delivery()
        self.assertFalse((self.directory / 'distribution-result.json').exists())
        self.assertEqual(self.post_count(), 1)

    def test_compliance_required_fails_without_changing_declaration(self):
        self.api.beta = 'MISSING_EXPORT_COMPLIANCE'
        with self.assertRaisesRegex(delivery.DeliveryError, 'requires_manual_action'):
            self.run_delivery()
        self.assertEqual((self.uploads, self.post_count()), (1, 0))

    def test_invalid_or_wrong_identity_build_refuses_association(self):
        for field, value in [('processing', 'INVALID'), ('expired', True),
                             ('version', '2.0.0'), ('platform', 'MAC_OS')]:
            with self.subTest(field=field):
                for marker in self.directory.glob('distribution-*.json'):
                    marker.unlink()
                self.api = FakeAPI()
                setattr(self.api, field, value)
                with self.assertRaises(delivery.DeliveryError):
                    self.run_delivery()
                self.assertEqual(self.post_count(), 0)

    def test_unexpected_errors_are_sanitized_in_receipts(self):
        def failure():
            raise RuntimeError('secret https://private-upload.example/token')
        with self.assertRaisesRegex(delivery.DeliveryError, 'unexpected_RuntimeError'):
            self.run_delivery(failure)
        receipt = (self.directory / 'distribution-failure.json').read_text()
        self.assertNotIn('secret', receipt)
        self.assertNotIn('https:', receipt)

    def test_group_pagination_refuses_foreign_host(self):
        self.api.request = lambda *_args, **_kwargs: {
            'data': [], 'links': {'next': 'https://attacker.example/steal'}}
        with self.assertRaisesRegex(delivery.DeliveryError, 'unexpected_group_pagination'):
            delivery.group_contains(self.api, APPLE_BUILD)

    def test_cli_one_attempt_no_review_flags_and_ignores_inherited_options(self):
        with patch.dict(os.environ, {'APP_STORE_CONNECT_WHATS_NEW': 'unexpected',
                                     'APP_STORE_CONNECT_PRIVATE_KEY': 'fixture-memory-only'}, clear=True):
            with patch.object(subprocess, 'run', return_value=subprocess.CompletedProcess([], 0)) as run:
                delivery.cli_publish()
        self.assertEqual(run.call_count, 1)
        command = run.call_args.args[0]
        self.assertEqual(command[command.index('--altool-retries') + 1], '1')
        for flag in ('--testflight', '--app-store', '--beta-group', '--skip-package-upload',
                     '--api-unauthorized-retries', '--api-server-error-retries'):
            self.assertNotIn(flag, command)
        self.assertNotIn('APP_STORE_CONNECT_WHATS_NEW', run.call_args.kwargs['env'])
        self.assertEqual(run.call_args.kwargs['env']['APP_STORE_CONNECT_PRIVATE_KEY'], 'fixture-memory-only')

    def test_helper_sdk_retries_remain_zero_without_optional_timeout_keyword(self):
        calls = []
        class Client:
            def __init__(self, *args, **kwargs):
                calls.append(kwargs)
        package = ModuleType('codemagic'); package.__path__ = []
        apple = ModuleType('codemagic.apple'); apple.__path__ = []
        sdk = ModuleType('codemagic.apple.app_store_connect'); sdk.AppStoreConnectApiClient = Client
        with patch.dict(sys.modules, {'codemagic': package, 'codemagic.apple': apple,
                                      'codemagic.apple.app_store_connect': sdk}), \
             patch.dict(os.environ, {key: 'fixture-memory-only' for key in delivery.INTEGRATION_FIELDS}, clear=True), \
             patch.object(delivery, 'build_opener', return_value=object()):
            delivery.AppleAPI()
        self.assertEqual(calls, [{'log_requests': False, 'unauthorized_request_retries': 0,
                                 'server_error_retries': 0, 'enable_jwt_cache': False}])

    def test_yaml_has_one_uploader_and_existing_verification(self):
        root = Path(__file__).resolve().parents[1]
        source = (root / 'codemagic.yaml').read_text()
        first = source.split('  kidia-ios-release:', 1)[0]
        self.assertNotIn('publishing:', first)
        self.assertEqual(first.count('python3 tool/run_testflight360.py'), 1)
        self.assertIn('app_store_connect: Kidia TestFlight Build', first)
        self.assertIn('python3 tool/test_verify_ios_signing.py', first)
        self.assertIn('python3 tool/test_prepare_app_store_upload.py', first)
        self.assertIn('python3 tool/prepare_app_store_upload.py', first)


if __name__ == '__main__':
    unittest.main()
