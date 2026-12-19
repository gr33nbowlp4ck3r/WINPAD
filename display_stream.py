"""WinPad Remote — Optional 2nd / 3rd Monitor Streamer (MJPEG + touch mapping).

Pair this with the open-source Windows Virtual Display Driver (IddCx) so Windows
creates a real extended 2nd or 3rd monitor, then stream that exact monitor to your phone.

Usage:
    python display_stream.py --list
    python display_stream.py --monitor 2 --fps 24 --quality 68 --port 8767 --token YOUR_TOKEN

Tip: Omit --token to accept any valid paired device token from paired_devices.json.
"""

from __future__ import annotations

import argparse
import ctypes
import io
import json
import secrets
import sys
import time
from ctypes import wintypes
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

import mss
from PIL import Image

from config import PairingStore, get_primary_lan_ip, is_lan_ip
from input_win32 import INPUT, INPUT_MOUSE, MOUSEINPUT, _send_inputs

# Win32 absolute virtual-desktop mouse constants (supports negative left/top coordinates)
MOUSEEVENTF_MOVE = 0x0001
MOUSEEVENTF_ABSOLUTE = 0x8000
MOUSEEVENTF_VIRTUALDESK = 0x4000
MOUSEEVENTF_LEFTDOWN = 0x0002
MOUSEEVENTF_LEFTUP = 0x0004
MOUSEEVENTF_RIGHTDOWN = 0x0008
MOUSEEVENTF_RIGHTUP = 0x0010

SM_XVIRTUALSCREEN = 76
SM_YVIRTUALSCREEN = 77
SM_CXVIRTUALSCREEN = 78
SM_CYVIRTUALSCREEN = 79

user32 = ctypes.WinDLL("user32", use_last_error=True)


def click_on_monitor(monitor: dict[str, int], nx: float, ny: float, action: str = "tap") -> None:
    """Map normalized (0..1, 0..1) coordinates inside a specific monitor to Win32 virtual desktop."""
    nx = max(0.0, min(1.0, float(nx)))
    ny = max(0.0, min(1.0, float(ny)))

    px = monitor["left"] + nx * max(1, monitor["width"] - 1)
    py = monitor["top"] + ny * max(1, monitor["height"] - 1)

    v_left = user32.GetSystemMetrics(SM_XVIRTUALSCREEN)
    v_top = user32.GetSystemMetrics(SM_YVIRTUALSCREEN)
    v_width = max(1, user32.GetSystemMetrics(SM_CXVIRTUALSCREEN) - 1)
    v_height = max(1, user32.GetSystemMetrics(SM_CYVIRTUALSCREEN) - 1)

    abs_x = int(round((px - v_left) * 65535.0 / v_width))
    abs_y = int(round((py - v_top) * 65535.0 / v_height))

    base_flags = MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_VIRTUALDESK

    def _ev(flags: int) -> INPUT:
        inp = INPUT(type=INPUT_MOUSE)
        inp.union.mi = MOUSEINPUT(dx=abs_x, dy=abs_y, mouseData=0, dwFlags=flags, time=0, dwExtraInfo=0)
        return inp

    if action == "right":
        _send_inputs(_ev(base_flags), _ev(base_flags | MOUSEEVENTF_RIGHTDOWN), _ev(base_flags | MOUSEEVENTF_RIGHTUP))
    else:
        _send_inputs(_ev(base_flags), _ev(base_flags | MOUSEEVENTF_LEFTDOWN), _ev(base_flags | MOUSEEVENTF_LEFTUP))


