"""WinPad Remote — Local Wi-Fi Windows Companion Server.

Run:
    python server.py
Options:
    python server.py --reset-devices   # Clear all paired phones and exit
    python server.py --quiet           # Skip printing ASCII QR (for background startup)
"""

from __future__ import annotations

import argparse
import asyncio
import hashlib
import hmac
import json
import socket
import struct
import sys
from typing import Any

import qrcode
from websockets.asyncio.server import ServerConnection, serve
from websockets.exceptions import ConnectionClosed

from config import (
    PROTOCOL_VERSION,
    UDP_PORT,
    WS_PORT,
    PairingStore,
    derive_udp_key,
    get_primary_lan_ip,
    is_lan_ip,
)
from discovery import LanBroadcaster
from input_win32 import (
    mouse_button,
    move_mouse,
    press_hotkey,
    press_key,
    run_power_action,
    scroll_mouse,
    type_unicode,
)
from media_win32 import AudioController, get_brightness, set_brightness

# 20-byte big-endian UDP cursor datagram:
# seq (uint32), dx (int16), dy (int16), sx (int16), sy (int16), hmac_tag (8 bytes)
UDP_STRUCT = struct.Struct("!Ihhhh8s")

MEDIA_VK_MAP = {
    "play_pause": "media_play_pause",
    "next": "media_next",
    "prev": "media_prev",
    "stop": "media_stop",
    "volume_up": "volume_up",
    "volume_down": "volume_down",
    "mute": "volume_mute",
}


class UdpCursorProtocol(asyncio.DatagramProtocol):
    """Low-latency authenticated UDP listener for trackpad deltas and scroll."""

    def __init__(self, store: PairingStore) -> None:
        self.store = store
        self._last_seq: dict[tuple[str, str], int] = {}

    def datagram_received(self, data: bytes, addr: tuple[str, int]) -> None:
        ip = addr[0]
        if not is_lan_ip(ip) or len(data) != UDP_STRUCT.size:
            return

        seq, dx, dy, sx, sy, tag = UDP_STRUCT.unpack(data)
        body = data[:12]

        # Match the 8-byte truncated HMAC tag against paired device keys
        matched_id: str | None = None
        for token, record in list(self.store.devices.items()):
            expected = hmac.new(derive_udp_key(token), body, hashlib.sha256).digest()[:8]
            if hmac.compare_digest(tag, expected):
                matched_id = str(record.get("id", ""))
                break

        if matched_id is None:
            return

        # Drop stale/out-of-order packets (allow wrap-around resets)
        key = (ip, matched_id)
        last = self._last_seq.get(key, -1)
        if last >= 0 and seq <= last and (last - seq) < 10_000:
            return
        self._last_seq[key] = seq

        if dx or dy:
            move_mouse(dx, dy)
        if sx or sy:
            scroll_mouse(sx, sy)


