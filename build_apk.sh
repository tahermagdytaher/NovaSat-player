#!/usr/bin/env bash
set -e
echo "=== NovaSat TV - Build APK ==="
flutter create --platforms=android --org com.novasat --project-name novasat_tv .
flutter pub get
dart run flutter_launcher_icons
flutter build apk --release
echo "Done! APK: build/app/outputs/flutter-apk/app-release.apk"
