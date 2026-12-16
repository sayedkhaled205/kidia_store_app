"""Bundle short-lived, same-store Home artwork without storing catalog data."""

import argparse
import base64
import hashlib
import http.client
import ipaddress
import json
import os
from pathlib import Path
import re
import socket
import ssl
import tempfile
import time
from urllib.parse import quote, unquote, urlsplit

FILE_LIMIT = 200_000
TOTAL_LIMIT = 600_000
COVER_LIMIT = 150_000
COVERS_TOTAL = 300_000
# Match the public launch page, including its projection and cache key. An
# images-only request for two rows may return a different cached listing.
JSON_LIMIT = 512 * 1024
LAUNCH_PATH = ("/wp-json/wc/store/v1/products?page=1&per_page={size}&orderby=date&order=desc"
               "&_fields=id%2Cname%2Cprices%2Cimages%2Cis_in_stock%2Caverage_rating"
               "%2Creview_count%2Cbrands%2Cextensions")
MAX_AGE = 4 * 3600
UPLOAD = re.compile(r"/wp-content/uploads/(?:[\w-][\w.-]*/)*[\w-][\w.-]*\.webp", re.ASCII)
JPEG_PATH = re.compile(r"/wp-content/uploads/(?:[\w-][\w.-]*/)*[\w-][\w.-]*\.(?i:jpe?g)")


def read_design(path):
    if path.stat().st_size > 16_000_000:
        raise ValueError("Design too large")
    data = json.loads(path.read_bytes())
    if isinstance(data, dict):
        data = data.get("bundle", data.get("APP_DESIGN_BUNDLE", data))
    if isinstance(data, str):
        data = data.strip()
        if not data.startswith("{"):
            data = base64.b64decode(data, validate=True)
        data = json.loads(data)
    if not isinstance(data, dict):
        raise ValueError("Missing design")
    return data


def checked_host(design, origin):
    if design.get("platform") != "woocommerce" or design.get("store_origin") != origin:
        raise ValueError("Expected the configured WooCommerce store origin")
    parsed = urlsplit(origin)
    host = parsed.hostname or ""
    if (not host or origin not in ("https://" + host, "https://" + host + ":443")
            or len(host) > 253 or not all(
                re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", part)
                for part in host.split("."))):
        raise ValueError("Invalid HTTPS origin")
    return host


def artwork_urls(design, origin):
    hero = banner = None
    links = []
    for block in design["home"]["blocks"]:
        if not isinstance(block, dict) or block.get("enabled") is not True:
            continue
        query = block.get("catalog_query")
        if isinstance(query, dict) and query.get("kind") == "products" and query.get("mode") != "ids":
            break
        if "catalog_query" in block:
            continue
        data = block.get("data")
        if not isinstance(data, dict):
            continue
        items = data.get("items")
        if block.get("type") == "image_banner" and banner is None:
            banner = data.get("image_url")
        elif isinstance(items, list):
            if block.get("type") == "hero_slider" and hero is None and items:
                hero = items[0].get("image_url") if isinstance(items[0], dict) else None
            elif block.get("type") == "quick_links":
                links.extend(item.get("image_url") for item in items[:4-len(links)] if isinstance(item, dict))
    # Match the full original string. No credential, port, query, fragment,
    # percent escape, dot segment or host substitution can pass this allowlist.
    urls = [url for url in [hero, *links, banner]
            if isinstance(url, str) and len(url) <= 2048 and url.startswith(origin)
            and UPLOAD.fullmatch(url[len(origin):])]
    return list(dict.fromkeys(urls))


def page_number(value, fallback=None):
    if type(value) is int:
        return value
    if isinstance(value, str) and re.fullmatch(r"[+-]?[0-9]{1,10}", value):
        return int(value)
    return fallback


