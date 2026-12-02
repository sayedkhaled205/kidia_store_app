"""Read the already uploaded Apple build. No publish, patch or association path."""
import json,os,re
from pathlib import Path
from distribute_testflight363 import (APP,BUNDLE,BUILD,VERSION,GROUP,GROUP_NAME,AppleAPI,DeliveryError,
    builds,exact_build,exclusive_json,group_contains,preflight,require,sdk_credentials)
APPLE_BUILD='010ee4d0-d416-437d-b6c0-03c025803f04'
class ReadOnlyAPI:
    def __init__(self,api):self.api=api
    def request(self,method,path,parameters=None,body=None):
        require(method=='GET' and body is None,'inspection_write_refused')
        return self.api.request(method,path,parameters)
def inspect(environment,api):
    require(environment.get('EXPECTED_APPLE_BUILD_ID')==APPLE_BUILD,'inspection_build_pin')
    checksum=environment.get('SIGNED_IPA_SHA256','')
    require(re.fullmatch(r'[a-f0-9]{64}',checksum) is not None,'inspection_ipa_hash')
    api=ReadOnlyAPI(api);preflight(api)
    row=exact_build(builds(api));require(row and row['id']==APPLE_BUILD,'inspection_existing_build')
    detail=api.request('GET','/builds/'+APPLE_BUILD+'/buildBetaDetail').get('data',{})
    require(detail.get('type')=='buildBetaDetails','inspection_beta_detail')
    attrs=row['attributes'];beta=detail.get('attributes',{});enc=attrs.get('usesNonExemptEncryption')
    require(enc is None or type(enc) is bool,'inspection_encryption_shape')
    for key in ('internalBuildState','externalBuildState'):
        require(isinstance(beta.get(key),str) and re.fullmatch(r'[A-Z_]{1,80}',beta[key]),'inspection_beta_state')
    present=group_contains(api,APPLE_BUILD)
    return {'app_id':APP,'bundle_id':BUNDLE,'build_number':BUILD,'version':VERSION,'apple_build_id':APPLE_BUILD,
        'group_id':GROUP,'group_name':GROUP_NAME,'internal_group':True,'ipa_sha256':checksum,
        'processing_state':attrs['processingState'],'internal_build_state':beta['internalBuildState'],
        'external_build_state':beta['externalBuildState'],'uses_non_exempt_encryption':enc,'expired':attrs['expired'],
        'group_association_verified':present,'testflight_group_confirmed':present and beta['internalBuildState']=='IN_BETA_TESTING',
        'apple_writes':0,'upload_attempts':0,'rebuild':False,'app_review_submission':False,'beta_review_submission':False}
def main():
    require(os.environ.get('EXPECTED_APPLE_BUILD_ID')==APPLE_BUILD,'inspection_build_pin')
    result=inspect(os.environ,AppleAPI(sdk_credentials()))
    target=Path('build/testflight363-inspection');target.mkdir(parents=True,exist_ok=True)
    exclusive_json(target/'inspection-result.json',result)
    return result
if __name__=='__main__':
    try:print(json.dumps(main(),sort_keys=True))
    except Exception as error:
        code=str(error) if isinstance(error,DeliveryError) else 'unexpected_'+type(error).__name__
        raise SystemExit('Apple inspection stopped: '+code) from None
