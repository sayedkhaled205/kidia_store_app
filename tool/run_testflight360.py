"""Run delivery with the existing CLI's Python when system Python lacks its SDK.

Import probes never construct an API client or read integration credentials.
No package installation, shell execution, or retry of delivery is performed.
"""
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys


PROBE = '''import inspect,json,re
try:
 from codemagic.apple.app_store_connect import AppStoreConnectApiClient
 from codemagic.tools.app_store_connect.arguments import Types
 assert callable(getattr(AppStoreConnectApiClient,"generate_auth_headers",None))
 assert all(callable(getattr(argument,"from_environment_variable_default",None)) for argument in (Types.KeyIdentifierArgument,Types.IssuerIdArgument,Types.PrivateKeyArgument))
 parameters=inspect.signature(AppStoreConnectApiClient).parameters
 assert all(name in parameters for name in ("key_identifier","issuer_id","private_key","log_requests","unauthorized_request_retries","server_error_retries","enable_jwt_cache"))
 print(json.dumps({"available":True}))
except ModuleNotFoundError as error:
 name=error.name if isinstance(error.name,str) and re.fullmatch(r"[A-Za-z._]+",error.name) else "withheld"
 print(json.dumps({"available":False,"missing_module":name}))
except Exception:
 print(json.dumps({"available":False,"import_error":True}))
'''


class RuntimeGate(ValueError):
    def __init__(self, code, missing_module=None):
        super().__init__(code)
        self.missing_module = missing_module if isinstance(missing_module, str) and re.fullmatch(r'[A-Za-z._]+', missing_module) else None


def need(condition, code):
    if not condition:
        raise RuntimeGate(code)


def probe(interpreter, runner=subprocess.run):
    result = runner([str(interpreter), '-B', '-c', PROBE], capture_output=True,
                    text=True, timeout=30, check=False)
    need(result.returncode == 0 and len(result.stdout) <= 1024, 'sdk_probe_failed')
    try:
        value = json.loads(result.stdout)
    except (ValueError, TypeError):
        raise RuntimeGate('sdk_probe_invalid') from None
    need(isinstance(value, dict) and type(value.get('available')) is bool, 'sdk_probe_invalid')
    if value['available']:
        need(set(value) == {'available'}, 'sdk_probe_invalid')
    elif 'missing_module' in value:
        name = value['missing_module']
        need(set(value) == {'available', 'missing_module'} and isinstance(name, str)
             and len(name) <= 120 and re.fullmatch(r'[A-Za-z._]+', name), 'sdk_probe_invalid')
    else:
        need(value == {'available': False, 'import_error': True}, 'sdk_probe_invalid')
    return value


def cli_python(which=shutil.which, runner=subprocess.run):
    path = which('app-store-connect')
    need(isinstance(path, str) and Path(path).is_absolute(), 'cli_executable_unavailable')
    script = Path(path).resolve(strict=True)
    resolution = 'shebang'
    if Path(path).parent.name == 'shims' and Path(path).parent.parent.name == '.pyenv':
        pyenv = which('pyenv')
        need(isinstance(pyenv, str) and Path(pyenv).is_absolute() and Path(pyenv).is_file(),
             'pyenv_executable_unavailable')
        result = runner([pyenv, 'which', 'app-store-connect'], capture_output=True,
                        text=True, timeout=10, check=False)
        need(result.returncode == 0 and len(result.stdout) <= 2048, 'pyenv_resolution_failed')
        candidate = result.stdout.strip()
        need('\n' not in candidate and '\r' not in candidate and Path(candidate).is_absolute(),
             'pyenv_resolution_invalid')
        script = Path(candidate).resolve(strict=True)
        need(script != Path(path).resolve(strict=True), 'pyenv_resolution_loop')
        resolution = 'pyenv_shebang'
    need(script.name == 'app-store-connect' and script.is_file(), 'cli_entrypoint_unsupported')
    with script.open('rb') as stream:
        first = stream.readline(1024)
    need(first.startswith(b'#!') and len(first) < 1024, 'cli_shebang_unsupported')
    try:
        words = shlex.split(first[2:].decode('utf-8').strip())
    except (ValueError, UnicodeError):
        raise RuntimeGate('cli_shebang_unsupported') from None
    need(len(words) == 1 and Path(words[0]).is_absolute()
         and re.fullmatch(r'python(?:[0-9]+(?:\.[0-9]+)*)?', Path(words[0]).name),
         'cli_shebang_unsupported')
    interpreter = Path(words[0])
    # Keep the venv path: resolving its Python symlink would lose site-packages.
    need(interpreter.is_file() and os.access(interpreter, os.X_OK), 'cli_python_unavailable')
    return interpreter, resolution


def select_runtime(current=sys.executable, probe_call=probe, resolver=cli_python):
    result = probe_call(current)
    metadata = {'current_sdk_available': result['available'], 'using_cli_interpreter': False}
    if result['available']:
        return str(current), metadata
    if 'missing_module' in result:
        metadata['missing_module'] = result['missing_module']
    if result.get('missing_module') != 'codemagic':
        raise RuntimeGate('sdk_dependency_or_contract_unavailable', result.get('missing_module'))
    interpreter, resolution = resolver()
    candidate = probe_call(str(interpreter))
    if not candidate['available']:
        raise RuntimeGate('cli_sdk_unavailable', candidate.get('missing_module'))
    return str(interpreter), {**metadata, 'using_cli_interpreter': True,
                              'cli_sdk_available': True, 'cli_resolution': resolution}


def main(arguments, select=select_runtime, execute=os.execv):
    need(arguments in ([], ['--probe-only'], ['--existing-build'], ['--export-compliance']), 'invalid_launcher_arguments')
    interpreter, metadata = select()
    print(json.dumps({'runtime_probe': metadata}, sort_keys=True), flush=True)
    if arguments == ['--probe-only']:
        return
    helper = Path(__file__).with_name('export_compliance360.py' if arguments == ['--export-compliance']
                                    else 'resume_testflight360.py' if arguments == ['--existing-build']
                                    else 'distribute_testflight360.py')
    need(helper.is_file(), 'delivery_helper_missing')
    execute(interpreter, [interpreter, '-B', str(helper)])


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except Exception as error:
        code = str(error) if isinstance(error, RuntimeGate) else 'unexpected_' + type(error).__name__
        if isinstance(error, RuntimeGate) and error.missing_module:
            print(json.dumps({'runtime_probe': {'missing_module': error.missing_module}}), flush=True)
        raise SystemExit('TestFlight runtime stopped: ' + code) from None
