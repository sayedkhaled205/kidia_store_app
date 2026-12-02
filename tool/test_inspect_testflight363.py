import copy,unittest
from unittest.mock import patch
import inspect_testflight363 as m
from distribute_testflight363 import DeliveryError
class API:
    def request(self,method,path,parameters=None):
        if method!='GET':raise AssertionError('write')
        return {'data':{'type':'buildBetaDetails','attributes':{'internalBuildState':'MISSING_EXPORT_COMPLIANCE','externalBuildState':'MISSING_EXPORT_COMPLIANCE'}}}
class Tests(unittest.TestCase):
    def setUp(self):
        self.env={'EXPECTED_APPLE_BUILD_ID':m.APPLE_BUILD,'SIGNED_IPA_SHA256':'a'*64}
        self.row={'id':m.APPLE_BUILD,'attributes':{'processingState':'VALID','usesNonExemptEncryption':None,'expired':False}}
    def run_case(self,row=None):
        with patch.object(m,'preflight'),patch.object(m,'builds'),patch.object(m,'exact_build',return_value=row or self.row),patch.object(m,'group_contains',return_value=False):
            return m.inspect(self.env,API())
    def test_missing_compliance_is_reported_without_mutation(self):
        r=self.run_case();self.assertEqual(r['internal_build_state'],'MISSING_EXPORT_COMPLIANCE');self.assertEqual(r['apple_writes'],0);self.assertFalse(r['testflight_group_confirmed'])
    def test_wrong_pin(self):
        self.env['EXPECTED_APPLE_BUILD_ID']='wrong'
        with self.assertRaisesRegex(DeliveryError,'pin'):self.run_case()
    def test_wrong_remote_build(self):
        row=copy.deepcopy(self.row);row['id']='wrong'
        with self.assertRaisesRegex(DeliveryError,'existing_build'):self.run_case(row)
    def test_wrong_hash(self):
        self.env['SIGNED_IPA_SHA256']='bad'
        with self.assertRaisesRegex(DeliveryError,'ipa_hash'):self.run_case()
    def test_bad_encryption(self):
        row=copy.deepcopy(self.row);row['attributes']['usesNonExemptEncryption']='false'
        with self.assertRaisesRegex(DeliveryError,'encryption_shape'):self.run_case(row)
    def test_all_writes_are_refused(self):
        for method in ('POST','PATCH','PUT','DELETE'):
            with self.subTest(method=method),self.assertRaisesRegex(DeliveryError,'write_refused'):m.ReadOnlyAPI(API()).request(method,'/builds')
        with self.assertRaisesRegex(DeliveryError,'write_refused'):m.ReadOnlyAPI(API()).request('GET','/builds',body={})
if __name__=='__main__':unittest.main()
