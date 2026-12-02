"""Exercise deployment failure boundaries on temporary files, without Laravel."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


class BackendDeploymentTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        base = Path(self.temporary.name)
        self.root, self.package = base/'application', base/'package'
        self.root.mkdir(); self.package.mkdir()
        (self.package/'manifest.json').write_text('{"files":[],"dependencies":[]}')
        original = Path(__file__).parent/'native-integrations/manage_backend.py'
        helper = self.package/'manage_backend.py'
        helper.write_bytes(original.read_bytes())
        spec = importlib.util.spec_from_file_location('fixture_measurement_deploy', helper)
        self.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.module)
        self.module.ROOT = self.root
        self.module.BACKUP = base/'backup'
        self.cache = self.root/'bootstrap/cache/routes.php'
        self.cache.parent.mkdir(parents=True); self.cache.write_bytes(b'old-routes')
        self.source = self.root/'app/Existing.php'
        self.source.parent.mkdir(); self.source.write_bytes(b'old-source')
        self.dependency = self.root/'app/Dependency.php'
        self.dependency.write_bytes(b'reviewed-dependency')
        self.new = self.root/'app/New.php'
        entries = []
        for path, content in [(self.source,b'new-source'),(self.new,b'new-class')]:
            relative = path.relative_to(self.root).as_posix()
            candidate = self.package/'backend'/relative
            candidate.parent.mkdir(parents=True,exist_ok=True); candidate.write_bytes(content)
            entries.append({'path':relative, 'before':self.module.sha(path), 'after':self.module.sha(candidate)})
        self.module.MANIFEST = {'files':entries, 'dependencies':[
            {'path':'app/Dependency.php', 'sha256':self.module.sha(self.dependency)}]}
        self.on_preflight = lambda: None
        self.on_cache = lambda: None
        self.fail_cache = False

    def checked(self, command, environment=None):
        if 'unshare' in command:
            output = self.package/'preflight-output'
            output.mkdir(exist_ok=True)
            (output/'result.json').write_text('{"passed":true,"checks":["fixture"]}')
            self.on_preflight()
        elif '-r' in command:
            return json.dumps({'path':str(self.cache), 'cached':True})
        elif 'route:cache' in command:
            self.assertEqual(self.cache.read_bytes(), b'old-routes')
            candidate = Path(environment['APP_ROUTES_CACHE'])
            self.assertTrue(candidate.is_relative_to(self.package))
            self.assertNotEqual(candidate,self.cache)
            candidate.write_bytes(b'new-routes')
            self.on_cache()
            if self.fail_cache:
                raise RuntimeError('fixture route compile failed')
        elif 'route:list' in command:
            prefix = next(arg for arg in command if arg.startswith('--path='))
            name = 'api.app-integrations.config' if prefix.endswith('v1/app-integrations') else 'portal.integrations.measurement'
            return json.dumps([{'name':name}])
        return ''

    def run_apply(self):
        with patch.object(self.module,'checked',side_effect=self.checked), \
             patch.object(self.module.os,'chown',create=True), \
             patch.object(self.module.sys,'argv',['manage_backend.py','apply']):
            self.module.main()

    def test_private_cache_is_verified_before_atomic_activation(self):
        self.run_apply()
        self.assertEqual(self.source.read_bytes(),b'new-source')
        self.assertEqual(self.cache.read_bytes(),b'new-routes')
        receipt=json.loads((self.package/'deployment.json').read_text())
        self.assertTrue(receipt['deployed'])
        self.assertFalse(receipt['store_settings_written'])

    def test_concurrent_dependency_change_aborts_before_source_writes(self):
        self.on_preflight=lambda:self.dependency.write_bytes(b'other-chat')
        with self.assertRaisesRegex(RuntimeError,'Dependency changed during'):
            self.run_apply()
        self.assertEqual(self.source.read_bytes(),b'old-source')
        self.assertFalse(self.new.exists())
        self.assertEqual(self.cache.read_bytes(),b'old-routes')

    def test_route_compile_failure_restores_source_and_keeps_inflight_classes(self):
        self.fail_cache=True
        with self.assertRaisesRegex(RuntimeError,'fixture route compile'):
            self.run_apply()
        self.assertEqual(self.source.read_bytes(),b'old-source')
        self.assertEqual(self.cache.read_bytes(),b'old-routes')
        self.assertEqual(self.new.read_bytes(),b'new-class')
        receipt=json.loads((self.package/'rollback.json').read_text())
        self.assertEqual(receipt['retained_new_files'],['app/New.php'])
        self.assertFalse((self.package/'deployment.json').exists())

    def test_concurrent_cache_is_never_overwritten_even_during_rollback(self):
        self.on_cache=lambda:self.cache.write_bytes(b'other-chat-cache')
        with self.assertRaisesRegex(RuntimeError,'concurrent route cache'):
            self.run_apply()
        self.assertEqual(self.cache.read_bytes(),b'other-chat-cache')
        self.assertEqual(self.new.read_bytes(),b'new-class')
        self.assertFalse((self.package/'deployment.json').exists())

    def test_changed_source_is_rejected_without_backup_or_writes(self):
        self.source.write_bytes(b'other-chat-source')
        with self.assertRaisesRegex(RuntimeError,'Live source changed'):
            self.run_apply()
        self.assertEqual(self.source.read_bytes(),b'other-chat-source')
        self.assertFalse(self.module.BACKUP.exists())

    def test_after_source_without_activation_receipt_is_not_complete(self):
        self.run_apply()
        (self.package/'deployment.json').unlink()
        self.cache.write_bytes(b'old-routes')
        with self.assertRaisesRegex(RuntimeError, 'activation is unconfirmed'):
            self.run_apply()
        self.assertEqual(self.cache.read_bytes(), b'old-routes')

    def test_completed_apply_checks_the_recorded_cache_before_returning(self):
        self.run_apply()
        self.run_apply()
        self.cache.write_bytes(b'other-chat-cache')
        with self.assertRaisesRegex(RuntimeError, 'Completed activation changed'):
            self.run_apply()
        self.assertEqual(self.cache.read_bytes(), b'other-chat-cache')


if __name__ == '__main__':
    unittest.main()
