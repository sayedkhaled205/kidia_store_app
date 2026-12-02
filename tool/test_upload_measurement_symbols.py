import json
import os
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import patch
import upload_measurement_symbols as symbols


class SymbolArchiveTest(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.output = self.root/'build/measurement'
        self.output.mkdir(parents=True)
        self.receipt = self.output/'ios-symbols-verification.json'
        self.receipt.write_text('{"old":true}')
        self.symbol_zip = self.output/'ios-dSYMs.zip'
        self.symbol_zip.write_bytes(b'old-symbols')
        self.identity = {'prepared':True, 'build_version_code':'360', 'platforms':{'ios':{
            'application_id':'app.example.store', 'app':'1:123:ios:abcd', 'project':'example-project', 'sender':'123'}}}
        (self.output/'identity.json').write_text(json.dumps(self.identity))
        self.archive = self.root/'build/ios/archive/Runner.xcarchive'
        self.app = self.archive/'Products/Applications/Runner.app'
        self.app.mkdir(parents=True)
        self.info = {'CFBundleIdentifier':'app.example.store', 'CFBundleExecutable':'Runner', 'CFBundleVersion':'360'}
        self.firebase = {'PROJECT_ID':'example-project', 'GOOGLE_APP_ID':'1:123:ios:abcd', 'GCM_SENDER_ID':'123', 'BUNDLE_ID':'app.example.store'}
        self.write_plists()
        self.uploader = self.root/'build/ios/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/upload-symbols'
        self.uploader.parent.mkdir(parents=True); self.uploader.write_bytes(b'fixture-uploader')
        (self.archive/'dSYMs').mkdir()

    def write_plists(self):
        (self.app/'Info.plist').write_bytes(plistlib.dumps(self.info))
        (self.app/'GoogleService-Info.plist').write_bytes(plistlib.dumps(self.firebase))

    def run_archive(self, uuid=None):
        with patch.dict(os.environ, {'BUILD_VERSION_CODE':'360'}), \
             patch.object(symbols, 'uuids', side_effect=uuid or (lambda path: {'SAME'})), \
             patch.object(symbols.subprocess, 'run') as upload:
            symbols.run(self.root)
            return upload

    def test_matching_runner_flutter_and_identity_required_before_upload(self):
        upload = self.run_archive()
        upload.assert_called_once()
        receipt = json.loads(self.receipt.read_text())
        self.assertTrue(receipt['upload_completed'])
        self.assertEqual(receipt['build_version_code'], '360')
        self.assertEqual(receipt['flutter_uuids'], ['SAME'])
        self.assertTrue((self.output/'ios-dSYMs.zip').exists())

    def test_wrong_version_or_project_removes_old_success_without_upload(self):
        for change in ('version','project','app','sender','bundle'):
            with self.subTest(change=change):
                self.receipt.write_text('{"old":true}')
                old_info, old_firebase = dict(self.info), dict(self.firebase)
                if change == 'version': self.info['CFBundleVersion'] = '359'
                else: self.firebase[{'project':'PROJECT_ID','app':'GOOGLE_APP_ID','sender':'GCM_SENDER_ID','bundle':'BUNDLE_ID'}[change]] = 'wrong'
                self.write_plists()
                with patch.object(symbols.subprocess, 'run') as upload:
                    with self.assertRaises(ValueError): self.run_archive()
                    upload.assert_not_called()
                self.assertFalse(self.receipt.exists())
                self.assertFalse(self.symbol_zip.exists())
                self.info, self.firebase = old_info, old_firebase

    def test_flutter_dsym_mismatch_rejected_before_upload(self):
        def uuid(path): return {'WRONG'} if 'App.framework.dSYM' in str(path) else {'SAME'}
        with self.assertRaises(ValueError): self.run_archive(uuid)
        self.assertFalse(self.receipt.exists())

    def test_upload_failure_never_leaves_success_receipt(self):
        with patch.dict(os.environ, {'BUILD_VERSION_CODE':'360'}), patch.object(symbols, 'uuids', return_value={'SAME'}), \
             patch.object(symbols.subprocess, 'run', side_effect=RuntimeError('failed')):
            with self.assertRaises(RuntimeError): symbols.run(self.root)
        self.assertFalse(self.receipt.exists())

    def test_unconfigured_attempt_removes_prior_receipt(self):
        (self.output/'identity.json').unlink()
        symbols.run(self.root)
        self.assertFalse(self.receipt.exists())
        self.assertFalse(self.symbol_zip.exists())

    def test_legacy_push_does_not_upload_crash_symbols(self):
        self.identity['measurement_supported'] = False
        (self.output/'identity.json').write_text(json.dumps(self.identity))
        upload = self.run_archive()
        upload.assert_not_called()
        self.assertFalse(self.receipt.exists())
        self.assertFalse(self.symbol_zip.exists())


if __name__ == '__main__': unittest.main()