def cover_page_size(design):
    # Mirror nativeHomePageSize. Only the first enabled, unfiltered newest
    # grid may supply covers. Never silently move on to a later section.
    for block in design["home"]["blocks"]:
        if not isinstance(block, dict) or block.get("enabled") is not True:
            continue
        query = block.get("catalog_query")
        if not isinstance(query, dict) or query.get("kind") != "products":
            continue
        data = block.get("data")
        size = query.get("limit")
        if (block.get("type") != "product_grid" or query.get("mode") != "latest"
                or query.get("sort") != "newest" or set(query) != {"kind", "mode", "sort", "limit"}
                or not isinstance(data, dict) or type(size) is not int or not 1 <= size <= 100):
            return None
        settings = data.get("catalog_settings")
        limit = data.get("limit")
        if isinstance(settings, dict) or limit == "all":
            if isinstance(settings, dict):
                size = page_number(settings.get("products_per_page"), size)
            cap = 100 if limit == "all" else 8 if limit is None else page_number(limit)
            if cap is None:
                return None
            size = min(size, cap)
        return size if 1 <= size <= 24 else None
    return None


def cover_url(srcset, origin):
    if not isinstance(srcset, str):
        return None
    for candidate in srcset.split(","):
        parts = candidate.split()
        if len(parts) != 2 or parts[1] != "768w":
            continue
        url = parts[0]
        if not url.startswith(origin) or len(url) > 2048:
            return None
        path = url[len(origin):]
        # Accept encoded UTF-8 names but no escaped ASCII delimiters, dot
        # segments, queries, credentials, fragments or nested escapes.
        if re.search(r"%(?![89A-Fa-f][0-9A-Fa-f])", path):
            return None
        try:
            decoded = unquote(path, errors="strict")
            if JPEG_PATH.fullmatch(decoded):
                canonical = origin + quote(decoded, safe="/")
                return canonical if len(canonical) <= 2048 else None
        except UnicodeError:
            pass
        return None
    return None


def cover_urls(host, origin, endpoint, size):
    connection = ArtworkConnection(host, endpoint)
    try:
        connection.request("GET", LAUNCH_PATH.format(size=size), headers={
            "Accept": "application/json", "X-MobiShop-Channel": "mobile",
            "Cache-Control": "no-cache, no-store, must-revalidate", "Pragma": "no-cache",
        })
        with connection.getresponse() as response:
            if (response.status != 200 or response.headers.get_content_type() != "application/json"
                    or response.headers.get("Content-Encoding", "identity").lower() != "identity"
                    or (response.length is not None and response.length > JSON_LIMIT)):
                return []
            body = response.read(JSON_LIMIT + 1)
            if len(body) > JSON_LIMIT or not response.isclosed():
                return []
    finally:
        connection.close()
    products = json.loads(body)
    if not isinstance(products, list) or len(products) > size:
        return []
    # The full page is transient. Persist only the two leading image assets,
    # keyed by exact URL for the next live listing to match.
    urls = []
    for product in products[:2]:
        images = product.get("images") if isinstance(product, dict) else None
        if isinstance(images, list) and images and isinstance(images[0], dict):
            url = cover_url(images[0].get("srcset"), origin)
            if url and url not in urls:
                urls.append(url)
    return urls


def public_endpoint(host):
    # Resolve once, reject mixed answers, and use the exact validated address.
    addresses = socket.getaddrinfo(host, 443, type=socket.SOCK_STREAM)
    if not addresses:
        raise ValueError("No public store address")
    for family, _, _, _, address in addresses:
        ip = ipaddress.ip_address(address[0])
        if (family not in (socket.AF_INET, socket.AF_INET6) or not ip.is_global
                or ip.is_multicast or ip.is_reserved or ip.is_loopback or ip.is_link_local
                or (ip.version == 6 and (ip.ipv4_mapped or ip.sixtofour or ip.teredo
                                        or ip in ipaddress.ip_network("64:ff9b::/96")))):
            raise ValueError("Non-public store address")
    return next((a for a in addresses if a[0] == socket.AF_INET), addresses[0])


class ArtworkConnection(http.client.HTTPSConnection):
    def __init__(self, host, endpoint):
        super().__init__(host, timeout=5, context=ssl.create_default_context())
        self.endpoint = endpoint

    def connect(self):
        family, kind, proto, _, address = self.endpoint
        with socket.socket(family, kind, proto) as sock:
            sock.settimeout(self.timeout)
            sock.connect(address)
            self.sock = self._context.wrap_socket(sock, server_hostname=self.host)


