"""Synthetic approval/identity/one-PATCH tests; no real credentials or Apple calls."""
import io
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import export_compliance363 as declaration
import test_distribute_testflight363 as fixtures


class FakeAPI(fixtures.FakeAPI):
    def __init__(self):
        super().__init__(); self.existing = True; self.beta = 'MISSING_EXPORT_COMPLIANCE'
        self.encryption = None; self.patches = 0; self.patch_effect = True; self.patch_uncertain = False
    def request(self, method, path, parameters=None, body=None):
        result = super().request(method, path, parameters, body)
        if path == '/builds':
            result['data'][0]['attributes']['usesNonExemptEncryption'] = self.encryption
        return result
    def declare_false(self, approval):
        assert approval == declaration.APPROVAL
        self.patches += 1
        self.calls.append(('PATCH', '/builds/' + declaration.existing.APPLE_BUILD, None, declaration.PAYLOAD))
        if self.patch_effect:
            self.encryption = False; self.beta = 'READY_FOR_BETA_TESTING'
        if self.patch_uncertain:
            raise TimeoutError('private-fixture-must-not-leak')


class DeclarationTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(); self.directory = Path(self.temporary.name)
        pin = patch.object(fixtures, 'APPLE_BUILD', declaration.existing.APPLE_BUILD); pin.start(); self.addCleanup(pin.stop)
        self.environment = {'EXPECTED_APPLE_BUILD_ID': declaration.existing.APPLE_BUILD,
                            'SIGNED_IPA_SHA256': declaration.IPA_SHA256}
        self.api = FakeAPI(); self.now = 0
    def tearDown(self):
        self.temporary.cleanup()
    def approve(self):
        self.environment.update(EXPORT_COMPLIANCE_MODE='declare', APPLE363_ENCRYPTION_APPROVAL=declaration.APPROVAL)
    def sleep(self, seconds):
        self.now += seconds
    def run_declaration(self):
        return declaration.run(self.environment, self.directory, self.api, clock=lambda: self.now, sleep=self.sleep)
    def posts(self):
        return [call for call in self.api.calls if call[0] == 'POST']

    def test_default_inspection_never_declares_or_associates(self):
        result = self.run_declaration()
        self.assertEqual(result['status'], 'inspection_only')
        self.assertEqual((self.api.patches, len(self.posts())), (0, 0))

    def test_declare_requires_exact_approval_before_api(self):
        self.environment['EXPORT_COMPLIANCE_MODE'] = 'declare'
        for sentinel in (None, 'yes', declaration.APPROVAL + ' '):
            if sentinel is None:
                self.environment.pop('APPLE363_ENCRYPTION_APPROVAL', None)
            else:
                self.environment['APPLE363_ENCRYPTION_APPROVAL'] = sentinel
            with self.subTest(sentinel=sentinel), self.assertRaisesRegex(declaration.DeliveryError, 'approval_required'):
                self.run_declaration()
        self.assertEqual(self.api.calls, []); self.assertEqual(self.api.patches, 0)

    def test_exact_approved_patch_then_only_existing_qa_association(self):
        self.approve(); result = self.run_declaration()
        self.assertEqual((self.api.patches, len(self.posts())), (1, 1))
        self.assertTrue(result['verified']); self.assertIs(result['uses_non_exempt_encryption'], False)
        self.assertEqual(result['processing_state'], 'VALID')
        self.assertEqual(result['internal_build_state'], 'IN_BETA_TESTING')
        self.assertTrue(result['group_association_verified'])
        self.assertTrue((self.directory / 'declaration-attempt.json').exists())
        self.assertTrue((self.directory / 'qa/distribution-result.json').exists())

    def test_wrong_ipa_or_apple_pin_fails_before_api(self):
        for key, value in [('SIGNED_IPA_SHA256', 'b' * 64), ('EXPECTED_APPLE_BUILD_ID', 'wrong')]:
            original = self.environment[key]; self.environment[key] = value
            with self.subTest(key=key), self.assertRaises(declaration.DeliveryError):
                self.run_declaration()
            self.environment[key] = original
        self.assertEqual(self.api.calls, [])

    def test_unrelated_app_refuses_patch(self):
        self.approve(); self.api.bundle = 'other.app'
        with self.assertRaisesRegex(declaration.DeliveryError, 'apple_app_mismatch'):
            self.run_declaration()
        self.assertEqual(self.api.patches, 0)

    def test_true_or_unknown_state_never_gets_declared_false(self):
        self.approve(); self.api.encryption = True
        result = self.run_declaration()
        self.assertEqual(result['status'], 'manual_action_required'); self.assertEqual(self.api.patches, 0)

    def test_changed_ready_state_with_null_does_not_patch(self):
        self.approve(); self.api.beta = 'READY_FOR_BETA_TESTING'
        result = self.run_declaration()
        self.assertEqual(result['status'], 'manual_action_required'); self.assertEqual(self.api.patches, 0)
        self.assertEqual(self.posts(), [])

    def test_unknown_manual_state_preserved_without_patch(self):
        self.approve(); self.api.beta = 'UNKNOWN_MANUAL_STATE'
        result = self.run_declaration()
        self.assertEqual(result['internal_build_state'], 'UNKNOWN_MANUAL_STATE')
        self.assertEqual(self.api.patches, 0)

    def test_ambiguous_patch_only_readback_then_one_qa_post(self):
        self.approve(); self.api.patch_uncertain = True
        result = self.run_declaration()
        self.assertTrue(result['verified']); self.assertTrue(result['declaration_patch_uncertain'])
        self.assertEqual((self.api.patches, len(self.posts())), (1, 1))
        self.assertNotIn('private-fixture', json.dumps(result))

    def test_ambiguous_no_effect_times_out_without_retry_or_qa_post(self):
        self.approve(); self.api.patch_uncertain = True; self.api.patch_effect = False
        result = self.run_declaration()
        self.assertEqual(result['status'], 'declaration_readback_timeout')
        self.assertEqual((self.api.patches, len(self.posts())), (1, 0)); self.assertEqual(self.now, 1200)

    def test_definitive_4xx_reads_once_then_stops_without_twenty_minute_poll(self):
        self.approve()
        def refused(approval):
            self.api.patches += 1
            raise declaration.DeliveryError('declaration_http_403')
        self.api.declare_false = refused
        result = self.run_declaration()
        self.assertEqual(result['status'], 'manual_action_required')
        self.assertEqual(result['declaration_failure_code'], 'declaration_http_403')
        self.assertFalse(result['declaration_patch_uncertain'])
        self.assertEqual(self.now, 0); self.assertEqual(self.api.list_reads, 2)
        self.assertEqual((self.api.patches, len(self.posts())), (1, 0))

    def test_existing_attempt_never_repatches(self):
        self.approve()
        declaration.exclusive_json(self.directory / 'declaration-attempt.json',
                                    declaration.marker_metadata(declaration.configuration(self.environment)))
        self.api.encryption = False; self.api.beta = 'READY_FOR_BETA_TESTING'
        result = self.run_declaration()
        self.assertTrue(result['verified']); self.assertEqual(self.api.patches, 0)
        self.assertEqual(len(self.posts()), 1)

    def test_already_false_ready_associates_without_patch(self):
        self.approve(); self.api.encryption = False; self.api.beta = 'READY_FOR_BETA_TESTING'
        result = self.run_declaration()
        self.assertTrue(result['verified']); self.assertEqual((self.api.patches, len(self.posts())), (0, 1))

    def test_already_verified_inspection_is_complete_noop(self):
        self.api.encryption = False; self.api.member = True
        result = self.run_declaration()
        self.assertTrue(result['verified']); self.assertEqual((self.api.patches, len(self.posts())), (0, 0))

    def test_exact_transport_payload_and_no_approval_refusal(self):
        api = declaration.DeclarationAPI.__new__(declaration.DeclarationAPI)
        api.client = SimpleNamespace(generate_auth_headers=lambda: {'Authorization': 'fixture-only'})
        response = unittest.mock.MagicMock(); response.__enter__.return_value.read.return_value = b'{}'
        opener = SimpleNamespace(open=unittest.mock.Mock(return_value=response)); api.opener = opener
        with self.assertRaisesRegex(declaration.DeliveryError, 'approval_required'):
            api.declare_false('wrong')
        opener.open.assert_not_called()
        api.declare_false(declaration.APPROVAL)
        request = opener.open.call_args.args[0]
        self.assertEqual(request.method, 'PATCH')
        self.assertEqual(request.full_url, declaration.API_ROOT + '/builds/' + declaration.existing.APPLE_BUILD)
        self.assertEqual(json.loads(request.data), declaration.PAYLOAD)
        self.assertEqual(set(json.loads(request.data)['data']['attributes']), {'usesNonExemptEncryption'})
        self.assertEqual(opener.open.call_count, 1)

    def test_result_cannot_be_overwritten(self):
        self.run_declaration()
        with self.assertRaisesRegex(declaration.DeliveryError, 'no_overwrite'):
            self.run_declaration()
        self.assertEqual(self.api.patches, 0)


if __name__ == '__main__':
    unittest.main()
