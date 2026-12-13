"""Pure delivery gates: no SDK credentials, network, publisher, or Apple writes."""
from copy import deepcopy
import json
import os
from pathlib import Path
import sys
import tempfile
from types import ModuleType, SimpleNamespace
import unittest
from unittest.mock import patch

import lookup_existing386 as delivery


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
                                                                             'id': 'version386'}}}}] if present else [],
                    'included': [{'type': 'preReleaseVersions', 'id': 'version386',
                                  'attributes': {'version': self.version, 'platform': self.platform}}]}
        if path == '/builds/' + APPLE_BUILD + '/buildBetaDetail':
            return {'data': {'type': 'buildBetaDetails', 'id': 'detail386',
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



class LookupTests(unittest.TestCase):
    def setUp(self):
        self.api = FakeAPI()
        self.api.existing = True
        self.env = {'CM_BRANCH': delivery.BRANCH, 'KIDIA_LOOKUP_HEAD': 'ab' * 20, 'KIDIA_386_MODE': 'associate'}
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.directory = Path(self.tmp.name)
        self.now = 0

    def lookup(self, name='case'):
        def advance(seconds):
            self.now += seconds
        directory = self.directory / name
        result = delivery.lookup(self.env, directory, lambda: self.api, lambda: self.now, advance)
        self.assertEqual(json.loads((directory / 'lookup-result.json').read_bytes()), result)
        self.assertEqual(result['ipa_upload_attempts'], 0)
        self.assertEqual(result['encryption_writes'], 0)
        self.assertFalse(result['app_review_submission'] or result['beta_review_submission'] or result['rebuild'])
        return result

    def posts(self):
        return [call for call in self.api.calls if call[0] != 'GET']

    def test_precise_association_only_and_confirmed_readback(self):
        r = self.lookup()
        self.assertTrue(r['verified'] and r['association_attempted'] and r['group_association_verified'])
        self.assertEqual(r['internal_build_state'], 'IN_BETA_TESTING')
        self.assertEqual(r['processing_state'], 'VALID')
        self.assertIs(r['uses_non_exempt_encryption'], False)
        self.assertEqual(r['apple_build_id'], APPLE_BUILD)
        self.assertEqual(self.posts(), [('POST', delivery.MEMBERS, None,
                                       {'data': [{'type': 'builds', 'id': APPLE_BUILD}]})])
        self.assertEqual(self.api.list_reads, 3)
        self.assertIn(('GET','/builds',{'filter[app]':'6811573655','filter[version]':'386',
                        'include':'app,preReleaseVersion','limit':'200'},None), self.api.calls)
        with self.assertRaises(FileExistsError):
            self.lookup()
        self.assertEqual(len(self.posts()), 1)

    def test_existing_membership_does_not_post(self):
        self.api.member = True
        r = self.lookup()
        self.assertTrue(r['verified'])
        self.assertFalse(r['association_attempted'])
        self.assertFalse(self.posts())

    def test_inspect_is_read_only_by_default(self):
        del self.env['KIDIA_386_MODE']
        r = self.lookup()
        self.assertEqual(r['mode'], 'inspect')
        self.assertFalse(r['verified'])
        self.assertEqual(r['internal_build_state'], 'READY_FOR_BETA_TESTING')
        self.assertFalse(self.posts())

    def test_incorrect_mode_branch_or_commit_stops_before_authentication(self):
        for n, changes in enumerate([{'CM_BRANCH':'another'}, {'KIDIA_LOOKUP_HEAD':'secret?'},
                                     {'KIDIA_386_MODE':'anything_else'}, {'KIDIA_LOOKUP_HEAD':delivery.UPLOADER_SOURCE}]):
            r = delivery.lookup(self.env | changes, self.directory / str(n), self.fail)
            self.assertFalse(r['verified'])
            self.assertNotIn('secret', json.dumps(r))
            self.assertIn(r['failure_code'], ('invalid_lookup_mode','unexpected_lookup_source'))

    def test_absent_expired_failed_manual_or_mismatched_never_posts(self):
        for name, v in [('existing',False), ('expired',True), ('group_name','wrong'), ('group_app','other'),
                        ('internal',False),('bundle','foreign'),('version','1.0.1'), ('platform','MAC_OS'),
                        ('processing','INVALID'), ('beta','MISSING_EXPORT_COMPLIANCE')]:
            with self.subTest(name=name):
                self.api = FakeAPI()
                self.api.existing = True
                setattr(self.api, name, v)
                self.assertFalse(self.lookup(name)['verified'])
                self.assertFalse(self.posts())

    def test_ambiguous_changed_uuid_or_nonfalse_declaration_refused(self):
        for index, case in enumerate(['dup','next','unknown','true','int','bad_uuid','changed','foreign','bad_type','bad_build']):
            self.api = FakeAPI()
            self.api.existing = True
            request = self.api.request
            def modify(method, path, *args, **kwargs):
                data = request(method, path, *args, **kwargs)
                if path == '/builds':
                    row = data['data'][0]
                    if case == 'dup':
                        data['data'].append(deepcopy(row))
                    if case == 'next':
                        data['links'] = {'next':'another-page'}
                    if case in ('unknown','true','int'):
                        row['attributes']['usesNonExemptEncryption'] = {'unknown':None,'true':True,'int':0}[case]
                    if case == 'bad_uuid':
                        row['id'] = 'not-a-uuid'
                    if case == 'changed' and self.api.list_reads == 2:
                        row['id'] = 'ef' + APPLE_BUILD[2:]
                    if case == 'foreign':
                        row['relationships']['app']['data']['id'] = '99999'
                    if case == 'bad_type':
                        row['relationships']['preReleaseVersion']['data']['type'] = 'groups'
                    if case == 'bad_build':
                        row['attributes']['version'] = '385'
                return data
            self.api.request = modify
            with self.subTest(case=case):
                self.assertFalse(self.lookup(str(index))['verified'])
                self.assertFalse(self.posts())

    def test_member_appears_during_recheck(self):
        request = self.api.request
        def change(method, path, *args, **kwargs):
            data = request(method, path, *args, **kwargs)
            if path == '/builds' and self.api.list_reads >= 2:
                self.api.member = True
            return data
        self.api.request = change
        self.assertTrue(self.lookup()['verified'])
        self.assertFalse(self.posts())

    def test_processing_and_beta_processing_deadline(self):
        for n in ('processing','beta'):
            self.api = FakeAPI()
            self.api.existing = True
            setattr(self.api,n,'PROCESSING')
            self.now = 0
            self.assertEqual(self.lookup(n)['failure_code'], 'lookup_deadline')
            self.assertEqual(self.now,180)
            self.assertFalse(self.posts())

    def test_uncertain_association_only_read_back(self):
        self.api.post_uncertain = True
        r = self.lookup()
        self.assertTrue(r['verified'])
        self.assertTrue(r['association_request_uncertain'])
        self.assertEqual(len(self.posts()),1)

    def test_ineffective_association_deadline_no_repeat(self):
        self.api.post_no_effect = True
        r = self.lookup()
        self.assertFalse(r['verified'])
        self.assertEqual(len(self.posts()),1)
        self.assertEqual(self.now,180)

    def test_transport_refuses_other_endpoints_uuids_methods_and_repeat_posts(self):
        api = delivery.AppleAPI.__new__(delivery.AppleAPI)
        api.allowed_id = APPLE_BUILD
        api.posted = False
        body = {'data':[{'type':'builds','id':APPLE_BUILD}]}
        for args in [('POST','/builds',None,body), ('PATCH',delivery.MEMBERS,None,body),
                     ('GET','/users'), ('POST',delivery.MEMBERS,None,{}),
                     ('POST',delivery.MEMBERS,{'x':1},body)]:
            with self.assertRaises(delivery.DeliveryError):
                api.request(*args)
        self.assertFalse(api.posted)
        api.posted = True
        with self.assertRaises(delivery.DeliveryError):
            api.request('POST',delivery.MEMBERS,body=body)

    def test_unexpected_error_redacted(self):
        self.api.request = lambda *a: (_ for _ in ()).throw(ValueError('private-secret'))
        r = self.lookup()
        self.assertEqual(r['failure_code'],'unexpected_lookup_error')
        self.assertNotIn('private-secret',json.dumps(r))

    def test_clean_workflow(self):
        source = (Path(__file__).resolve().parents[1] / 'codemagic.yaml').read_text()
        first = source.split('  kidia-testflight-existing-ipa-386:',1)[0]
        self.assertTrue(first.startswith('workflows:\n  kidia-testflight-existing-386:\n'))
        self.assertEqual(first.count('max_build_duration: 8\n'),1)
        self.assertEqual(first.count('python3 -B tool/run_lookup386.py\n'),1)
        for word in ('publish','SIGNED_IPA','altool','.ipa','flutter build','triggering:'):
            self.assertNotIn(word,first)
        helper = Path(delivery.__file__).read_text()
        for word in ('subprocess','SIGNED_IPA','altool','.ipa','PATCH','cli_publish','publish('):
            self.assertNotIn(word, helper)

    def test_ambiguous_json_and_truncated_lists_refuse_action(self):
        with self.assertRaises(delivery.DeliveryError):
            json.loads('{"data":[],"data":[]}', object_pairs_hook=delivery.strict_json)
        short = {'data': [], 'meta': {'paging': {'total': 1}}}
        with self.assertRaises(delivery.DeliveryError):
            delivery.only_data(short)
        self.api.request = lambda *a: short
        with self.assertRaises(delivery.DeliveryError):
            delivery.group_contains(self.api, APPLE_BUILD)

    def test_pagination_can_find_membership_without_reposting(self):
        responses = iter([{'data': [], 'links': {'next': delivery.API_ROOT + delivery.MEMBERS + '?cursor=x&limit=200'}},
                          {'data': [{'type':'builds','id':APPLE_BUILD}]}])
        self.api.request = lambda *a: next(responses)
        self.assertTrue(delivery.group_contains(self.api, APPLE_BUILD))

    def test_group_pagination_refuses_foreign_host(self):
        self.api.request = lambda *_args, **_kwargs: {
            'data': [], 'links': {'next': 'https://attacker.example/steal'}}
        with self.assertRaisesRegex(delivery.DeliveryError, 'unexpected_group_pagination'):
            delivery.group_contains(self.api, APPLE_BUILD)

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


if __name__ == '__main__':
    unittest.main()
