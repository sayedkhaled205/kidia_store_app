"""Offline tests. All hostname resolution and HTTPS responses are local fakes."""

import base64
from email.message import Message
import hashlib
import json
from pathlib import Path
import socket
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_home_artwork as artwork

ORIGIN = "https://shop.example"
PREFIX = ORIGIN + "/wp-content/uploads/2026/12/"
PHOTO = base64.b64decode("UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA")
NOW = 1900000000000
# Grayscale JPEG fixture with 96 all-zero 8x8 blocks and one-bit DC/AC codes.
HUFFMAN = b"\x01" + bytes(16)
JPEG = (b"\xff\xd8\xff\xdb\x00\x43\x00" + b"\x01"*64
        + b"\xff\xc0\x00\x0b\x08\x00\x08\x03\x00\x01\x01\x11\x00"
        + b"\xff\xc4\x00\x26\x00" + HUFFMAN + b"\x10" + HUFFMAN
        + b"\xff\xda\x00\x08\x01\x01\x00\x00\x3f\x00" + bytes(24) + b"\xff\xd9")


def address(ip):
    return (socket.AF_INET6 if ":" in ip else socket.AF_INET, socket.SOCK_STREAM, 6, "", (ip, 443))


def block(kind, *names):
    items = [{"image_url": PREFIX + name + ".webp"} for name in names]
    return {"enabled": True, "type": kind, "data": {"items": items, **items[0]}}


def design():
    return {"store_origin": ORIGIN, "platform": "woocommerce", "home": {"blocks": [
        {**block("hero_slider", "off"), "enabled": False},
        block("quick_links", "a", "b", "c", "d", "excess"),
        block("hero_slider", "hero", "slide2"),
        block("image_banner", "banner"),
        {"enabled": True, "catalog_query": {"kind": "products", "mode": "latest"}},
        block("image_banner", "late"),
    ]}}


def newest():
    doc = design()
    doc["home"]["blocks"] = [{"type": "product_grid", "enabled": True,
                              "data": {"limit": "all", "catalog_settings": {"products_per_page": "12"}},
                              "catalog_query": {"kind": "products", "mode": "latest",
                                                "sort": "newest", "limit": 8}}]
    return doc


def products(*srcsets):
    return Response(mime="application/json", body=json.dumps([
        {"id": 91827, "images": [{"srcset": srcset}, {"srcset": PREFIX+"gallery.jpg 768w"}]}
        for srcset in srcsets
    ]).encode())


class Response:
    def __init__(self, status=200, mime="image/webp", control="public, max-age=100", age="7", body=PHOTO):
        self.headers = Message()
        self.headers["Content-Type"] = mime
        self.headers["Cache-Control"] = control
        self.headers["Age"] = age
        self.status = status
        self.body = body
        self.length = len(body)

    def __enter__(self):
        return self

    def __exit__(self, *args):
        pass

    def read(self, limit):
        return self.body[:limit]

    def isclosed(self):
        return True


