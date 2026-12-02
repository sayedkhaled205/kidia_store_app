"""Exercise the actual public HTTP reader against a local build-client fixture."""
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from threading import Thread
import unittest
from urllib.error import HTTPError

from prepare_app_measurement import read_public


class PublicMeasurementTransportTest(unittest.TestCase):
    def setUp(self):
        self.requests = []
        received = self.requests

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *_):
                pass

            def do_GET(self):
                received.append(self.path)
                if self.path == '/redirect':
                    self.send_response(302)
                    self.send_header('Location', '/unexpected-destination')
                    self.end_headers()
                    return
                if (self.headers.get('User-Agent') != 'WooMobile-Native-Build/1.0'
                        or self.headers.get('Accept') != 'application/json'):
                    self.send_response(403)
                    self.end_headers()
                    return
                body = json.dumps({'schema_version': 1, 'platform': 'android'}).encode()
                self.send_response(200)
                self.send_header('Content-Type', 'application/json')
                self.send_header('Content-Length', str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        self.server = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        self.thread = Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.url = 'http://127.0.0.1:' + str(self.server.server_port)

    def tearDown(self):
        self.server.shutdown()
        self.thread.join(timeout=5)
        self.server.server_close()

    def test_public_reader_identifies_the_existing_build_client(self):
        self.assertEqual(read_public(self.url + '/config?platform=android'),
                         {'schema_version': 1, 'platform': 'android'})
        self.assertEqual(self.requests, ['/config?platform=android'])

    def test_public_reader_still_refuses_redirects(self):
        with self.assertRaises(HTTPError) as error:
            read_public(self.url + '/redirect')
        self.assertEqual(error.exception.code, 302)
        self.assertEqual(self.requests, ['/redirect'])


if __name__ == '__main__':
    unittest.main()
