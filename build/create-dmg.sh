#!/usr/bin/env bash
# Usage: ./build/create-dmg.sh
# Requires: Xcode command line tools, create-dmg (brew install create-dmg)
set -euo pipefail

APP_NAME="ImageClip"
VERSION="1.0.0"
BUILD_DIR="build/Release"
DMG_NAME="${APP_NAME}-${VERSION}.dmg"

echo "▶ Building..."
xcodebuild -project ${APP_NAME}.xcodeproj \
  -scheme ${APP_NAME} \
  -configuration Release \
  -archivePath build/${APP_NAME}.xcarchive \
  archive

xcodebuild -exportArchive \
  -archivePath build/${APP_NAME}.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath ${BUILD_DIR}

echo "▶ Creating DMG..."
create-dmg \
  --volname "${APP_NAME}" \
  --window-size 540 380 \
  --icon-size 128 \
  --icon "${APP_NAME}.app" 130 190 \
  --hide-extension "${APP_NAME}.app" \
  --app-drop-link 400 190 \
  "${DMG_NAME}" \
  "${BUILD_DIR}/${APP_NAME}.app"

echo "✓ Created ${DMG_NAME}"