class ArtworkTest(unittest.TestCase):
    def test_approved_logo_uses_exact_key_and_public_path(self):
        url = PREFIX + "website_logo.jpg#wm=0,0,1,1,2"
        doc = design()
        doc["home"]["blocks"] = []
        settings = {"logo_url": url}
        doc["pages"] = {"home": {"header": {"settings": settings}}}
        self.get.return_value = Response(mime="image/jpeg", body=JPEG)
        result = artwork.prepare_assets(doc, ORIGIN, self.out)
        self.assertEqual(set(result), {url})
        self.assertEqual((self.out/result[url]["file"]).read_bytes(), JPEG)
        self.client.return_value.request.assert_called_once_with(
            "GET", "/wp-content/uploads/2026/12/website_logo.jpg", headers={"Accept":"image/jpeg"})
        for bad in (url.replace(ORIGIN, ORIGIN+".evil"), url.replace("#", "?token=123#"),
                    url.replace("wm=0", "auth=0"), url.replace("website_logo", "../logo")):
            settings["logo_url"] = bad
            self.assertIsNone(artwork.wordmark_url(doc, ORIGIN))

    def test_unrelated_file_is_not_removed_or_packaged(self):
        self.out.mkdir()
        other = self.out/("a"*64 + ".webp")
        other.write_bytes(b'other')
        with self.assertRaises(ValueError):
            artwork.prepare_assets(None, ORIGIN, self.out)
        self.assertTrue(other.is_file())

    def test_reused_build_folder_does_not_leak_between_stores(self):
        self.out.mkdir()
        old = self.out / (artwork.hashlib.sha256(PHOTO).hexdigest() + ".webp")
        old.write_bytes(PHOTO)
        (self.out/"manifest.json").write_text('{"old":true}')
        self.assertEqual(artwork.prepare_assets(None, ORIGIN, self.out), {})
        self.assertFalse(old.exists())
        self.assertEqual(json.loads((self.out/"manifest.json").read_bytes()), {})
        self.assertEqual(artwork.prepare_assets(design(), ORIGIN + "/shop", self.out), {})
        self.dns.assert_not_called()

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.out = self.folder / "output"
        self.dns = self.stub(artwork.socket, "getaddrinfo", [address("8.8.8.8")])
        self.client = self.stub(artwork, "ArtworkConnection")
        self.get = self.client.return_value.getresponse
        self.get.return_value = Response()
        self.stub(artwork.time, "time_ns", NOW * 1_000_000)

    def stub(self, obj, name, *value):
        fake = patch.object(obj, name)
        self.addCleanup(fake.stop)
        mock = fake.start()
        if value:
            mock.return_value = value[0]
        return mock

    def test_cli_formats_and_exact_lifetime(self):
        doc = design()
        raw = json.dumps(doc)
        enc = base64.b64encode(raw.encode()).decode()
        source = self.folder / "source.json"
        for obj in (doc, {"bundle": raw}, {"bundle": enc}, {"APP_DESIGN_BUNDLE": enc}):
            source.write_text(json.dumps(obj))
            self.assertEqual(artwork.read_design(source), doc)
        with patch.object(sys, "argv", ["builder", "--bundle-file", str(source),
                                          "--store-origin", ORIGIN, "--output", str(self.out)]):
            artwork.main()
        manifest = json.loads((self.out / "manifest.json").read_bytes())
        filename = hashlib.sha256(PHOTO).hexdigest() + ".webp"
        self.assertEqual((self.out / filename).read_bytes(), PHOTO)
        self.assertEqual(manifest, {PREFIX + key + ".webp": {"file": filename, "validUntil": NOW+93000}
                                    for key in ["a", "b", "c", "d", "hero", "banner"]})
        self.assertEqual(self.dns.call_count, 1)
        self.assertEqual(self.client.call_count, 6)
        for call in self.client.return_value.request.call_args_list:
            self.assertEqual(call.args[0], "GET")
            self.assertEqual(call.kwargs["headers"], {"Accept": "image/webp"})

    def test_invalid_origins_and_paths_never_contact_hosts(self):
        for origin in ("http://shop.example", ORIGIN + "/", ORIGIN+"@other.example",
                       ORIGIN+":444", "https://user:pass@shop.example", ORIGIN+"?q"):
            with self.assertRaises(ValueError):
                artwork.build({**design(), "store_origin": origin}, origin, self.out)
        for doc in ({**design(), "platform": "other"}, {**design(), "store_origin": "https://other.example"}):
            with self.assertRaises(ValueError):
                artwork.build(doc, ORIGIN, self.out)
        for url in (PREFIX+"photo.webp?x", PREFIX+"photo.webp#x", PREFIX+"../x.webp",
                    PREFIX+"%2e%2e/x.webp", PREFIX+"x.jpg", PREFIX+"..\\x.webp",
                    PREFIX.replace("shop", "other")+"x.webp", ORIGIN+"/secret.webp",
                    ORIGIN+"@other.example/wp-content/uploads/x.webp"):
            doc = design()
            doc["home"]["blocks"] = [{"enabled": True, "type": "image_banner", "data": {"image_url": url}}]
            self.assertEqual(artwork.build(doc, ORIGIN, self.out), {})
        self.dns.assert_not_called()
        self.client.assert_not_called()

    def test_dns_rejected_or_unavailable(self):
        for ip in ("127.0.0.1", "10.0.0.1", "169.254.169.254", "192.168.1.1", "::1", "::ffff:127.0.0.1", "fc00::1"):
            self.dns.return_value = [address("8.8.8.8"), address(ip)]
            with self.assertRaises(ValueError):
                artwork.build(design(), ORIGIN, self.out)
        self.dns.side_effect = socket.gaierror()
        self.assertEqual(artwork.build(design(), ORIGIN, self.out), {})
        self.client.assert_not_called()

    def test_cache_control_exclusions(self):
        for control in ("no-cache", "no-store", "PRIVATE", 'Private="Cookie"', 'no-cache="field"'):
            self.assertEqual(artwork.lifetime(Response(control="public, max-age=99, "+control).headers), 0)
        for args in ({"control": ""}, {"control": "max-age=0"}, {"control":"max-age=3,max-age=4"},
                     {"age":"-4"}, {"age":"100"}, {"age":"999"}):
            self.assertEqual(artwork.lifetime(Response(**args).headers), 0)
        self.assertEqual(artwork.lifetime(Response(control="max-age=99999").headers), 14400)

    def test_no_redirect_or_bad_mime_or_bad_webp_or_oversize(self):
        self.get.side_effect = [Response(status=302), Response(mime="image/png"), Response(body=b"invalid"),
                                Response(body=PHOTO[:-1]), Response(body=b"x"*200001), TimeoutError()]
        self.assertEqual(artwork.build(design(), ORIGIN, self.out), {})
        self.assertEqual(self.client.call_count, 6)
        self.assertEqual({p.name for p in self.out.iterdir()}, {"manifest.json", "covers.json"})

    def test_download_total_budget_and_fail_soft(self):
        body = PHOTO + b"EXIF" + (200000-len(PHOTO)-8).to_bytes(4, "little") + bytes(200000-len(PHOTO)-8)
        body = body[:4] + (len(body)-8).to_bytes(4, "little") + body[8:]
        self.get.side_effect = [OSError("unavailable")] + [Response(body=body)]*3
        result = artwork.build(design(), ORIGIN, self.out)
        self.assertEqual(len(result), 3)
        self.assertEqual(self.client.call_count, 4)

    def test_exact_covers_without_catalog_or_gallery_data(self):
        a = PREFIX + "first-768x768.jpg"
        b = PREFIX + "لون_1-768x768.jpeg"
        normalized = PREFIX + "%D9%84%D9%88%D9%86_1-768x768.jpeg"
        self.get.side_effect = [
            products(PREFIX+"small.jpg 300w, "+a+" 768w", b+" 768w", PREFIX+"other.jpg 768w"),
            Response(mime="image/jpeg", body=JPEG),
            Response(mime="image/jpeg", body=JPEG, control="max-age=99999"),
        ]
        doc = newest()
        doc["home"]["blocks"].insert(0, {**doc["home"]["blocks"][0], "enabled": False})
        self.assertEqual(artwork.prepare_assets(doc, ORIGIN, self.out), {})
        name = hashlib.sha256(JPEG).hexdigest() + ".jpg"
        self.assertEqual(json.loads((self.out/"covers.json").read_bytes()), {
            a: {"file": name, "validUntil": NOW+93000},
            normalized: {"file": name, "validUntil": NOW+14400000},
        })
        self.assertEqual(artwork.cover_url(normalized+" 768w", ORIGIN), normalized)
        self.assertEqual((self.out/name).read_bytes(), JPEG)
        self.assertEqual({p.name for p in self.out.iterdir()}, {"covers.json", "manifest.json", name})
        calls = self.client.return_value.request.call_args_list
        self.assertEqual(len(calls), 3)
        self.assertEqual(calls[0].args, ("GET", "/wp-json/wc/store/v1/products?"
                                         "page=1&per_page=12&orderby=date&order=desc"
                                         "&_fields=id%2Cname%2Cprices%2Cimages%2Cis_in_stock"
                                         "%2Caverage_rating%2Creview_count%2Cbrands%2Cextensions"))
        self.assertEqual(calls[0].kwargs["headers"], {
            "Accept": "application/json", "X-MobiShop-Channel": "mobile",
            "Cache-Control": "no-cache, no-store, must-revalidate", "Pragma": "no-cache",
        })
        self.assertEqual(calls[2].args, ("GET", normalized[len(ORIGIN):]))
        self.dns.assert_called_once()
        # A new first section invalidates cached artwork even if a later grid qualifies.
        doc["home"]["blocks"].insert(0, {"enabled": True, "type": "product_grid",
                                         "catalog_query": {"kind": "products", "mode": "on_sale"}})
        artwork.prepare_assets(doc, ORIGIN, self.out)
        self.assertFalse((self.out/name).exists())
        self.assertEqual(json.loads((self.out/"covers.json").read_bytes()), {})
        self.dns.assert_called_once()

    def test_matching_page_size_and_grid_limits(self):
        for data, expected in (
                ({}, 8),
                ({"limit": "all"}, 8),
                ({"catalog_settings": {"products_per_page": 24}}, 8),
                ({"limit": "all", "catalog_settings": {"products_per_page": 24}}, 24),
                ({"limit": "5", "catalog_settings": {"products_per_page": "12"}}, 5),
                ({"limit": "all", "catalog_settings": {"products_per_page": 1}}, 1)):
            with self.subTest(data=data):
                doc = newest()
                doc["home"]["blocks"][0]["data"] = data
                self.get.return_value = products()
                artwork.prepare_assets(doc, ORIGIN, self.out)
                self.assertIn(f"?page=1&per_page={expected}&", self.client.return_value.request.call_args.args[1])

    def test_skip_extra_filters_invalid_sizes_and_large_pages(self):
        for key, value in (("brand_id", 3), ("limit", True), ("limit", 101),
                           ("limit", 0), ("limit", "12"), ("limit", None)):
            doc = newest()
            doc["home"]["blocks"][0]["catalog_query"][key] = value
            artwork.prepare_assets(doc, ORIGIN, self.out)
        for size in (0, -1, "25", 100):
            doc = newest()
            doc["home"]["blocks"][0]["data"]["catalog_settings"]["products_per_page"] = size
            artwork.prepare_assets(doc, ORIGIN, self.out)
        self.dns.assert_not_called()
        self.client.assert_not_called()

    def test_full_page_keeps_only_first_two_public_cover_keys_and_refreshes(self):
        names = [PREFIX + str(i) + ".jpg" for i in range(12)]
        for urls in (names, names[::-1]):
            rows = [{"name": "private-to-response", "prices": {"price": "1234"},
                     "images": [{"srcset": url + " 768w"}], "extensions": {"extra": "x"*12000}}
                    for url in urls]
            self.get.side_effect = [
                Response(mime="application/json", body=json.dumps(rows).encode()),
                Response(mime="image/jpeg", body=JPEG), Response(mime="image/jpeg", body=JPEG)]
            artwork.prepare_assets(newest(), ORIGIN, self.out)
            covers = json.loads((self.out/"covers.json").read_bytes())
            self.assertEqual(set(covers), set(urls[:2]))
            self.assertTrue(all(set(record) == {"file", "validUntil"} for record in covers.values()))
            self.assertEqual({p.name for p in self.out.iterdir()},
                             {"manifest.json", "covers.json", hashlib.sha256(JPEG).hexdigest()+".jpg"})
        self.assertEqual(self.client.call_count, 6)

    def test_no_lookup_for_disabled_manual_unsupported_or_changed_sort(self):
        for key, value in (("enabled", False), ("type", "product_carousel"),
                           ("mode", "ids"), ("mode", "category"), ("sort", "price")):
            doc = newest()
            first = doc["home"]["blocks"][0]
            target = first if key in first else first["catalog_query"]
            target[key] = value
            artwork.prepare_assets(doc, ORIGIN, self.out)
        self.dns.assert_not_called()
        self.client.assert_not_called()

    def test_catalog_and_cover_failures_are_optional(self):
        for response in (TimeoutError(), Response(status=301), Response(mime="text/html"),
                         Response(mime="application/json", body=b"not-json"),
                         Response(mime="application/json", body=b"x"*(artwork.JSON_LIMIT+1)),
                         Response(mime="application/json", body=b'[{"images":[]},null]'),
                         products(*[PREFIX+"excess.jpg 768w"]*13),
                         products(PREFIX+"small.jpg 300w", PREFIX+"other.webp 768w")):
            self.get.side_effect = [response]
            artwork.prepare_assets(newest(), ORIGIN, self.out)
            self.assertEqual(json.loads((self.out/"covers.json").read_bytes()), {})
        for response in (Response(mime="image/jpeg", body=JPEG, status=302),
                         Response(mime="image/webp", body=JPEG),
                         Response(mime="image/jpeg", body=JPEG, control="private, max-age=99"),
                         Response(mime="image/jpeg", body=JPEG[:-3]),
                         Response(mime="image/jpeg", body=JPEG.replace(b"\x03\x00", b"\x02\x00")),
                         Response(mime="image/jpeg", body=JPEG[:-2]+bytes(150000)+JPEG[-2:])):
            self.get.side_effect = [products(PREFIX+"a.jpg 768w"), response]
            artwork.prepare_assets(newest(), ORIGIN, self.out)
            self.assertEqual(json.loads((self.out/"covers.json").read_bytes()), {})
        self.assertFalse(list(self.out.glob("*.jpg")))

    def test_no_untrusted_jpeg_paths_or_unrecognized_deletions(self):
        for url in ("https://other.example/wp-content/uploads/x.jpg", PREFIX+"x.jpg?q",
                    PREFIX+"x.jpg#x", PREFIX+"../x.jpg", PREFIX+"%2e%2e/x.jpg",
                    PREFIX+"x%252fy.jpg", ORIGIN+"@other.example/wp-content/uploads/x.jpg"):
            self.assertIsNone(artwork.cover_url(url+" 768w", ORIGIN))
        self.out.mkdir()
        foreign = self.out/("a"*64 + ".jpg")
        foreign.write_bytes(JPEG)
        with self.assertRaises(ValueError):
            artwork.prepare_assets(None, ORIGIN, self.out)
        self.assertEqual(foreign.read_bytes(), JPEG)


if __name__ == "__main__":
    unittest.main()