def lifetime(headers):
    directives = [part.strip().lower() for line in headers.get_all("Cache-Control", [])
                  for part in line.split(",")]
    if any(part.split("=", 1)[0].strip() in {"private", "no-cache", "no-store"} for part in directives):
        return 0
    ages = headers.get_all("Age", ["0"])
    limits = [part for part in directives if part.split("=", 1)[0].strip() == "max-age"]
    if len(ages) != 1 or len(limits) != 1 or not re.fullmatch(r"[0-9]{1,12}", ages[0].strip()):
        return 0
    seconds = re.fullmatch(r'max-age\s*=\s*("?)([0-9]{1,12})\1', limits[0])
    return max(0, min(MAX_AGE, int(seconds[2]) - int(ages[0]))) if seconds else 0


def valid_webp(raw):
    if (len(raw) < 25 or raw[:4] != b"RIFF" or raw[8:12] != b"WEBP"
            or int.from_bytes(raw[4:8], "little") != len(raw)-8):
        return False
    offset = 12
    image = False
    while offset + 8 <= len(raw):
        kind = raw[offset:offset+4]
        length = int.from_bytes(raw[offset+4:offset+8], "little")
        offset += 8
        if offset + length > len(raw):
            return False
        if kind == b"VP8 ":
            image = length >= 10 and raw[offset+3:offset+6] == b"\x9d\x01\x2a"
        elif kind == b"VP8L":
            image = length >= 5 and raw[offset] == 0x2F
        offset += length + length % 2
    return image and offset == len(raw)


def wordmark_url(design, origin):
    # The crop suffix identifies a particular published wordmark. Keep it in
    # the key but send only the allowlisted public JPEG path over HTTPS.
    node = design
    for key in ("pages", "home", "header", "settings", "logo_url"):
        node = node.get(key) if isinstance(node, dict) else None
    if not isinstance(node, str) or not node.startswith(origin) or len(node) > 2048:
        return None
    path, _, geometry = node[len(origin):].partition("#")
    if not path.isascii() or not JPEG_PATH.fullmatch(path):
        return None
    if not re.fullmatch(r"wm=[0-9]+(?:[.][0-9]+)?(?:,[0-9]+(?:[.][0-9]+)?){4}", geometry):
        return None
    return node


def valid_jpeg(raw, *, logo=False):
    # Confirm an actual 768-wide baseline or progressive frame followed by
    # a scan. APP and EXIF segments may contain unrelated thumbnail frames.
    if not raw.startswith(b"\xff\xd8") or not raw.endswith(b"\xff\xd9"):
        return False
    pos = 2
    frame = False
    while pos + 4 < len(raw) and raw[pos] == 0xFF:
        if raw[pos+1] == 0xFF:
            pos += 1
            continue
        marker = raw[pos+1]
        size = int.from_bytes(raw[pos+2:pos+4], "big")
        end = pos + 2 + size
        if size < 2 or end > len(raw)-2:
            return False
        if marker in (0xC0, 0xC1, 0xC2):
            if size < 11 or size != 8 + 3 * raw[pos+9]:
                return False
            height = int.from_bytes(raw[pos+5:pos+7], "big")
            width = int.from_bytes(raw[pos+7:pos+9], "big")
            frame = (0 < width <= 2048 and 0 < height <= 1024) if logo else (width == 768 and 0 < height <= 4096)
        if marker == 0xDA:
            return frame and size >= 8 and size == 6 + 2 * raw[pos+4] and end < len(raw)-2
        pos = end
    return False


def fetch(url, endpoint, remaining, *, mime="image/webp", limit=FILE_LIMIT):
    parsed = urlsplit(url)
    connection = ArtworkConnection(parsed.hostname, endpoint)
    try:
        connection.request("GET", parsed.path, headers={"Accept": mime})
        with connection.getresponse() as response:
            headers = response.headers
            ttl = lifetime(headers)
            if (response.status != 200 or not ttl or headers.get_content_type() != mime
                    or headers.get("Content-Encoding", "identity").lower() != "identity"
                    or (response.length is not None and response.length > min(limit, remaining))):
                return b"", 0
            raw = response.read(min(limit+1, remaining))
            return raw, ttl if response.isclosed() else 0
    finally:
        connection.close()


