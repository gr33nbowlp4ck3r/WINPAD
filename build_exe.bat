@echo off
setlocal
cd /d "%~dp0"

echo === WinPad Remote — Native Windows .EXE Builder ===
where python >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Python 3.11+ was not found on PATH.
  echo Install it from https://python.org and check "Add python.exe to PATH".
  pause
  exit /b 1
)

if not exist ".venv" (
  echo Creating virtual environment...
  python -m venv .venv
)

call .venv\Scripts\activate.bat
python -m pip install --upgrade pip
pip install -r requirements.txt -r requirements-display.txt pyinstaller

echo Building WinPadServer.exe...
pyinstaller --noconfirm --clean --onefile --name WinPadServer ^
  --hidden-import=pycaw.pycaw ^
  --hidden-import=comtypes.stream ^
  --hidden-import=zeroconf ^
  --hidden-import=zeroconf._utils.ipaddress ^
  --hidden-import=zeroconf._handlers.answers ^
  --hidden-import=qrcode ^
  --hidden-import=screen_brightness_control ^
  server.py

echo Building WinPadDisplayStream.exe (optional 2nd/3rd monitor streamer)...
pyinstaller --noconfirm --clean --onefile --name WinPadDisplayStream ^
  --hidden-import=mss ^
  --hidden-import=PIL.Image ^
  display_stream.py

echo.
echo Done! Your native executables are in:
echo   dist\WinPadServer.exe
echo   dist\WinPadDisplayStream.exe
echo.
echo Optional: Compile winpad_installer.iss with Inno Setup to wrap these into WinPadRemoteSetup.exe.
explorer dist
pause
