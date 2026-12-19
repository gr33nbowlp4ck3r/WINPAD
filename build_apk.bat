@echo off
setlocal
cd /d "%~dp0"

echo === WinPad Remote — Android .APK Builder ===
where flutter >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Flutter SDK was not found on PATH.
  echo Install Flutter + Android Studio, or push the ZIP to GitHub to build app-release.apk in the cloud!
  pause
  exit /b 1
)

if not exist "android\build.gradle" if not exist "android\build.gradle.kts" (
  echo Generating Flutter Android project wrapper around your source files...
  flutter create --org com.local --platforms=android .
)

echo Installing Flutter packages...
call flutter pub get
if errorlevel 1 (
  echo [ERROR] flutter pub get failed.
  pause
  exit /b 1
)

echo Building release APK...
call flutter build apk --release
if errorlevel 1 (
  echo [ERROR] APK build failed. Check "flutter doctor" output above.
  pause
  exit /b 1
)

echo.
echo Done! Install this APK on your Android phone:
echo   build\app\outputs\flutter-apk\app-release.apk
echo.
explorer build\app\outputs\flutter-apk
pause
