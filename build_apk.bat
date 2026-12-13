@echo off
chcp 65001 >nul
echo === NovaSat TV - Build APK ===
call flutter create --platforms=android --org com.novasat --project-name novasat_tv . || goto :err
call flutter pub get || goto :err
call dart run flutter_launcher_icons || goto :err
call flutter build apk --release || goto :err
echo.
echo Done! APK: build\app\outputs\flutter-apk\app-release.apk
start "" "build\app\outputs\flutter-apk"
goto :eof
:err
echo Build failed. Run "flutter doctor" and fix any issues.
pause
