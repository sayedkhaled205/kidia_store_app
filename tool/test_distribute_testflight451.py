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
from types import ModuleType, SimpleNamespace
import unittest
from unittest.mock import patch
import zipfile

import distribute_testflight451 as delivery


APPLE_BUILD = 'a87c724d-274a-4033-b4ba-f68f84ec0364'


def vendor_modules(client, resolutions, resolved=('normalized-key-id', 'normalized-issuer-id', 'normalized-private-key'), fail=False):
    modules = {}
    for name in ('codemagic', 'codemagic.apple', 'codemagic.tools', 'codemagic.tools.app_store_connect'):
        modules[name] = ModuleType(name); modules[name].__path__ = []
    sdk = ModuleType('codemagic.apple.app_store_connect'); sdk.AppStoreConnectApiClient = client
    arguments = ModuleType('codemagic.tools.app_store_connect.arguments')
    def resolve(cls):
        resolutions.append(cls.label)
        if fail and cls.label == 'PrivateKeyArgument':
            raise ValueError('private-key-fixture-must-not-leak')
        return SimpleNamespace(value=cls.result)
    names = ('KeyIdentifierArgument', 'IssuerIdArgument', 'PrivateKeyArgument')
    arguments.Types = SimpleNamespace(**{name: type(name, (), {
        'label': name, 'result': value, 'from_environment_variable_default': classmethod(resolve),
    }) for name, value in zip(names, resolved)})
    modules.update({'codemagic.apple.app_store_connect': sdk,
                    'codemagic.tools.app_store_connect.arguments': arguments})
    return modules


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
                                            'processingState': self.processing, 'usesNonExemptEncryption': False},
                             'relationships': {'app': {'data': {'type': 'apps', 'id': delivery.APP}},
                                               'preReleaseVersion': {'data': {'type': 'preReleaseVersions',
                                                                             'id': 'version451'}}}}] if present else [],
                    'included': [{'type': 'preReleaseVersions', 'id': 'version451',
                                  'attributes': {'version': self.version, 'platform': self.platform}}]}
        if path == '/builds/' + APPLE_BUILD + '/buildBetaDetail':
            return {'data': {'type': 'buildBetaDetails', 'id': 'detail451',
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
                'CFBundleShortVersionString': delivery.VERSION, 'ITSAppUsesNonExemptEncryption': False}))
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

    def test_export_declaration_exact_false_in_signed_ipa_before_any_apple_call(self):
        for value in (None, True, 0, 1, 'false', [], {}):
            with self.subTest(value=value):
                info = {'CFBundleIdentifier': delivery.BUNDLE, 'CFBundleVersion': delivery.BUILD,
                        'CFBundleShortVersionString': delivery.VERSION}
                if value is not None:
                    info['ITSAppUsesNonExemptEncryption'] = value
                with zipfile.ZipFile(self.ipa, 'w') as archive:
                    archive.writestr('Payload/Kidia.app/Info.plist', plistlib.dumps(info))
                self.environment['SIGNED_IPA_SHA256'] = hashlib.sha256(self.ipa.read_bytes()).hexdigest()
                with self.assertRaisesRegex(delivery.DeliveryError, 'prepared_ipa_encryption'):
                    self.run_delivery()
                self.assertEqual(self.api.calls, [])
                self.assertEqual(self.uploads, 0)
                self.assertFalse((self.directory / 'distribution-attempt.json').exists())

    def test_valid_apple_build_requires_false_before_group_write(self):
        for value in (None, True, 0, 'false'):
            with self.subTest(value=value), tempfile.TemporaryDirectory() as temp:
                directory=Path(temp); (directory/'app.ipa').write_bytes(self.ipa.read_bytes())
                api=FakeAPI(); original=api.request; uploads=[]
                def request(method,path,parameters=None,body=None):
                    reply=original(method,path,parameters,body)
                    if path=='/builds' and reply['data']:
                        if value is None: reply['data'][0]['attributes'].pop('usesNonExemptEncryption')
                        else: reply['data'][0]['attributes']['usesNonExemptEncryption']=value
                    return reply
                api.request=request
                def publish(): uploads.append(1); api.uploaded=True
                with self.assertRaisesRegex(delivery.DeliveryError,'apple_encryption'):
                    delivery.deliver(self.environment,directory,api,publish,lambda:0,lambda _:None)
                self.assertEqual(uploads,[1]); self.assertFalse(any(c[0]=='POST' for c in api.calls))
                self.assertFalse((directory/'distribution-result.json').exists())
                with self.assertRaisesRegex(delivery.DeliveryError,'previous_attempt'):
                    delivery.deliver(self.environment,directory,api,publish)
                self.assertEqual(uploads,[1])

    def test_processing_null_declaration_waits_then_accepts_valid_false(self):
        original=self.api.request
        def request(method,path,parameters=None,body=None):
            reply=original(method,path,parameters,body)
            if path=='/builds' and reply['data'] and self.now<40:
                reply['data'][0]['attributes'].update(processingState='PROCESSING',usesNonExemptEncryption=None)
            return reply
        self.api.request=request
        result=self.run_delivery()
        self.assertIs(result['uses_non_exempt_encryption'],False)
        self.assertIs(result['ipa_uses_non_exempt_encryption'],False)
        attempt=json.loads((self.directory/'distribution-attempt.json').read_text())
        self.assertIs(attempt['ipa_uses_non_exempt_encryption'],False)
        self.assertGreaterEqual(self.now,40)
        self.assertEqual((self.uploads,self.post_count()),(1,1))

    def test_existing451_refuses_upload_even_when_expired(self):
        self.api.existing = True
        self.api.expired = True
        with self.assertRaisesRegex(delivery.DeliveryError, 'build451_already_exists_inspect_only'):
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
        resolved = ('normalized-key-id', 'normalized-issuer-id', 'normalized-private-key')
        with patch.dict(os.environ, {'APP_STORE_CONNECT_WHATS_NEW': 'unexpected',
                                     'APP_STORE_CONNECT_PRIVATE_KEY': '@env:APP_STORE_CONNECT_REFERENCE_KEY',
                                     'APP_STORE_CONNECT_REFERENCE_KEY': 'fixture-memory-only'}, clear=True):
            with patch.object(subprocess, 'run', return_value=subprocess.CompletedProcess([], 0)) as run:
                delivery.cli_publish(resolved)
        self.assertEqual(run.call_count, 1)
        command = run.call_args.args[0]
        self.assertEqual(command[command.index('--altool-retries') + 1], '1')
        for flag in ('--testflight', '--app-store', '--beta-group', '--skip-package-upload',
                     '--api-unauthorized-retries', '--api-server-error-retries'):
            self.assertNotIn(flag, command)
        self.assertNotIn('APP_STORE_CONNECT_WHATS_NEW', run.call_args.kwargs['env'])
        self.assertEqual({key: run.call_args.kwargs['env'][key] for key in delivery.INTEGRATION_FIELDS},
                         dict(zip(delivery.INTEGRATION_FIELDS, resolved)))
        self.assertNotIn('APP_STORE_CONNECT_REFERENCE_KEY', run.call_args.kwargs['env'])

    def test_helper_sdk_retries_remain_zero_without_optional_timeout_keyword(self):
        calls = []; resolutions = []
        class Client:
            def __init__(self, *args, **kwargs):
                calls.append((args, kwargs))
        with patch.dict(sys.modules, vendor_modules(Client, resolutions)), \
             patch.dict(os.environ, {key: '@env:RAW_FIXTURE' for key in delivery.INTEGRATION_FIELDS}, clear=True), \
             patch.object(delivery, 'build_opener', return_value=object()):
            delivery.AppleAPI(delivery.sdk_credentials())
        self.assertEqual(resolutions, ['KeyIdentifierArgument', 'IssuerIdArgument', 'PrivateKeyArgument'])
        self.assertEqual(calls, [(('normalized-key-id', 'normalized-issuer-id', 'normalized-private-key'),
                                 {'log_requests': False, 'unauthorized_request_retries': 0,
                                  'server_error_retries': 0, 'enable_jwt_cache': False})])

    def test_vendor_resolved_plain_env_and_file_wrapper_values_are_used(self):
        for raw in ('literal-fixture', '@env:FIXTURE_KEY', '@file:fixture-private-key.p8'):
            calls = []
            class Client:
                def __init__(self, *args, **kwargs):
                    calls.append(args)
            with self.subTest(mode=raw.split(':')[0]), \
                 patch.dict(sys.modules, vendor_modules(Client, [])), \
                 patch.dict(os.environ, {key: raw for key in delivery.INTEGRATION_FIELDS}, clear=True), \
                 patch.object(delivery, 'build_opener', return_value=object()):
                delivery.AppleAPI(delivery.sdk_credentials())
            self.assertEqual(calls[0][2], 'normalized-private-key')
            self.assertNotEqual(calls[0][2], raw)

    def test_key_resolution_failure_redacted_before_client_or_publish(self):
        calls = []
        class Client:
            def __init__(self, *args, **kwargs):
                calls.append(args)
        with patch.dict(sys.modules, vendor_modules(Client, [], fail=True)), \
             patch.object(delivery, 'deliver') as deliver, patch.object(delivery, 'cli_publish') as publish:
            with self.assertRaises(delivery.DeliveryError) as caught:
                delivery.main()
        self.assertEqual(str(caught.exception), 'integration_key_resolution_failed_ValueError')
        self.assertEqual(calls, [])
        deliver.assert_not_called(); publish.assert_not_called()
        self.assertFalse((self.directory / 'distribution-attempt.json').exists())

    def test_client_init_failure_redacted(self):
        class Client:
            def __init__(self, *args, **kwargs):
                raise ValueError('private-key-fixture-must-not-leak')
        with patch.dict(sys.modules, vendor_modules(Client, [])):
            with self.assertRaises(delivery.DeliveryError) as caught:
                delivery.AppleAPI(delivery.sdk_credentials())
        self.assertEqual(str(caught.exception), 'sdk_client_init_failed_ValueError')

    def test_auth_header_failure_redacted_before_http(self):
        class Client:
            def __init__(self, *args, **kwargs):
                pass
            def generate_auth_headers(self):
                raise ValueError('private-key-fixture-must-not-leak')
        with patch.dict(sys.modules, vendor_modules(Client, [])), \
             patch.object(delivery, 'build_opener', return_value=object()):
            api = delivery.AppleAPI(delivery.sdk_credentials())
        with self.assertRaises(delivery.DeliveryError) as caught:
            api.request('GET', '/apps/' + delivery.APP)
        self.assertEqual(str(caught.exception), 'sdk_auth_headers_failed_ValueError')

    def test_main_resolves_credentials_once_and_shares_with_client_and_publisher(self):
        credentials = ('normalized-key-id', 'normalized-issuer-id', 'normalized-private-key')
        def deliver(environment, directory, api, publisher):
            publisher()
            return {'verified': True}
        with patch.dict(os.environ, {}, clear=True), \
             patch.object(delivery, 'sdk_credentials', return_value=credentials) as resolve, \
             patch.object(delivery, 'AppleAPI', return_value=object()) as client, \
             patch.object(delivery, 'cli_publish') as publish, \
             patch.object(delivery, 'deliver', side_effect=deliver):
            self.assertEqual(delivery.main(), {'verified': True})
        resolve.assert_called_once_with()
        client.assert_called_once_with(credentials)
        publish.assert_called_once_with(credentials)

    def test_verify_only_never_loads_integration_or_starts_delivery(self):
        with patch.dict(os.environ, self.environment, clear=True), \
             patch.object(delivery, 'sdk_credentials', side_effect=AssertionError('credential load forbidden')), \
             patch.object(delivery, 'AppleAPI', side_effect=AssertionError('Apple access forbidden')), \
             patch.object(delivery, 'deliver', side_effect=AssertionError('delivery forbidden')):
            result = delivery.main(['--verify-only'], self.directory)
        self.assertTrue(result['verify_only'])
        self.assertTrue(result['artifact_identity_verified'])
        self.assertFalse(result['upload_attempted'])
        self.assertEqual(result['ipa_sha256'], self.environment['SIGNED_IPA_SHA256'])
        self.assertEqual(list(self.directory.iterdir()), [self.ipa])

    def test_verify_only_rejects_wrong_artifact_before_sdk_access(self):
        self.environment['SIGNED_IPA_SHA256'] = '0' * 64
        with patch.dict(os.environ, self.environment, clear=True), \
             patch.object(delivery, 'sdk_credentials', side_effect=AssertionError('credential load forbidden')):
            with self.assertRaisesRegex(delivery.DeliveryError, 'prepared_ipa_checksum_mismatch'):
                delivery.main(['--verify-only'], self.directory)
            with self.assertRaisesRegex(delivery.DeliveryError, 'invalid_delivery_arguments'):
                delivery.main(['--force'], self.directory)
        self.assertEqual(list(self.directory.iterdir()), [self.ipa])

    def test_yaml_has_only_the_explicit_uploader_and_existing_verification(self):
        root = Path(__file__).resolve().parents[1]
        source = (root / 'codemagic.yaml').read_text()
        first = source.split('  kidia-ios-release:', 1)[1].split('  kidia-ios-testflight:', 1)[0]
        self.assertNotIn('publishing:', first)
        self.assertNotIn('submit_to_', first)
        self.assertEqual(first.count('flutter build ipa --release'), 1)
        self.assertIn('max_build_duration: 37', first)
        self.assertIn('instance_type: mac_mini_m2', first)
        self.assertEqual(first.count('python3 -u tool/run_testflight451.py'), 1)
        self.assertIn('app_store_connect: Kidia TestFlight Build', first)
        self.assertIn('python3 tool/test_verify_ios_signing.py', first)
        self.assertLess(first.index('python3 tool/verify_ios_signing.py --ipa'),
                        first.index('python3 tool/distribute_testflight451.py --verify-only'))
        self.assertLess(first.index('python3 tool/distribute_testflight451.py --verify-only'),
                        first.index('python3 -u tool/run_testflight451.py'))


if __name__ == '__main__':
    unittest.main()
