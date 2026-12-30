#!/usr/bin/env python3
"""本地静态文件服务器(看样张、给样张截图用),在仓库根目录运行:

    python3 design/visual/styleframes/serve.py 8010

比 `python3 -m http.server` 稳:后者的连接排队上限只有 5,而且每个文件新开一个连接,
样张页面一次要几十个文件(图标、脚本、three.js),浏览器的一部分请求会被丢掉,
截出来的图缺图标、缺玻璃(2026-11-14 出过这个问题)。这里排队上限 128、保持连接、多线程,
并且告诉浏览器不要缓存,改了文件刷新就生效。只用 Python 标准库。

也支持按字节范围取文件(HTTP Range,206):视频要靠它才能拖动进度;Safari 没有它会放不好视频,
放完也不一定报告"结束",幻灯片就停在视频的最后一帧不往下走(2026-12-18 出过)。
"""
import http.server
import os
import re
import socket
import sys


class Handler(http.server.SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"          # 保持连接,不必每个文件重新连

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("Accept-Ranges", "bytes")
        super().end_headers()

    def send_head(self):
        m = re.fullmatch(r"bytes=(\d*)-(\d*)", self.headers.get("Range", "").strip())
        path = self.translate_path(self.path)
        if not m or not os.path.isfile(path):
            return super().send_head()
        size = os.path.getsize(path)
        a, b = m.groups()
        if a == "":                      # bytes=-N:最后 N 个字节
            start, end = max(0, size - int(b or 0)), size - 1
        else:
            start, end = int(a), min(int(b) if b else size - 1, size - 1)
        if start >= size or start > end:
            self.send_response(416)
            self.send_header("Content-Range", f"bytes */{size}")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return None
        f = open(path, "rb")
        f.seek(start)
        self.send_response(206)
        self.send_header("Content-Type", self.guess_type(path))
        self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.send_header("Content-Length", str(end - start + 1))
        self.end_headers()
        self._range_left = end - start + 1
        return f

    def copyfile(self, source, outputfile):
        left = getattr(self, "_range_left", None)
        if left is None:
            return super().copyfile(source, outputfile)
        self._range_left = None
        while left > 0:
            chunk = source.read(min(left, 1 << 16))
            if not chunk:
                break
            try:
                outputfile.write(chunk)
            except (BrokenPipeError, ConnectionResetError):
                break                    # 浏览器拖动进度时会主动断开,不算错
            left -= len(chunk)


class Server(http.server.ThreadingHTTPServer):
    address_family = socket.AF_INET6       # 同时接 ::1 和 127.0.0.1(localhost 两种都会用到)
    request_queue_size = 128
    daemon_threads = True

    def server_bind(self):
        self.socket.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
        super().server_bind()


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
    print(f"Serving on http://localhost:{port}/", flush=True)
    Server(("::", port), Handler).serve_forever()
