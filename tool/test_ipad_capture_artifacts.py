"""Offline tests of the iPad capture gates. No simulator or network access required."""
import struct
import unittest

from ipad_capture_artifacts import (
    CAPTURES, DESIGN_SHA, SOURCE_BASELINE, TARGET_SIZE, check_design,
    check_report, png_size, select, source_hash,
)


def _png(width, height):
    return b'\x89PNG\r\n\x1a\n' + b'\x00' * 4 + b'IHDR' + struct.pack('>II', width, height)


class SelectTests(unittest.TestCase):
    def test_rejects_wrong_model_on_right_runtime(self):
        data = {
            'devices': {
                'com.apple.CoreSimulator.SimRuntime.iOS-26-5': [
                    {'name': 'iPad Pro 13-inch (M4)', 'isAvailable': True, 'udid': 'a'},
                ]
            }
        }
        with self.assertRaises(ValueError):
            select(data)

    def test_rejects_right_model_on_wrong_runtime(self):
        data = {
            'devices': {
                'com.apple.CoreSimulator.SimRuntime.iOS-17-0': [
                    {'name': 'iPad Pro 13-inch (M5)', 'isAvailable': True, 'udid': 'a'},
                ]
            }
        }
        with self.assertRaises(ValueError):
            select(data)

    def test_rejects_unavailable_device(self):
        data = {
            'devices': {
                'com.apple.CoreSimulator.SimRuntime.iOS-26-5': [
                    {'name': 'iPad Pro 13-inch (M5)', 'isAvailable': False, 'udid': 'a'},
                ]
            }
        }
        with self.assertRaises(ValueError):
            select(data)

    def test_selects_exact_available_device(self):
        data = {
            'devices': {
                'com.apple.CoreSimulator.SimRuntime.iOS-26-5': [
                    {'name': 'iPad Pro 13-inch (M4)', 'isAvailable': True, 'udid': 'wrong'},
                    {'name': 'iPad Pro 13-inch (M5)', 'isAvailable': True, 'udid': 'right'},
                ]
            }
        }
        device = select(data)
        self.assertEqual(device['udid'], 'right')
        self.assertEqual(device['runtime'], 'com.apple.CoreSimulator.SimRuntime.iOS-26-5')
        self.assertEqual(device['expected_portrait_size'], list(TARGET_SIZE))


class PngSizeTests(unittest.TestCase):
    def test_accepts_exact_target_size(self):
        self.assertEqual(png_size(_png(*TARGET_SIZE)), TARGET_SIZE)

    def test_rejects_other_ipad_size(self):
        with self.assertRaises(ValueError):
            png_size(_png(2048, 2732))

    def test_rejects_non_png_bytes(self):
        with self.assertRaises(ValueError):
            png_size(b'not a png' + b'\x00' * 20)


class ProvenanceTests(unittest.TestCase):
    def test_overlay_excludes_only_the_qa_paths(self):
        main = b'100644 blob abc\tlib/main.dart\0'
        self.assertEqual(source_hash(main + b'100644 blob xyz\tcodemagic.yaml\0'), source_hash(main))
        self.assertNotEqual(source_hash(main + b'100644 blob xyz\ttool/app.py\0'), source_hash(main))
        self.assertNotEqual(source_hash(main), source_hash(main.replace(b'abc', b'def')))

    def test_wrong_design_revision_or_payload(self):
        for revision in [96, 170]:
            with self.assertRaises(ValueError):
                check_design(dict(revision=revision, bundle='e30=', sha256=DESIGN_SHA))

    def test_capture_requires_complete_report(self):
        report = dict(source=SOURCE_BASELINE, build_source=452, published_design_revision=170,
                      data='live public endpoints', home_hero_loaded=True,
                      orders=0, payments=0, account_submissions=0)
        for name in CAPTURES:
            report[name] = dict(stable_frames=3, visible_decoded_images=4, visible_text_blocks=6)
        report[CAPTURES[-1]].update(visible_decoded_images=1, visible_text_blocks=0)
        check_report(report)
        for field, value in [('source', 'wrong'), ('published_design_revision', 96),
                             ('payments', 1), ('orders', 1), ('account_submissions', 1),
                             ('home_hero_loaded', False)]:
            with self.assertRaises(ValueError):
                check_report({**report, field: value})
        for field in ['stable_frames', 'visible_decoded_images', 'visible_text_blocks']:
            with self.assertRaises(ValueError):
                check_report({**report, CAPTURES[0]: {**report[CAPTURES[0]], field: 0}})

    def test_rejects_truncated_png(self):
        with self.assertRaises(ValueError):
            png_size(_png(*TARGET_SIZE)[:-1])


if __name__ == '__main__':
    unittest.main()
