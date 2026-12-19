"""Native Windows mouse & keyboard injection using Win32 SendInput via ctypes."""

from __future__ import annotations

import ctypes
import subprocess
from ctypes import wintypes

# 64-bit safe ULONG_PTR definition
ULONG_PTR = ctypes.c_uint64 if ctypes.sizeof(ctypes.c_void_p) == 8 else ctypes.c_uint32

INPUT_MOUSE = 0
INPUT_KEYBOARD = 1

# Mouse event flags
MOUSEEVENTF_MOVE = 0x0001
MOUSEEVENTF_LEFTDOWN = 0x0002
MOUSEEVENTF_LEFTUP = 0x0004
MOUSEEVENTF_RIGHTDOWN = 0x0008
MOUSEEVENTF_RIGHTUP = 0x0010
MOUSEEVENTF_MIDDLEDOWN = 0x0020
MOUSEEVENTF_MIDDLEUP = 0x0040
MOUSEEVENTF_WHEEL = 0x0800
MOUSEEVENTF_HWHEEL = 0x01000

# Keyboard event flags
KEYEVENTF_EXTENDEDKEY = 0x0001
KEYEVENTF_KEYUP = 0x0002
KEYEVENTF_UNICODE = 0x0004


class MOUSEINPUT(ctypes.Structure):
    _fields_ = [
        ("dx", wintypes.LONG),
        ("dy", wintypes.LONG),
        ("mouseData", wintypes.DWORD),
        ("dwFlags", wintypes.DWORD),
        ("time", wintypes.DWORD),
        ("dwExtraInfo", ULONG_PTR),
    ]


class KEYBDINPUT(ctypes.Structure):
    _fields_ = [
        ("wVk", wintypes.WORD),
        ("wScan", wintypes.WORD),
        ("dwFlags", wintypes.DWORD),
        ("time", wintypes.DWORD),
        ("dwExtraInfo", ULONG_PTR),
    ]


class HARDWAREINPUT(ctypes.Structure):
    _fields_ = [
        ("uMsg", wintypes.DWORD),
        ("wParamL", wintypes.WORD),
        ("wParamH", wintypes.WORD),
    ]


class _INPUT_UNION(ctypes.Union):
    _fields_ = [
        ("mi", MOUSEINPUT),
        ("ki", KEYBDINPUT),
        ("hi", HARDWAREINPUT),
    ]


class INPUT(ctypes.Structure):
    _fields_ = [
        ("type", wintypes.DWORD),
        ("union", _INPUT_UNION),
    ]


user32 = ctypes.WinDLL("user32", use_last_error=True)
user32.SendInput.argtypes = (wintypes.UINT, ctypes.POINTER(INPUT), ctypes.c_int)
user32.SendInput.restype = wintypes.UINT

# Virtual-key lookup table (lowercase names sent from the phone app)
VK_MAP: dict[str, int] = {
    "backspace": 0x08,
    "tab": 0x09,
    "enter": 0x0D,
    "return": 0x0D,
    "shift": 0x10,
    "ctrl": 0x11,
    "control": 0x11,
    "alt": 0x12,
    "pause": 0x13,
    "capslock": 0x14,
    "esc": 0x1B,
    "escape": 0x1B,
    "space": 0x20,
    "pageup": 0x21,
    "pagedown": 0x22,
    "end": 0x23,
    "home": 0x24,
    "left": 0x25,
    "up": 0x26,
    "right": 0x27,
    "down": 0x28,
    "printscreen": 0x2C,
    "insert": 0x2D,
    "del": 0x2E,
    "delete": 0x2E,
    "win": 0x5B,
    "meta": 0x5B,
    "super": 0x5B,
    "lwin": 0x5B,
    "rwin": 0x5C,
    "f1": 0x70,
    "f2": 0x71,
    "f3": 0x72,
    "f4": 0x73,
    "f5": 0x74,
    "f6": 0x75,
    "f7": 0x76,
    "f8": 0x77,
    "f9": 0x78,
    "f10": 0x79,
    "f11": 0x7A,
    "f12": 0x7B,
    "volume_mute": 0xAD,
    "volume_down": 0xAE,
    "volume_up": 0xAF,
    "media_next": 0xB0,
    "media_prev": 0xB1,
    "media_stop": 0xB2,
    "media_play_pause": 0xB3,
}

# Keys that require KEYEVENTF_EXTENDEDKEY for reliable behavior in Windows apps
EXTENDED_VKS = {
    0x21, 0x22, 0x23, 0x24,  # PgUp/PgDn/End/Home
    0x25, 0x26, 0x27, 0x28,  # Arrow keys
    0x2C, 0x2D, 0x2E,        # PrintScreen/Insert/Delete
    0x5B, 0x5C,              # Left/Right Win
    0xAD, 0xAE, 0xAF,        # Volume keys
    0xB0, 0xB1, 0xB2, 0xB3,  # Media keys
}


def _send_inputs(*events: INPUT) -> None:
    if not events:
        return
    arr = (INPUT * len(events))(*events)
    user32.SendInput(len(events), arr, ctypes.sizeof(INPUT))


def move_mouse(dx: int, dy: int) -> None:
    """Move cursor relatively by (dx, dy) pixels."""
    if dx == 0 and dy == 0:
        return
    ev = INPUT(type=INPUT_MOUSE)
    ev.union.mi = MOUSEINPUT(dx=int(dx), dy=int(dy), mouseData=0, dwFlags=MOUSEEVENTF_MOVE, time=0, dwExtraInfo=0)
    _send_inputs(ev)


