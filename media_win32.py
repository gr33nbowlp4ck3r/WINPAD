"""Windows master volume (pycaw) and display brightness control."""

from __future__ import annotations

import threading
from ctypes import POINTER, cast

import comtypes
from comtypes import CLSCTX_ALL
from pycaw.pycaw import AudioUtilities, IAudioEndpointVolume

try:
    import screen_brightness_control as sbc
except ImportError:  # Optional dependency
    sbc = None


class AudioController:
    """Thread-safe wrapper around Windows Core Audio master volume."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._volume = None

    def _ensure_endpoint(self):
        """Lazily acquire the default playback endpoint in the current thread."""
        if self._volume is None:
            comtypes.CoInitialize()
            devices = AudioUtilities.GetSpeakers()
            interface = devices.Activate(IAudioEndpointVolume._iid_, CLSCTX_ALL, None)
            self._volume = cast(interface, POINTER(IAudioEndpointVolume))
        return self._volume

    def get_state(self) -> tuple[float, bool]:
        """Return (level_0_to_1, muted)."""
        with self._lock:
            try:
                ep = self._ensure_endpoint()
                level = float(ep.GetMasterVolumeLevelScalar())
                muted = bool(ep.GetMute())
                return round(max(0.0, min(1.0, level)), 3), muted
            except Exception:
                # Audio output device may have been unplugged/switched; retry next call
                self._volume = None
                return 0.0, False

    def set_level(self, level: float) -> tuple[float, bool]:
        clamped = max(0.0, min(1.0, float(level)))
        with self._lock:
            try:
                ep = self._ensure_endpoint()
                ep.SetMasterVolumeLevelScalar(clamped, None)
                if clamped > 0.0:
                    ep.SetMute(0, None)
            except Exception:
                self._volume = None
        return self.get_state()

    def set_mute(self, muted: bool) -> tuple[float, bool]:
        with self._lock:
            try:
                ep = self._ensure_endpoint()
                ep.SetMute(1 if muted else 0, None)
            except Exception:
                self._volume = None
        return self.get_state()

    def toggle_mute(self) -> tuple[float, bool]:
        _, current_muted = self.get_state()
        return self.set_mute(not current_muted)


def get_brightness() -> int | None:
    """Return current primary display brightness (0-100), or None if unsupported."""
    if sbc is None:
        return None
    try:
        values = sbc.get_brightness(display=0)
        if isinstance(values, list) and values:
            return int(values[0])
        if isinstance(values, (int, float)):
            return int(values)
    except Exception:
        return None
    return None


def set_brightness(percent: int) -> int | None:
    """Set primary display brightness (5-100). Returns updated level or None."""
    if sbc is None:
        return None
    clamped = max(5, min(100, int(percent)))
    try:
        sbc.set_brightness(clamped, display=0)
        return clamped
    except Exception:
        return None