def atomic_write(path, raw):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        pending = Path(stream.name)
        stream.write(raw)
    try:
        os.replace(pending, path)
    finally:
        pending.unlink(missing_ok=True)


def bundle_images(urls, endpoint, output, *, covers=False, logo=None):
    manifest = {}
    remaining = COVERS_TOTAL if covers else TOTAL_LIMIT
    for url in urls:
        jpeg = covers or url == logo
        limit = COVER_LIMIT if jpeg else FILE_LIMIT
        ext = ".jpg" if jpeg else ".webp"
        if endpoint is None or remaining < 25:
            break
        started = time.time_ns() // 1_000_000
        try:
            if jpeg:
                raw, ttl = fetch(url, endpoint, remaining, mime="image/jpeg", limit=limit)
            else:
                raw, ttl = fetch(url, endpoint, remaining)
        except (OSError, ValueError, http.client.HTTPException):
            continue
        remaining -= len(raw)
        expires = started + ttl * 1000
        if (remaining < 0 or len(raw) > limit or expires <= time.time_ns() // 1_000_000
                or not (valid_jpeg(raw, logo=url == logo) if jpeg else valid_webp(raw))):
            continue
        name = hashlib.sha256(raw).hexdigest() + ext
        atomic_write(output/name, raw)
        manifest[url] = {"file": name, "validUntil": expires}
    target = "covers.json" if covers else "manifest.json"
    atomic_write(output/target, (json.dumps(manifest, sort_keys=True) + "\n").encode())
    return manifest


def build(design, origin, output):
    host = checked_host(design, origin)
    urls = artwork_urls(design, origin)
    logo = wordmark_url(design, origin)
    if logo:
        urls.append(logo)
    page_size = cover_page_size(design)
    if output.is_symlink():
        raise ValueError("Output must be a local directory")
    output.mkdir(parents=True, exist_ok=True)
    try:
        endpoint = public_endpoint(host) if urls or page_size else None
    except OSError:
        endpoint = None
    manifest = bundle_images(urls, endpoint, output, logo=logo)
    covers = []
    if page_size and endpoint:
        try:
            covers = cover_urls(host, origin, endpoint, page_size)
        except (OSError, ValueError, RecursionError, http.client.HTTPException):
            pass  # Optional covers must not block the normal live catalog.
    bundle_images(covers, endpoint, output, covers=True)
    return manifest


def prepare_assets(design, origin, output):
    # A build directory can be reused for a different public store. Remove
    # only our own content-addressed files before assembling this bundle.
    if output.is_symlink():
        raise ValueError("Unexpected artwork symlink")
    output.mkdir(parents=True, exist_ok=True)
    previous = [*output.glob("*.webp"), *output.glob("*.jpg")]
    for path in previous:
        if not re.fullmatch(r"[0-9a-f]{64}\.(webp|jpg)", path.name) or path.is_symlink() or not path.is_file():
            raise ValueError("Unexpected file in generated artwork")
        limit = COVER_LIMIT if path.suffix == ".jpg" else FILE_LIMIT
        if path.stat().st_size > limit or path.stem != hashlib.sha256(path.read_bytes()).hexdigest():
            raise ValueError("Unrecognized file in generated artwork")
    for path in previous:
        path.unlink()
    atomic_write(output/"manifest.json", b"{}\n")
    atomic_write(output/"covers.json", b"{}\n")
    if not design or design.get("platform") != "woocommerce":
        return {}
    try:
        checked_host(design, origin)
        artwork_urls(design, origin)
    except (KeyError, TypeError, ValueError, AttributeError):
        # Subdirectory installations and unsupported layouts load normally.
        return {}
    return build(design, origin, output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bundle-file", type=Path, required=True)
    parser.add_argument("--store-origin", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        design = read_design(args.bundle_file)
        checked_host(design, args.store_origin)
        result = prepare_assets(design, args.store_origin, args.output)
    except (OSError, ValueError, TypeError, KeyError) as error:
        parser.error(f"Invalid Home artwork input or output ({type(error).__name__})")
    print(f"Prepared {len(result)} Home image URLs")


if __name__ == "__main__":
    main()
