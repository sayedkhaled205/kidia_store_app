"""Offline tests of the iPhone capture gates. No simulator or network access required."""
import os
from pathlib import Path
import struct
import unittest
from unittest.mock import patch

from ipad_capture_artifacts import (
    CAPTURES, DESIGN_SHA, SOURCE_BASELINE, check_design,
    check_report, package, png_size, select, source_hash,
)


RUNTIME = 'com.apple.CoreSimulator.SimRuntime.iOS-26-5'
CASES = [
    ('medium', 'iPhone 17 Pro', 'iPhone 16 Pro', (1206, 2622)),
    ('large', 'iPhone 17 Pro Max', 'iPhone 16 Pro Max', (1320, 2868)),
]


def _device(model, available=True):
    return dict(name=model, isAvailable=available, udid=model + '-id')


def _png(width, height):
    return b'\x89PNG\r\n\x1a\n' + b'\x00' * 4 + b'IHDR' + struct.pack('>II', width, height)


class SelectTests(unittest.TestCase):
    def test_form_required_for_both_actions(self):
        for values in [{}, {'TARGET_FORM': ''}, {'TARGET_FORM': 'small'}]:
            with self.subTest(values=values), patch.dict(os.environ, values, clear=True):
                with self.assertRaisesRegex(ValueError, 'TARGET_FORM'):
                    select({'devices': {}})
                with self.assertRaisesRegex(ValueError, 'TARGET_FORM'):
                    package(Path('unused'))

    def test_prefers_17_even_if_16_is_listed_first(self):
        for form, primary, fallback, size in CASES:
            with self.subTest(form=form), patch.dict(os.environ, TARGET_FORM=form):
                devices = [_device(fallback), _device(primary)]
                device = select({'devices': {RUNTIME: devices}})
                self.assertEqual(device['udid'], primary + '-id')
                self.assertEqual(device['runtime'], RUNTIME)
                self.assertEqual(device['expected_portrait_size'], list(size))

    def test_uses_16_when_17_unavailable_or_missing(self):
        for form, primary, fallback, size in CASES:
            for others in [[], [_device(primary, False)]]:
                with self.subTest(form=form, others=others), patch.dict(os.environ, TARGET_FORM=form):
                    device = select({'devices': {RUNTIME: others + [_device(fallback)]}})
                    self.assertEqual(device['udid'], fallback + '-id')
                    self.assertEqual(device['expected_portrait_size'], list(size))

    def test_rejects_wrong_model_runtime_and_unavailable_devices(self):
        for form, primary, fallback, _ in CASES:
            with self.subTest(form=form), patch.dict(os.environ, TARGET_FORM=form):
                wrong = [_device(model) for other, a, b, _ in CASES if other != form for model in (a, b)]
                for devices in [
                    {RUNTIME: wrong + [_device('iPhone 17'), _device('iPad Pro 13-inch (M5)')]},
                    {'com.apple.CoreSimulator.SimRuntime.iOS-26-4': [_device(primary), _device(fallback)]},
                    {RUNTIME: [_device(primary, False), _device(fallback, False)]},
                ]:
                    with self.assertRaises(ValueError):
                        select({'devices': devices})


class PngSizeTests(unittest.TestCase):
    def test_accepts_only_exact_portrait_for_selected_form(self):
        for form, primary, _, size in CASES:
            with self.subTest(form=form), patch.dict(os.environ, TARGET_FORM=form):
                device = select({'devices': {RUNTIME: [_device(primary)]}})
                expected = tuple(device['expected_portrait_size'])
                self.assertEqual(png_size(_png(*size), expected), size)
                wrong_sizes = [s for f, _, _, s in CASES if f != form]
                for wrong in wrong_sizes + [(2048, 2732), (2064, 2752), size[::-1]]:
                    with self.assertRaises(ValueError):
                        png_size(_png(*wrong), expected)

    def test_rejects_non_png_bytes(self):
        for _, _, _, size in CASES:
            with self.assertRaises(ValueError):
                png_size(b'not a png' + b'\x00' * 20, size)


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
        for _, _, _, size in CASES:
            with self.assertRaises(ValueError):
                png_size(_png(*size)[:-1], size)


if __name__ == '__main__':
    unittest.main()
