"""Configuration, LAN boundary checks, and paired-device token persistence."""

from __future__ import annotations

import hashlib
import ipaddress
import json
import os
import secrets
import socket
import tempfile
import time
from pathlib import Path
from typing import Any

# Network ports (match these in Windows Firewall rules in Step 4)
WS_PORT = 8765
UDP_PORT = 8766
SERVICE_TYPE = "_winpad._tcp.local."
PROTOCOL_VERSION = 1

# Security limits
MAX_FAILED_PIN_ATTEMPTS = 5
PIN_TTL_SECONDS = 300  # Rotate pairing PIN every 5 minutes if unused

# Store paired tokens alongside server.py
BASE_DIR = Path(__file__).resolve().parent
PAIRED_DEVICES_FILE = BASE_DIR / "paired_devices.json"


def is_lan_ip(ip_str: str) -> bool:
    """Return True only for private RFC1918 or loopback addresses."""
    try:
        ip = ipaddress.ip_address(ip_str)
    except ValueError:
        return False

    # Unwrap IPv4-mapped IPv6 addresses like ::ffff:192.168.1.25
    if isinstance(ip, ipaddress.IPv6Address) and ip.ipv4_mapped:
        ip = ip.ipv4_mapped

    return bool(ip.is_private or ip.is_loopback)


def get_primary_lan_ip() -> str:
    """Best-effort lookup of this PC's active Wi-Fi/Ethernet IPv4 address."""
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        # No packet is actually sent; OS selects the default outbound interface
        sock.connect(("10.255.255.255", 1))
        ip = sock.getsockname()[0]
        if is_lan_ip(ip) and not ip.startswith("127."):
            return ip
    except OSError:
        pass
    finally:
        sock.close()

    # Fallback: check hostname resolution
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ip = str(info[4][0])
            if is_lan_ip(ip) and not ip.startswith("127."):
                return ip
    except OSError:
        pass

    return "127.0.0.1"


def derive_udp_key(token: str) -> bytes:
    """Derive a 32-byte HMAC signing key from a paired device token."""
    return hashlib.sha256(f"winpad-udp:{token}".encode("utf-8")).digest()


class PairingStore:
    """Handles 6-digit pairing PIN rotation and persistent device tokens."""

    def __init__(self, store_path: Path = PAIRED_DEVICES_FILE) -> None:
        self.store_path = store_path
        self.devices: dict[str, dict[str, Any]] = {}
        self._load()
        self.pin: str = ""
        self.pin_expires_at: float = 0.0
        self.failed_attempts: int = 0
        self.rotate_pin()

    def _load(self) -> None:
        if not self.store_path.exists():
            self.devices = {}
            return
        try:
            data = json.loads(self.store_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                self.devices = data
        except (OSError, json.JSONDecodeError):
            self.devices = {}

    def _save(self) -> None:
        """Atomically save paired_devices.json so corruption cannot occur on crash."""
        self.store_path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_path = tempfile.mkstemp(dir=self.store_path.parent, prefix=".winpad_")
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                json.dump(self.devices, handle, indent=2)
            os.replace(tmp_path, self.store_path)
        finally:
            if os.path.exists(tmp_path):
                try:
                    os.remove(tmp_path)
                except OSError:
                    pass

    def rotate_pin(self) -> str:
        self.pin = f"{secrets.randbelow(1_000_000):06d}"
        self.pin_expires_at = time.monotonic() + PIN_TTL_SECONDS
        self.failed_attempts = 0
        return self.pin

    def get_active_pin(self) -> str:
        if time.monotonic() >= self.pin_expires_at:
            self.rotate_pin()
        return self.pin

    def verify_pin_and_issue_token(self, submitted_pin: str, device_name: str) -> tuple[bool, str | None, bool]:
        """
        Check a submitted pairing PIN.
        Returns (ok, token_or_none, pin_rotated).
        """
        active_pin = self.get_active_pin()
        clean_pin = str(submitted_pin).strip()

        if secrets.compare_digest(clean_pin, active_pin):
            token = f"wp_{secrets.token_urlsafe(32)}"
            device_id = secrets.token_hex(6)
            now = int(time.time())
            self.devices[token] = {
                "id": device_id,
                "name": (device_name or "Android Phone")[:64],
                "created_at": now,
                "last_seen": now,
            }
            self._save()
            # Rotate PIN after each successful pair so shoulder-surfers cannot reuse it
            self.rotate_pin()
            return True, token, True

        self.failed_attempts += 1
        if self.failed_attempts >= MAX_FAILED_PIN_ATTEMPTS:
            self.rotate_pin()
            return False, None, True
        return False, None, False

    def verify_token(self, token: str) -> dict[str, Any] | None:
        if not token or not isinstance(token, str):
            return None
        for stored_token, record in self.devices.items():
            if secrets.compare_digest(stored_token, token):
                record["last_seen"] = int(time.time())
                self._save()
                return record
        return None

    def revoke_all(self) -> None:
        self.devices = {}
        self._save()
