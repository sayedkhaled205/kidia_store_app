"""Select verified Kidia clients only for the two new production listings."""
import os
from pathlib import Path
from prepare_app_measurement import build_defines, prepare as prepare_base, read_public, validate_config

ORIGIN = 'https://kidiastore.com'
APP = 'com.kidiastore.app'
PUSH = ORIGIN + '/wp-json/mobishop/v1/push/config'
DESIGN = 'https://api.woomobile.app/v1/app-design/6990b322-e396-46bb-a188-a1e472b6bf64'
OLD = {'android': ('app.woomobile.store.s6990b322e39646bba188a1e472b6bf64', '1:639793502497:android:d0a3108e9f86633c548660'),
       'ios': ('app.mobishop.d983d98ad8afd98ad8a7d8b3d8aad988d8b1', '1:639793502497:ios:421255c1b7155396548660')}
NEW = {'android': '1:639793502497:android:6711dd3777b36a42548660', 'ios': '1:639793502497:ios:d1635b812b68d018548660'}


def prepare(environment, root, fetch=read_public):
    env = dict(environment)
    for key, value in [('STORE_URL', ORIGIN), ('KIDIA_NATIVE_APP_ID', APP), ('PUSH_CONFIG_URL', PUSH)]:
        if env.get(key) != value:
            raise ValueError('Mismatched Kidia setting ' + key)
    if env.get('APP_DESIGN_UPDATE_URL') not in (DESIGN, '', None):
        raise ValueError('Unexpected design endpoint')
    env['APP_DESIGN_UPDATE_URL'] = DESIGN
    platforms = [(p, env.get(k)) for p, k in [('android','ANDROID_APPLICATION_ID'),('ios','IOS_BUNDLE_ID')] if env.get(k)]
    if len(platforms) != 1 or platforms[0][1] != APP:
        raise ValueError('Expected one verified Kidia listing')
    platform = platforms[0][0]
    query = '?platform=' + platform
    url = PUSH + query
    api = DESIGN.replace('/app-design/', '/app-integrations/') + query
    def scoped_fetch(endpoint):
        if endpoint != url:
            raise ValueError('Unexpected configuration request')
        push, config = fetch(url), fetch(api)
        legacy, old_id = OLD[platform]
        expected = config.get('native_application_id')
        if expected not in (legacy, APP) or not (push.get('enabled') is True and push.get('clientReady') is True):
            raise ValueError('Push registration unavailable or unexpected application')
        options = validate_config(config, push, store=ORIGIN, platform=platform, application_id=expected)
        if (not options or options['projectId'] != 'wm-kidiastoreco-81f8bc4c' or
                options['messagingSenderId'] != '639793502497' or
                options['appId'] != (NEW[platform] if expected == APP else old_id) or
                (platform == 'ios' and push['firebaseOptions'].get('iosBundleId') != expected)):
            raise ValueError('Unverified Kidia Firebase client')
        replacement = dict(options, appId=NEW[platform])
        if platform == 'ios':
            replacement['iosBundleId'] = APP
        responses[api] = dict(config, native_application_id=APP, firebase=replacement)
        return dict(push, firebaseOptions=replacement)
    responses = {}
    return prepare_base(env, root, fetch=lambda path: responses[path] if path in responses else scoped_fetch(path))


if __name__ == '__main__':
    info = prepare(os.environ, Path.cwd())
    print('Kidia Firebase clients confirmed:', ', '.join(info['platforms']))