def scroll_mouse(sx: int, sy: int) -> None:
    """Scroll horizontally (sx) and vertically (sy). Windows standard notch is 120."""
    events: list[INPUT] = []
    if sy != 0:
        ev = INPUT(type=INPUT_MOUSE)
        ev.union.mi = MOUSEINPUT(dx=0, dy=0, mouseData=int(sy) & 0xFFFFFFFF, dwFlags=MOUSEEVENTF_WHEEL, time=0, dwExtraInfo=0)
        events.append(ev)
    if sx != 0:
        ev = INPUT(type=INPUT_MOUSE)
        ev.union.mi = MOUSEINPUT(dx=0, dy=0, mouseData=int(sx) & 0xFFFFFFFF, dwFlags=MOUSEEVENTF_HWHEEL, time=0, dwExtraInfo=0)
        events.append(ev)
    _send_inputs(*events)


def mouse_button(button: str, action: str) -> None:
    """Perform click, double, down, or up for left/right/middle mouse button."""
    flags = {
        "left": (MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP),
        "right": (MOUSEEVENTF_RIGHTDOWN, MOUSEEVENTF_RIGHTUP),
        "middle": (MOUSEEVENTF_MIDDLEDOWN, MOUSEEVENTF_MIDDLEUP),
    }.get(button.lower())
    if not flags:
        return
    down_flag, up_flag = flags

    def _ev(flag: int) -> INPUT:
        inp = INPUT(type=INPUT_MOUSE)
        inp.union.mi = MOUSEINPUT(dx=0, dy=0, mouseData=0, dwFlags=flag, time=0, dwExtraInfo=0)
        return inp

    act = action.lower()
    if act == "down":
        _send_inputs(_ev(down_flag))
    elif act == "up":
        _send_inputs(_ev(up_flag))
    elif act == "double":
        _send_inputs(_ev(down_flag), _ev(up_flag), _ev(down_flag), _ev(up_flag))
    else:
        _send_inputs(_ev(down_flag), _ev(up_flag))


def _vk_event(vk: int, key_up: bool) -> INPUT:
    flags = KEYEVENTF_EXTENDEDKEY if vk in EXTENDED_VKS else 0
    if key_up:
        flags |= KEYEVENTF_KEYUP
    inp = INPUT(type=INPUT_KEYBOARD)
    inp.union.ki = KEYBDINPUT(wVk=vk, wScan=0, dwFlags=flags, time=0, dwExtraInfo=0)
    return inp


def resolve_vk(name: str) -> int | None:
    """Resolve a key name like 'ctrl', 'f5', or single ASCII letter/digit to a VK code."""
    key = name.strip().lower()
    if key in VK_MAP:
        return VK_MAP[key]
    if len(key) == 1:
        ch = key.upper()
        if "A" <= ch <= "Z" or "0" <= ch <= "9":
            return ord(ch)
        # Fallback for punctuation via current keyboard layout
        mapped = user32.VkKeyScanW(ord(key))
        if mapped != -1:
            return mapped & 0xFF
    return None


def press_key(name: str, action: str = "tap") -> bool:
    """Send down, up, or tap for a single named key."""
    vk = resolve_vk(name)
    if vk is None:
        return False
    act = action.lower()
    if act == "down":
        _send_inputs(_vk_event(vk, False))
    elif act == "up":
        _send_inputs(_vk_event(vk, True))
    else:
        _send_inputs(_vk_event(vk, False), _vk_event(vk, True))
    return True


def press_hotkey(keys: list[str]) -> bool:
    """Press a chord like ['ctrl', 'shift', 'esc'] safely so modifiers cannot stick."""
    vks = [vk for name in keys if (vk := resolve_vk(name)) is not None]
    if not vks:
        return False
    down_events: list[INPUT] = []
    try:
        for vk in vks:
            ev = _vk_event(vk, False)
            _send_inputs(ev)
            down_events.append(_vk_event(vk, True))
    finally:
        # Always release in reverse order
        for up_ev in reversed(down_events):
            _send_inputs(up_ev)
    return True


def type_unicode(text: str) -> None:
    """Type arbitrary Unicode text (symbols, international characters, emoji)."""
    if not text:
        return
    # Encode as UTF-16LE code units so surrogate pairs (emoji) work natively
    raw = text.encode("utf-16-le")
    events: list[INPUT] = []
    for i in range(0, len(raw), 2):
        code_unit = raw[i] | (raw[i + 1] << 8)
        if code_unit == 0x000A:  # Newline -> Enter key
            events.append(_vk_event(VK_MAP["enter"], False))
            events.append(_vk_event(VK_MAP["enter"], True))
            continue
        down = INPUT(type=INPUT_KEYBOARD)
        down.union.ki = KEYBDINPUT(wVk=0, wScan=code_unit, dwFlags=KEYEVENTF_UNICODE, time=0, dwExtraInfo=0)
        up = INPUT(type=INPUT_KEYBOARD)
        up.union.ki = KEYBDINPUT(wVk=0, wScan=code_unit, dwFlags=KEYEVENTF_UNICODE | KEYEVENTF_KEYUP, time=0, dwExtraInfo=0)
        events.extend((down, up))
    _send_inputs(*events)


def run_power_action(action: str) -> bool:
    """Execute a confirmed Windows power action without using shell=True."""
    act = action.lower()
    if act == "lock":
        return bool(user32.LockWorkStation())
    if act == "sleep":
        subprocess.Popen(["rundll32.exe", "powrprof.dll,SetSuspendState", "0,1,0"])
        return True
    if act == "restart":
        subprocess.Popen(["shutdown", "/r", "/t", "2"])
        return True
    if act == "shutdown":
        subprocess.Popen(["shutdown", "/s", "/t", "2"])
        return True
    return False
