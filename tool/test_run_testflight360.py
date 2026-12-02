"""Pure launcher checks; fake CLI scripts and mocked probes never access Apple."""
from contextlib import redirect_stdout
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
from types import ModuleType, SimpleNamespace
import unittest
from unittest.mock import patch
import run_testflight360 as runtime


class RuntimeTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name)
        self.python = self.root / 'venv/bin/python3.12'
        self.python.parent.mkdir(parents=True)
        self.python.write_text('fixture'); self.python.chmod(0o700)
        self.cli = self.root / 'venv/bin/app-store-connect'
        self.cli.write_text('#!' + str(self.python) + '\nfixture\n')

    def tearDown(self):
        self.temporary.cleanup()

    def test_current_import_available_needs_no_fallback(self):
        def unsupported():
            self.fail('fallback must not run')
        interpreter, meta = runtime.select_runtime('fixture-python', lambda _: {'available': True}, unsupported)
        self.assertEqual(interpreter, 'fixture-python')
        self.assertFalse(meta['using_cli_interpreter'])

    def test_only_missing_codemagic_root_falls_back(self):
        calls = []
        def probe(path):
            calls.append(path)
            return {'available': False, 'missing_module': 'codemagic'} if len(calls) == 1 else {'available': True}
        interpreter, meta = runtime.select_runtime('system-python', probe, lambda: (self.python, 'shebang'))
        self.assertEqual(interpreter, str(self.python))
        self.assertEqual(calls, ['system-python', str(self.python)])
        self.assertTrue(meta['using_cli_interpreter'])

    def test_missing_dependency_or_api_contract_never_falls_back(self):
        for result in [{'available': False, 'missing_module': 'jwt'},
                       {'available': False, 'missing_module': 'requests'},
                       {'available': False, 'missing_module': 'codemagic.apple'},
                       {'available': False, 'import_error': True}]:
            def resolver():
                self.fail('dependency failure must not trigger fallback')
            with self.subTest(result=result), self.assertRaisesRegex(runtime.RuntimeGate, 'dependency_or_contract'):
                runtime.select_runtime('system', lambda _: result, resolver)

    def test_candidate_missing_dependency_stops(self):
        results = iter([{'available': False, 'missing_module': 'codemagic'},
                        {'available': False, 'missing_module': 'jwt'}])
        with self.assertRaisesRegex(runtime.RuntimeGate, 'cli_sdk_unavailable'):
            runtime.select_runtime('system', lambda _: next(results), lambda: (self.python, 'shebang'))

    def test_console_shebang_contract_with_host_path_mock(self):
        posix_python = '/fixture/venv/bin/python3.12'
        with patch.object(runtime.Path, 'is_absolute', return_value=True), \
             patch.object(runtime.Path, 'resolve', return_value=Path('app-store-connect')) as resolve, \
             patch.object(runtime.Path, 'is_file', return_value=True), \
             patch.object(runtime.Path, 'open', return_value=io.BytesIO(('#!' + posix_python + '\n').encode())), \
             patch.object(runtime.os, 'access', return_value=True):
            selected, how = runtime.cli_python(which=lambda _: '/fixture/bin/app-store-connect')
        self.assertEqual(str(selected).replace('\\', '/'), posix_python)
        self.assertEqual(how, 'shebang')
        self.assertEqual(resolve.call_count, 1)  # Resolve the pipx script symlink, never the venv Python.

    def test_unsupported_wrappers_refused_without_shell_execution(self):
        for line in ['#!/bin/sh\n', '#!/usr/bin/env python3\n', '#!/fixture/python3 -x\n', 'not-a-shebang\n']:
            with self.subTest(line=line), patch.object(runtime.Path, 'is_absolute', return_value=True), \
                 patch.object(runtime.Path, 'resolve', return_value=Path('app-store-connect')), \
                 patch.object(runtime.Path, 'is_file', return_value=True), \
                 patch.object(runtime.Path, 'open', return_value=io.BytesIO(line.encode())):
                with self.assertRaisesRegex(runtime.RuntimeGate, 'shebang_unsupported'):
                    runtime.cli_python(which=lambda _: '/fixture/bin/app-store-connect')

    def test_known_pyenv_shim_uses_bounded_pyenv_which(self):
        shim = self.root / '.pyenv/shims/app-store-connect'; shim.parent.mkdir(parents=True)
        shim.write_text('#!/bin/sh\nfixture')
        pyenv = self.root / 'bin/pyenv'; pyenv.parent.mkdir(); pyenv.write_text('fixture')
        calls = []
        def which(name):
            return str(shim if name == 'app-store-connect' else pyenv)
        def runner(command, **kwargs):
            calls.append((command, kwargs))
            return subprocess.CompletedProcess(command, 0, str(self.cli) + '\n', '')
        with patch.object(runtime.Path, 'is_absolute', return_value=True), \
             patch.object(runtime.Path, 'is_file', return_value=True), \
             patch.object(runtime.Path, 'open', return_value=io.BytesIO(b'#!/fixture/venv/bin/python3.12\n')), \
             patch.object(runtime.os, 'access', return_value=True):
            selected, how = runtime.cli_python(which=which, runner=runner)
        self.assertEqual(how, 'pyenv_shebang')
        self.assertEqual(calls[0][0], [str(pyenv), 'which', 'app-store-connect'])
        self.assertEqual(calls[0][1]['timeout'], 10)
        self.assertNotIn('shell', calls[0][1])

    def test_safe_missing_module_preserved_for_diagnostic(self):
        with self.assertRaises(runtime.RuntimeGate) as caught:
            runtime.select_runtime('system', lambda _: {'available': False, 'missing_module': 'jwt'})
        self.assertEqual(caught.exception.missing_module, 'jwt')
        self.assertIsNone(runtime.RuntimeGate('fixed', 'unsafe/value').missing_module)

    def test_probe_outputs_only_allowlisted_metadata(self):
        for value in [{'available': True}, {'available': False, 'missing_module': 'codemagic'},
                      {'available': False, 'import_error': True}]:
            calls = []
            def runner(command, **kwargs):
                calls.append((command, kwargs))
                return subprocess.CompletedProcess(command, 0, json.dumps(value), '')
            self.assertEqual(runtime.probe('fixture-python', runner), value)
            self.assertNotIn('shell', calls[0][1])
        for output in ['{"available":false,"missing_module":"secret/token"}',
                       '{"available":true,"env":"private"}', 'not-json']:
            with self.subTest(output=output), self.assertRaises(runtime.RuntimeGate):
                runtime.probe('fixture', lambda *a, **k: subprocess.CompletedProcess([], 0, output, 'withheld'))

    def test_actual_probe_accepts_old_sdk_without_constructing_or_authenticating(self):
        class SDK:
            def __init__(self, key_identifier, issuer_id, private_key, log_requests=False,
                         unauthorized_request_retries=1, server_error_retries=1, enable_jwt_cache=False):
                raise AssertionError('Probe must not instantiate with credentials')
            def generate_auth_headers(self):
                raise AssertionError('Probe must not authenticate')
        package = ModuleType('codemagic'); package.__path__ = []
        apple = ModuleType('codemagic.apple'); apple.__path__ = []
        sdk = ModuleType('codemagic.apple.app_store_connect'); sdk.AppStoreConnectApiClient = SDK
        tools = ModuleType('codemagic.tools'); tools.__path__ = []
        tool = ModuleType('codemagic.tools.app_store_connect'); tool.__path__ = []
        arguments = ModuleType('codemagic.tools.app_store_connect.arguments')
        class Argument:
            @classmethod
            def from_environment_variable_default(cls):
                raise AssertionError('Import probe must not read or resolve credentials')
        arguments.Types = SimpleNamespace(KeyIdentifierArgument=Argument, IssuerIdArgument=Argument,
                                          PrivateKeyArgument=Argument)
        with patch.dict(runtime.sys.modules, {'codemagic': package, 'codemagic.apple': apple,
                                             'codemagic.apple.app_store_connect': sdk, 'codemagic.tools': tools,
                                             'codemagic.tools.app_store_connect': tool,
                                             'codemagic.tools.app_store_connect.arguments': arguments}), \
             redirect_stdout(io.StringIO()) as output:
            exec(runtime.PROBE, {})
        self.assertEqual(json.loads(output.getvalue()), {'available': True})

    def test_actual_probe_exposes_only_safe_missing_dependency_name(self):
        import builtins
        original = builtins.__import__
        def importer(name, *args, **kwargs):
            if name == 'codemagic.apple.app_store_connect':
                raise ModuleNotFoundError('withheld private details', name='jwt')
            return original(name, *args, **kwargs)
        with patch.object(builtins, '__import__', side_effect=importer), redirect_stdout(io.StringIO()) as output:
            exec(runtime.PROBE, {})
        self.assertEqual(json.loads(output.getvalue()), {'available': False, 'missing_module': 'jwt'})

    def test_probe_only_never_executes_delivery(self):
        calls = []
        with redirect_stdout(io.StringIO()) as output:
            runtime.main(['--probe-only'], lambda: ('fixture', {'current_sdk_available': True}),
                         lambda *args: calls.append(args))
        self.assertEqual(calls, [])
        self.assertEqual(json.loads(output.getvalue()), {'runtime_probe': {'current_sdk_available': True}})

    def test_launcher_executes_delivery_once_without_shell_or_extra_arguments(self):
        calls = []
        with patch.object(runtime.Path, 'is_file', return_value=True), redirect_stdout(io.StringIO()):
            runtime.main([], lambda: ('fixture-python', {'current_sdk_available': True}),
                         lambda *args: calls.append(args))
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0][0], 'fixture-python')
        self.assertEqual(calls[0][1][:2], ['fixture-python', '-B'])
        self.assertTrue(calls[0][1][-1].endswith('distribute_testflight360.py'))

    def test_existing_build_mode_only_executes_existing_build_helper(self):
        calls = []
        with patch.object(runtime.Path, 'is_file', return_value=True), redirect_stdout(io.StringIO()):
            runtime.main(['--existing-build'], lambda: ('fixture-python', {'current_sdk_available': True}),
                         lambda *args: calls.append(args))
        self.assertEqual(len(calls), 1)
        self.assertTrue(calls[0][1][-1].endswith('resume_testflight360.py'))
        self.assertFalse(calls[0][1][-1].endswith('distribute_testflight360.py'))

    def test_export_mode_only_executes_approval_gated_helper(self):
        calls = []
        with patch.object(runtime.Path, 'is_file', return_value=True), redirect_stdout(io.StringIO()):
            runtime.main(['--export-compliance'], lambda: ('fixture-python', {'current_sdk_available': True}),
                         lambda *args: calls.append(args))
        self.assertEqual(len(calls), 1)
        self.assertTrue(calls[0][1][-1].endswith('export_compliance360.py'))


if __name__ == '__main__':
    unittest.main()
