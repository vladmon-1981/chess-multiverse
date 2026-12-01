#!/usr/bin/env python3
"""Сервер для tools/export_tv_scene.html: раздаёт корень проекта и сохраняет POST /save?path=…scene в ios/ (сжатым deflate).

Запуск из корня проекта: python3 tools/tv_scene_server.py  (порт 8010, только 127.0.0.1).
"""
import http.server
import os
import urllib.parse
import zlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **kw):
        super().__init__(*a, directory=ROOT, **kw)

    def do_POST(self):
        q = urllib.parse.urlparse(self.path)
        rel = urllib.parse.parse_qs(q.query).get('path', [''])[0]
        dest = os.path.abspath(os.path.join(ROOT, rel))
        if q.path != '/save' or not dest.startswith(os.path.join(ROOT, 'ios', '')) or not dest.endswith('.scene'):
            self.send_error(403)
            return
        body = self.rfile.read(int(self.headers.get('Content-Length', 0)))
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        # Сырой deflate (без заголовка zlib): в tvOS его разжимает NSData.decompressed(using: .zlib)
        c = zlib.compressobj(9, zlib.DEFLATED, -15)
        packed = c.compress(body) + c.flush()
        with open(dest, 'wb') as f:
            f.write(packed)
        print(f'saved {rel}: {len(body) / 1e6:.1f} MB -> {len(packed) / 1e6:.1f} MB', flush=True)
        self.send_response(200)
        self.end_headers()


if __name__ == '__main__':
    http.server.ThreadingHTTPServer(('127.0.0.1', 8010), Handler).serve_forever()