VIEWER_HTML = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no" />
<title>WinPad Extended Monitor</title>
<style>
  html,body{margin:0;padding:0;background:#000;height:100%;overflow:hidden;touch-action:none}
  #screen{width:100vw;height:100vh;object-fit:contain;display:block;user-select:none}
  #bar{position:fixed;top:8px;right:8px;display:flex;gap:6px;z-index:2;opacity:.75}
  button{background:#11151B;color:#E6E9EF;border:1px solid #2A323F;border-radius:8px;padding:6px 10px;font:12px sans-serif}
</style>
</head>
<body>
  <div id="bar">
    <button id="fsBtn" type="button">Fullscreen</button>
    <button id="modeBtn" type="button">Tap: Left</button>
  </div>
  <img id="screen" alt="Extended Windows monitor stream" />
<script>
  const params = new URLSearchParams(location.search);
  const token = params.get("token") || "";
  const img = document.getElementById("screen");
  img.src = "/stream?token=" + encodeURIComponent(token);

  let mode = "tap";
  document.getElementById("modeBtn").onclick = () => {
    mode = mode === "tap" ? "right" : "tap";
    document.getElementById("modeBtn").textContent = mode === "tap" ? "Tap: Left" : "Tap: Right";
  };
  document.getElementById("fsBtn").onclick = () => {
    if (!document.fullscreenElement) document.documentElement.requestFullscreen?.();
    else document.exitFullscreen?.();
  };

  img.addEventListener("pointerdown", (e) => {
    const r = img.getBoundingClientRect();
    const natRatio = (img.naturalWidth || r.width) / (img.naturalHeight || r.height);
    const boxRatio = r.width / r.height;
    let drawW = r.width, drawH = r.height, offX = 0, offY = 0;
    if (natRatio > boxRatio) { drawH = r.width / natRatio; offY = (r.height - drawH) / 2; }
    else { drawW = r.height * natRatio; offX = (r.width - drawW) / 2; }
    const nx = (e.clientX - r.left - offX) / drawW;
    const ny = (e.clientY - r.top - offY) / drawH;
    if (nx < 0 || nx > 1 || ny < 0 || ny > 1) return;
    fetch("/touch?token=" + encodeURIComponent(token), {
      method: "POST",
      headers: {"Content-Type": "application/json"},
      body: JSON.stringify({x: nx, y: ny, action: mode})
    }).catch(() => {});
  });
</script>
</body>
</html>
"""


def make_handler(monitor_idx: int, fps: int, quality: int, scale: float, override_token: str | None):
    store = PairingStore()

    def is_authorized(handler: BaseHTTPRequestHandler) -> bool:
        peer_ip = handler.client_address[0]
        if not is_lan_ip(peer_ip):
            return False
        parsed = urlparse(handler.path)
        query_token = (parse_qs(parsed.query).get("token") or [""])[0]
        auth_header = handler.headers.get("Authorization", "")
        bearer = auth_header[7:].strip() if auth_header.startswith("Bearer ") else ""
        candidate = bearer or query_token
        if not candidate:
            return False
        if override_token:
            return secrets.compare_digest(candidate, override_token)
        return store.verify_token(candidate) is not None

    class StreamHandler(BaseHTTPRequestHandler):
        def log_message(self, format: str, *args) -> None:
            return  # Keep console quiet

        def do_GET(self) -> None:
            parsed = urlparse(self.path)
            if not is_authorized(self):
                self.send_error(403, "LAN + valid paired token required")
                return

            if parsed.path == "/":
                body = VIEWER_HTML.encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return

            if parsed.path == "/stream":
                self.send_response(200)
                self.send_header("Age", "0")
                self.send_header("Cache-Control", "no-cache, private")
                self.send_header("Pragma", "no-cache")
                self.send_header("Content-Type", "multipart/x-mixed-replace; boundary=frame")
                self.end_headers()

                frame_interval = 1.0 / max(1, fps)
                try:
                    with mss.mss() as sct:
                        if monitor_idx >= len(sct.monitors):
                            return
                        monitor = sct.monitors[monitor_idx]
                        while True:
                            start = time.monotonic()
                            shot = sct.grab(monitor)
                            img = Image.frombytes("RGB", shot.size, shot.rgb)
                            if scale < 0.99:
                                new_size = (max(1, int(img.width * scale)), max(1, int(img.height * scale)))
                                img = img.resize(new_size, Image.Resampling.BILINEAR)
                            buf = io.BytesIO()
                            img.save(buf, format="JPEG", quality=quality)
                            jpeg = buf.getvalue()

                            header = (
                                b"--frame\r\n"
                                b"Content-Type: image/jpeg\r\n"
                                + f"Content-Length: {len(jpeg)}\r\n\r\n".encode("ascii")
                            )
                            self.wfile.write(header + jpeg + b"\r\n")
                            elapsed = time.monotonic() - start
                            if elapsed < frame_interval:
                                time.sleep(frame_interval - elapsed)
                except (BrokenPipeError, ConnectionResetError, OSError):
                    return

            self.send_error(404)

        def do_POST(self) -> None:
            parsed = urlparse(self.path)
            if not is_authorized(self) or parsed.path != "/touch":
                self.send_error(403)
                return
            length = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(min(length, 4096))
            try:
                data = json.loads(raw.decode("utf-8"))
                with mss.mss() as sct:
                    if monitor_idx < len(sct.monitors):
                        click_on_monitor(
                            sct.monitors[monitor_idx],
                            float(data.get("x", 0.5)),
                            float(data.get("y", 0.5)),
                            str(data.get("action", "tap")),
                        )
            except Exception:
                self.send_error(400)
                return
            self.send_response(204)
            self.end_headers()

    return StreamHandler


def main() -> None:
    if sys.platform != "win32":
        print("Warning: touch coordinate injection requires Windows 10/11.")

    parser = argparse.ArgumentParser(description="Stream a specific Windows monitor to your phone")
    parser.add_argument("--list", action="store_true", help="List detected monitors and exit")
    parser.add_argument("--monitor", type=int, default=2, help="Monitor index (1 = primary, 2 = 2nd, 3 = 3rd)")
    parser.add_argument("--fps", type=int, default=24, help="Target frame rate (default 24)")
    parser.add_argument("--quality", type=int, default=68, help="JPEG quality 30-95 (default 68)")
    parser.add_argument("--scale", type=float, default=1.0, help="Resize factor, e.g. 0.75 for lower bandwidth")
    parser.add_argument("--port", type=int, default=8767, help="HTTP port on local Wi-Fi (default 8767)")
    parser.add_argument("--token", type=str, default=None, help="Optional single token override (otherwise uses paired_devices.json)")
    args = parser.parse_args()

    with mss.mss() as sct:
        if args.list:
            print("Detected Windows monitors:")
            for idx, mon in enumerate(sct.monitors):
                label = "All combined" if idx == 0 else f"Monitor {idx}"
                print(f"  --monitor {idx}  ({label}): {mon['width']}x{mon['height']} at ({mon['left']}, {mon['top']})")
            return
        if args.monitor < 1 or args.monitor >= len(sct.monitors):
            print(f"Monitor {args.monitor} not found. Run with --list to see available monitors.")
            return

    ip = get_primary_lan_ip()
    handler = make_handler(args.monitor, args.fps, args.quality, args.scale, args.token)
    server = ThreadingHTTPServer(("0.0.0.0", args.port), handler)
    token_hint = args.token or "<PAIRED_TOKEN_FROM_paired_devices.json>"
    print(f"Streaming Monitor {args.monitor} on http://{ip}:{args.port}/?token={token_hint}")
    print("Remember to allow TCP port", args.port, "on Private networks in Windows Firewall.")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nDisplay streamer stopped.")


if __name__ == "__main__":
    main()