class WinPadServer:
    """Coordinates WebSocket control clients, UDP cursor packets, and volume sync."""

    def __init__(self, host_ip: str, quiet: bool = False) -> None:
        self.host_ip = host_ip
        self.quiet = quiet
        self.store = PairingStore()
        self.audio = AudioController()
        self.clients: set[ServerConnection] = set()
        self.broadcaster = LanBroadcaster(host_ip)

    def print_pairing_info(self) -> None:
        if self.quiet:
            return
        pin = self.store.get_active_pin()
        payload = json.dumps(
            {
                "v": PROTOCOL_VERSION,
                "name": socket.gethostname(),
                "host": self.host_ip,
                "ws": WS_PORT,
                "udp": UDP_PORT,
                "pin": pin,
            },
            separators=(",", ":"),
        )
        print("\n" + "=" * 54)
        print("  WinPad Remote server is running (Local Wi-Fi only)")
        print(f"  PC Name : {socket.gethostname()}")
        print(f"  IP      : {self.host_ip}")
        print(f"  WS Port : {WS_PORT}   |   UDP Port: {UDP_PORT}")
        print(f"  Pair PIN: {pin}  (rotates every 5 min or 5 fails)")
        print("=" * 54)
        qr = qrcode.QRCode(border=1)
        qr.add_data(payload)
        qr.make(fit=True)
        qr.print_ascii(invert=True)
        print("Scan this QR code or enter the IP + PIN in the phone app.")
        print("Press Ctrl+C to stop.\n")

    async def broadcast_json(self, message: dict[str, Any]) -> None:
        if not self.clients:
            return
        encoded = json.dumps(message)
        stale: list[ServerConnection] = []
        for ws in list(self.clients):
            try:
                await ws.send(encoded)
            except Exception:
                stale.append(ws)
        for ws in stale:
            self.clients.discard(ws)

    async def volume_sync_loop(self) -> None:
        """Poll Windows Core Audio at 5 Hz and push changes to connected phones."""
        last_level, last_muted = await asyncio.to_thread(self.audio.get_state)
        while True:
            await asyncio.sleep(0.2)
            if not self.clients:
                continue
            level, muted = await asyncio.to_thread(self.audio.get_state)
            if abs(level - last_level) >= 0.005 or muted != last_muted:
                last_level, last_muted = level, muted
                await self.broadcast_json(
                    {"type": "volume_state", "level": level, "muted": muted}
                )

    async def handle_client(self, ws: ServerConnection) -> None:
        peer = ws.remote_address
        peer_ip = peer[0] if peer else ""
        if not is_lan_ip(peer_ip):
            print(f"[security] Blocked non-LAN connection from {peer_ip}")
            await ws.close(code=4003, reason="LAN only")
            return

        authenticated = False
        try:
            async for raw in ws:
                try:
                    msg = json.loads(raw)
                except json.JSONDecodeError:
                    await ws.send(json.dumps({"type": "error", "message": "Invalid JSON"}))
                    continue

                if not isinstance(msg, dict):
                    continue

                msg_type = str(msg.get("type", "")).lower()

                # --- Pre-authentication gate ---
                if not authenticated:
                    if msg_type == "pair":
                        pin = str(msg.get("pin", ""))
                        device_name = str(msg.get("device", "Android Phone"))
                        ok, token, rotated = self.store.verify_pin_and_issue_token(pin, device_name)
                        if ok and token:
                            authenticated = True
                            self.clients.add(ws)
                            level, muted = await asyncio.to_thread(self.audio.get_state)
                            brightness = await asyncio.to_thread(get_brightness)
                            await ws.send(
                                json.dumps(
                                    {
                                        "type": "paired",
                                        "token": token,
                                        "udpPort": UDP_PORT,
                                        "pcName": socket.gethostname(),
                                        "volume": level,
                                        "muted": muted,
                                        "brightness": brightness,
                                    }
                                )
                            )
                            print(f"[pair] Paired {device_name} ({peer_ip})")
                            if rotated:
                                self.print_pairing_info()
                        else:
                            await ws.send(
                                json.dumps(
                                    {
                                        "type": "auth_error",
                                        "message": "Invalid PIN. Check PC console for the current PIN.",
                                    }
                                )
                            )
                            if rotated:
                                self.print_pairing_info()
                        continue

                    if msg_type == "auth":
                        token = str(msg.get("token", ""))
                        record = self.store.verify_token(token)
                        if record:
                            authenticated = True
                            self.clients.add(ws)
                            level, muted = await asyncio.to_thread(self.audio.get_state)
                            brightness = await asyncio.to_thread(get_brightness)
                            await ws.send(
                                json.dumps(
                                    {
                                        "type": "auth_ok",
                                        "udpPort": UDP_PORT,
                                        "pcName": socket.gethostname(),
                                        "volume": level,
                                        "muted": muted,
                                        "brightness": brightness,
                                    }
                                )
                            )
                        else:
                            await ws.send(
                                json.dumps(
                                    {
                                        "type": "auth_error",
                                        "message": "Saved token invalid. Please re-pair.",
                                    }
                                )
                            )
                        continue

                    # Reject every other command before auth
                    await ws.send(json.dumps({"type": "auth_required"}))
                    await ws.close(code=4001, reason="Unauthorized")
                    return

                # --- Authenticated command dispatch ---
                await self.dispatch(ws, msg_type, msg)
        except ConnectionClosed:
            pass
        finally:
            self.clients.discard(ws)

    async def dispatch(self, ws: ServerConnection, msg_type: str, msg: dict[str, Any]) -> None:
        if msg_type == "ping":
            await ws.send(json.dumps({"type": "pong", "t": msg.get("t")}))
        elif msg_type == "mouse_move":
            # WebSocket fallback if router blocks UDP
            move_mouse(int(msg.get("dx", 0)), int(msg.get("dy", 0)))
        elif msg_type == "scroll":
            scroll_mouse(int(msg.get("sx", 0)), int(msg.get("sy", 0)))
        elif msg_type == "click":
            mouse_button(str(msg.get("button", "left")), str(msg.get("action", "click")))
        elif msg_type == "text":
            type_unicode(str(msg.get("text", "")))
        elif msg_type == "key":
            press_key(str(msg.get("key", "")), str(msg.get("action", "tap")))
        elif msg_type == "hotkey":
            keys = msg.get("keys", [])
            if isinstance(keys, list):
                press_hotkey([str(k) for k in keys])
        elif msg_type == "media":
            vk_name = MEDIA_VK_MAP.get(str(msg.get("action", "")).lower())
            if vk_name:
                press_key(vk_name, "tap")
        elif msg_type == "volume_set":
            level, muted = await asyncio.to_thread(self.audio.set_level, float(msg.get("level", 0.5)))
            await self.broadcast_json({"type": "volume_state", "level": level, "muted": muted})
        elif msg_type == "mute":
            if "muted" in msg:
                level, muted = await asyncio.to_thread(self.audio.set_mute, bool(msg["muted"]))
            else:
                level, muted = await asyncio.to_thread(self.audio.toggle_mute)
            await self.broadcast_json({"type": "volume_state", "level": level, "muted": muted})
        elif msg_type == "brightness_set":
            updated = await asyncio.to_thread(set_brightness, int(msg.get("level", 50)))
            if updated is not None:
                await self.broadcast_json({"type": "brightness_state", "level": updated})
        elif msg_type == "power":
            if msg.get("confirmed") is True:
                run_power_action(str(msg.get("action", "")))

    async def run(self) -> None:
        loop = asyncio.get_running_loop()
        self.broadcaster.start()
        self.print_pairing_info()

        udp_transport, _ = await loop.create_datagram_endpoint(
            lambda: UdpCursorProtocol(self.store),
            local_addr=("0.0.0.0", UDP_PORT),
        )
        sync_task = asyncio.create_task(self.volume_sync_loop())

        try:
            async with serve(self.handle_client, "0.0.0.0", WS_PORT, max_size=65_536):
                await asyncio.Future()  # Run until interrupted
        finally:
            sync_task.cancel()
            udp_transport.close()
            self.broadcaster.stop()


def main() -> None:
    if sys.platform != "win32":
        print("Warning: input_win32.py and media_win32.py require Windows 10/11.")

    parser = argparse.ArgumentParser(description="WinPad Remote Windows companion server")
    parser.add_argument("--reset-devices", action="store_true", help="Revoke all paired phones and exit")
    parser.add_argument("--quiet", action="store_true", help="Hide ASCII QR banner (useful on auto-start)")
    args = parser.parse_args()

    if args.reset_devices:
        store = PairingStore()
        store.revoke_all()
        print("All paired devices revoked.")
        return

    host_ip = get_primary_lan_ip()
    server = WinPadServer(host_ip=host_ip, quiet=args.quiet)
    try:
        asyncio.run(server.run())
    except KeyboardInterrupt:
        print("\nWinPad Remote stopped.")


if __name__ == "__main__":
    main()
