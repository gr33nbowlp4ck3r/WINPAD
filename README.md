# WinPad Remote

Turn your Android phone into a Wi-Fi trackpad, keyboard, volume remote, and shortcut deck for your Windows 10/11 PC. Everything stays on your local Wi-Fi—no accounts, no cloud.

## 1. Download the App & Server
1. Open the **Actions** tab at the top of this repo.
2. Click the latest green-checkmark run of **Build EXE and APK Installers**.
3. Scroll down to **Artifacts** and download both:
   - **WinPad-Windows-EXE** (unzip to get `WinPadServer.exe`)
   - **WinPad-Android-APK** (unzip to get `app-release.apk`)

## 2. Start the Server on Your Windows PC
1. Double-click **`WinPadServer.exe`**.
2. If Windows Firewall pops up, check **Private networks** and click **Allow** *(leave Public unchecked)*.
3. Leave the black window open. It will show your PC's IP address, a **6-digit PIN**, and a **QR code**.

> **Optional — Start automatically with Windows:**  
> Press `Win + R`, type `shell:startup`, hit Enter, and put a shortcut to `WinPadServer.exe` in that folder with `--quiet` added at the end of the Target box.

## 3. Install the App on Your Android Phone
1. Send **`app-release.apk`** to your phone (USB cable, email, or Drive).
2. Tap it to install. If Android asks, turn on **Allow from this source**.
3. Open **WinPad Remote**.

## 4. Connect Your Phone & PC (One Time Only)
1. Make sure your phone and PC are on the **same home Wi-Fi**.
2. In the phone app, tap **Scan QR Code from PC** and scan the QR code in the black window on your computer *(or type the IP address and 6-digit PIN)*.
3. After pairing once, your phone reconnects automatically every time.

## What You Can Do
- **Trackpad:** Drag to move, tap to left-click, double-tap to double-click, tap-and-drag to move windows, 2-finger tap to right-click, 2-finger drag to scroll, 3-finger swipe for Task View / virtual desktops.
- **Keyboard:** Type using your phone's normal keyboard, plus sticky `Ctrl`, `Alt`, `Shift`, `Win`, arrows, and `F1–F12`.
- **Media:** Play/pause, skip, mute, and a live volume slider synced with Windows (plus brightness if your screen supports it).
- **Shortcuts:** Ready-made Windows buttons (plus add, edit, reorder). Sleep, Restart, and Shutdown always ask before running.

## Optional: Use Your Phone as a 2nd or 3rd Monitor
1. Install the free **Virtual Display Driver** (IddCx / MikeTheTech Virtual-Display-Driver) on Windows.
2. Open **Settings → System → Display**, choose **Extend**, and match the new monitor's resolution to your phone.
3. Run `WinPadDisplayStream.exe --list` to find your new monitor number (usually `2` or `3`), then run:
   ```cmd
   WinPadDisplayStream.exe --monitor 2 --fps 24 --quality 68 --port 8767
Allow TCP port 8767 on Private networks in Windows Firewall, open the printed link in your phone's browser, and tap Fullscreen.
Quick Fixes
Can't connect: Confirm both devices are on the same home Wi-Fi (not Guest Wi-Fi or a VPN), and make sure Windows Wi-Fi is set to Private (not Public).
Laggy cursor: Use 5 GHz Wi-Fi, or turn off Low-latency UDP cursor inside the phone app's settings.
Keys don't work in Task Manager / Admin apps: Right-click WinPadServer.exe and choose Run as administrator.
