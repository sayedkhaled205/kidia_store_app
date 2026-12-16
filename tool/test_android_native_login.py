"""Offline fixtures for the Android Facebook APK guard. No Android SDK or server required."""
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

from android_native_login import verify_facebook


APK = Path('build/app release.apk')
AAPT = Path('Android Tools/aapt')
SETTINGS = {'app_id': '12345678', 'client_token': 'synthetic-public-value'}
TRUE = '(type 0x12)0xffffffff'
FALSE = '(type 0x12)0x0'
ACTIVITY = f'''      E: activity (line=104)
        A: android:name(0x01010003)="com.facebook.FacebookActivity" (Raw: "com.facebook.FacebookActivity")
        A: android:enabled(0x0101000e)={TRUE}
        A: android:exported(0x01010010)={FALSE}
'''
MANIFEST = f'''  E: manifest (line=2)
    E: application (line=59)
      E: meta-data (line=88)
        A: android:name(0x01010003)="com.facebook.sdk.ApplicationId"
        A: android:value(0x01010024)=@0x7f100064
      E: meta-data (line=91)
        A: android:name(0x01010003)="com.facebook.sdk.ClientToken"
        A: android:value(0x01010024)=@0x7f100065
      E: meta-data (line=94)
        A: android:name(0x01010003)="com.facebook.sdk.AutoInitEnabled"
        A: android:value(0x01010024)={TRUE}
{ACTIVITY}      E: activity (line=110)
        A: android:name(0x01010003)="com.facebook.CustomTabActivity"
        A: android:enabled(0x0101000e)={TRUE}
'''
RESOURCES = '''      spec resource 0x7f100064 example.test:string/facebook_app_id: flags=0x00000000
      config (default):
        resource 0x7f100064 example.test:string/facebook_app_id: t=0x03 d=0x00000141
          (string8) "12345678"
        resource 0x7f100065 example.test:string/facebook_client_token: t=0x03 d=0x0000016f
          (string16) "synthetic-public-value"
'''


class AndroidNativeLoginTest(unittest.TestCase):
    def verify(self, xml=MANIFEST, resources=RESOURCES, expected=SETTINGS):
        def dump(cmd, **kwargs):
            self.assertTrue(kwargs['check'])
            self.assertTrue(kwargs['capture_output'])
            if cmd == [str(AAPT), 'dump', 'xmltree', str(APK), 'AndroidManifest.xml']:
                return subprocess.CompletedProcess(cmd, 0, stdout=xml)
            self.assertEqual(cmd, [str(AAPT), 'dump', '--values', 'resources', str(APK)])
            return subprocess.CompletedProcess(cmd, 0, stdout=resources)

        with patch('android_native_login.subprocess.run', side_effect=dump):
            return verify_facebook(APK, AAPT, expected)

    def test_matches_manifest_and_public_strings(self):
        self.assertIs(self.verify(), True)
        self.assertIs(self.verify(MANIFEST.replace('\n', '\r\n'), RESOURCES + RESOURCES), True)

    def test_native_activity_and_auto_init_must_both_be_enabled(self):
        for xml in (MANIFEST.replace(ACTIVITY, ACTIVITY.replace(TRUE, FALSE)),
                    MANIFEST.replace(TRUE, FALSE, 1),
                    MANIFEST.replace(ACTIVITY, ''),
                    MANIFEST + ACTIVITY,
                    MANIFEST.replace('AutoInitEnabled', 'OtherFlag')):
            with self.subTest(xml=xml), self.assertRaises(ValueError):
                self.verify(xml)

    def test_nested_activity_metadata_cannot_enable_auto_init(self):
        start = MANIFEST.index('      E: meta-data (line=94)')
        end = MANIFEST.index(ACTIVITY)
        nested = ''.join('  ' + line for line in MANIFEST[start:end].splitlines(keepends=True))
        xml = MANIFEST[:start] + ACTIVITY.replace('FacebookActivity', 'OtherActivity') + nested + MANIFEST[end:]
        with self.assertRaises(ValueError):
            self.verify(xml)

    def test_metadata_must_reference_the_right_resources(self):
        for ref in ('@0x7f100065', '@0x7f100099', '"12345678"'):
            with self.subTest(ref=ref), self.assertRaises(ValueError):
                self.verify(MANIFEST.replace('@0x7f100064', ref))

    def test_missing_wrong_or_overridden_values_are_rejected_and_masked(self):
        for data in (RESOURCES.replace('12345678', '87654321'),
                     RESOURCES.replace('synthetic-public-value', 'wrong-public-value'),
                     RESOURCES + RESOURCES.replace('12345678', '87654321'),
                     RESOURCES.split('(string16)')[0].strip(),
                     RESOURCES.split('config')[0]):
            with self.assertRaises(ValueError) as error:
                self.verify(resources=data)
            for marker in (*SETTINGS.values(), '87654321', 'wrong-public-value'):
                self.assertNotIn(marker, str(error.exception))

    def test_empty_or_partial_settings_fail_closed(self):
        for expected in (None, {}, {'app_id': '12345678'}, dict(SETTINGS, client_token='')):
            with self.assertRaises(ValueError):
                self.verify(expected=expected)

    def test_aapt_failure_does_not_expose_its_output(self):
        for failure in (subprocess.CalledProcessError(1, ['aapt'], stderr='private'),
                        subprocess.TimeoutExpired(['aapt'], 1, output='private'), OSError('private')):
            with patch('android_native_login.subprocess.run', side_effect=failure):
                with self.assertRaises(ValueError) as error:
                    verify_facebook(APK, AAPT, SETTINGS)
                self.assertNotIn('private', str(error.exception))


if __name__ == '__main__':
    unittest.main()
