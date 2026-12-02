"""Pure existing-build tests. No IPA, publisher, altool, credentials, or network."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import resume_testflight363 as existing
import test_distribute_testflight363 as fixtures


class ExistingBuildTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(); self.directory = Path(self.temporary.name)
        pin = patch.object(fixtures, 'APPLE_BUILD', existing.APPLE_BUILD); pin.start(); self.addCleanup(pin.stop)
        self.api = fixtures.FakeAPI(); self.api.existing = True
        self.environment = {'EXPECTED_APPLE_BUILD_ID': existing.APPLE_BUILD, 'SIGNED_IPA_SHA256': 'b' * 64}
        self.now = 0

    def tearDown(self):
        self.temporary.cleanup()

    def sleep(self, seconds):
        self.now += seconds

    def run_existing(self):
        return existing.inspect_or_resume(self.environment, self.directory, self.api,
                                          clock=lambda: self.now, sleep=self.sleep)

    def posts(self):
        return [call for call in self.api.calls if call[0] == 'POST']

    def test_inspect_ready_is_read_only_without_qa_claim(self):
        result = self.run_existing()
        self.assertEqual(result['status'], 'ready_for_association')
        self.assertFalse(result['verified']); self.assertEqual(self.posts(), [])
        self.assertFalse((self.directory / 'distribution-result.json').exists())
        self.assertEqual(result['upload_attempts'], 0)

    def test_inspect_already_testing_confirms_without_any_post(self):
        self.api.member = True
        result = self.run_existing()
        self.assertTrue(result['verified']); self.assertTrue(result['group_association_verified'])
        self.assertEqual(result['internal_build_state'], 'IN_BETA_TESTING')
        self.assertEqual(result['processing_state'], 'VALID')
        self.assertEqual(self.posts(), [])
        self.assertTrue((self.directory / 'distribution-result.json').exists())

    def test_missing_compliance_is_reported_without_declaration_or_post(self):
        self.api.beta = 'MISSING_EXPORT_COMPLIANCE'
        original = self.api.request
        def request(method, path, parameters=None, body=None):
            value = original(method, path, parameters, body)
            if path == '/builds':
                value['data'][0]['attributes']['usesNonExemptEncryption'] = None
            elif path.endswith('/buildBetaDetail'):
                value['data']['attributes']['externalBuildState'] = 'MISSING_EXPORT_COMPLIANCE'
            return value
        self.api.request = request
        result = self.run_existing()
        self.assertEqual(result['internal_build_state'], 'MISSING_EXPORT_COMPLIANCE')
        self.assertEqual(result['external_build_state'], 'MISSING_EXPORT_COMPLIANCE')
        self.assertIsNone(result['uses_non_exempt_encryption'])
        self.assertTrue(result['manual_action_required']); self.assertEqual(self.posts(), [])
        self.assertFalse((self.directory / 'distribution-result.json').exists())

    def test_resume_ready_associates_exact_group_once_without_upload(self):
        self.environment['EXISTING_TESTFLIGHT_MODE'] = 'resume'
        result = self.run_existing()
        self.assertTrue(result['verified']); self.assertEqual(len(self.posts()), 1)
        self.assertEqual(self.posts()[0][1], '/betaGroups/' + existing.GROUP + '/relationships/builds')
        self.assertEqual(self.posts()[0][3], {'data': [{'type': 'builds', 'id': existing.APPLE_BUILD}]})
        self.assertEqual(result['upload_attempts'], 0)
        self.assertEqual(sorted(p.suffix for p in self.directory.iterdir()), ['.json', '.json', '.json'])

    def test_resume_manual_state_never_posts(self):
        self.environment['EXISTING_TESTFLIGHT_MODE'] = 'resume'
        self.api.beta = 'IN_EXPORT_COMPLIANCE_REVIEW'
        result = self.run_existing()
        self.assertEqual(result['status'], 'manual_action_required'); self.assertEqual(self.posts(), [])

    def test_unknown_actual_state_is_preserved_not_generic_masked(self):
        self.api.beta = 'NEW_MANUAL_STATE'
        result = self.run_existing()
        saved = json.loads((self.directory / 'inspection-result.json').read_text())
        self.assertEqual(saved['internal_build_state'], 'NEW_MANUAL_STATE')
        self.assertEqual(result['status'], 'manual_action_required'); self.assertEqual(self.posts(), [])

    def test_processing_is_get_polled_before_only_association(self):
        self.environment['EXISTING_TESTFLIGHT_MODE'] = 'resume'
        self.api.processing = 'PROCESSING'; self.api.beta = 'PROCESSING'
        original = self.api.request
        def request(method, path, parameters=None, body=None):
            if self.now >= 40:
                self.api.processing = 'VALID'; self.api.beta = 'READY_FOR_BETA_TESTING'
            if method == 'POST':
                self.assertGreaterEqual(self.now, 40)
            return original(method, path, parameters, body)
        self.api.request = request
        result = self.run_existing()
        self.assertTrue(result['verified']); self.assertEqual(len(self.posts()), 1)

    def test_uncertain_association_reconciles_by_get_without_repost(self):
        self.environment['EXISTING_TESTFLIGHT_MODE'] = 'resume'; self.api.post_uncertain = True
        result = self.run_existing()
        self.assertTrue(result['verified']); self.assertTrue(result['association_request_uncertain'])
        self.assertEqual(len(self.posts()), 1)

    def test_ambiguous_transport_error_is_redacted_and_not_reposted(self):
        self.environment['EXISTING_TESTFLIGHT_MODE'] = 'resume'
        original = self.api.request
        def request(method, path, parameters=None, body=None):
            value = original(method, path, parameters, body)
            if method == 'POST':
                raise TimeoutError('private-signed-url-must-not-leak')
            return value
        self.api.request = request
        result = self.run_existing()
        self.assertTrue(result['verified']); self.assertEqual(len(self.posts()), 1)
        self.assertNotIn('private-signed-url', json.dumps(result))

    def test_association_timeout_keeps_marker_and_never_reposts(self):
        self.environment['EXISTING_TESTFLIGHT_MODE'] = 'resume'
        self.api.post_no_effect = True; self.api.post_uncertain = True
        result = self.run_existing()
        self.assertEqual(result['status'], 'poll_timeout'); self.assertEqual(self.now, 1200)
        self.assertEqual(len(self.posts()), 1)
        self.assertTrue((self.directory / 'association-attempt.json').exists())

    def test_existing_association_marker_only_allows_get_reconciliation(self):
        self.environment['EXISTING_TESTFLIGHT_MODE'] = 'resume'; self.api.member = True
        metadata = existing.configuration(self.environment); metadata.pop('mode')
        existing.exclusive_json(self.directory / 'association-attempt.json', metadata)
        result = self.run_existing()
        self.assertTrue(result['verified']); self.assertEqual(self.posts(), [])

    def test_mismatched_marker_rejects_before_association(self):
        existing.exclusive_json(self.directory / 'association-attempt.json', {'apple_build_id': 'wrong'})
        with self.assertRaisesRegex(existing.DeliveryError, 'marker_identity_mismatch'):
            self.run_existing()
        self.assertEqual(self.posts(), [])

    def test_wrong_expected_apple_id_is_rejected_before_api(self):
        self.environment['EXPECTED_APPLE_BUILD_ID'] = 'wrong'
        with self.assertRaisesRegex(existing.DeliveryError, 'apple_build_pin_mismatch'):
            self.run_existing()
        self.assertEqual(self.api.calls, [])

    def test_wrong_actual_build_identity_rejected_without_claim(self):
        original = self.api.request
        def request(method, path, parameters=None, body=None):
            value = original(method, path, parameters, body)
            if path == '/builds':
                value['data'][0]['id'] = 'different'
            return value
        self.api.request = request
        with self.assertRaisesRegex(existing.DeliveryError, 'build_identity_mismatch'):
            self.run_existing()
        self.assertEqual(self.posts(), [])

    def test_expired_build_actual_status_reported_without_post(self):
        self.api.expired = True
        result = self.run_existing()
        self.assertTrue(result['expired']); self.assertTrue(result['manual_action_required'])
        self.assertEqual(self.posts(), [])

    def test_existing_result_never_overwritten(self):
        result = self.run_existing(); before = (self.directory / 'inspection-result.json').read_bytes()
        with self.assertRaisesRegex(existing.DeliveryError, 'no_overwrite'):
            self.run_existing()
        self.assertEqual(before, (self.directory / 'inspection-result.json').read_bytes())

    def test_workflow_has_no_ipa_fetch_or_publisher(self):
        root = Path(__file__).resolve().parents[1]
        source = (root / 'codemagic.yaml').read_text()
        workflow = source.split('  kidia-testflight-existing363-resume:', 1)[1]
        for forbidden in ('prepare_app_store_upload', 'publish', 'altool', 'SIGNED_IPA_URL', 'app.ipa'):
            self.assertNotIn(forbidden, workflow)
        self.assertIn('python3 tool/run_testflight363.py --existing-build', workflow)
        helper = Path(existing.__file__).read_text()
        for forbidden in ('cli_publish', 'PUBLISH_COMMAND', 'prepared_identity', 'SIGNED_IPA_URL'):
            self.assertNotIn(forbidden, helper)


if __name__ == '__main__':
    unittest.main()
