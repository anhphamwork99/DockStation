#!/bin/bash
set -euo pipefail

# Build and package Dock Station as .dmg
# Usage: ./scripts/build-dmg.sh [--skip-build]

APP_NAME="DockStation"
SCHEME="DockStation"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
XCODE_PROJECT="$PROJECT_DIR/DockStation.xcodeproj"
BUILD_DIR="$PROJECT_DIR/build"
ARCHIVE_PATH="$BUILD_DIR/$APP_NAME.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
DMG_DIR="$BUILD_DIR/dmg-staging"
DMG_OUTPUT="$BUILD_DIR/$APP_NAME.dmg"

SKIP_BUILD=false
if [[ "${1:-}" == "--skip-build" ]]; then
  SKIP_BUILD=true
fi

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo " Dock Station — Build & Package"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Step 1: Clean previous build
echo ""
echo "🧹 Cleaning previous build..."
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

if [ "$SKIP_BUILD" = false ]; then
  # Step 2: Archive
  echo ""
  echo "📦 Building release archive..."
  xcodebuild archive \
    -project "$XCODE_PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    CODE_SIGN_IDENTITY="-" \
    CODE_SIGNING_ALLOWED=NO \
    2>&1 | grep -E "(BUILD|ARCHIVE|error:)" || true

  if [ ! -d "$ARCHIVE_PATH" ]; then
    echo "❌ Archive failed"
    exit 1
  fi

  echo "✅ Archive created"

  # Step 3: Export .app from archive
  echo ""
  echo "📱 Extracting .app..."
  APP_PATH="$ARCHIVE_PATH/Products/Applications/$APP_NAME.app"

  if [ ! -d "$APP_PATH" ]; then
    # Try alternative path
    APP_PATH=$(find "$ARCHIVE_PATH" -name "*.app" -type d | head -1)
  fi

  if [ -z "$APP_PATH" ] || [ ! -d "$APP_PATH" ]; then
    echo "❌ .app not found in archive"
    exit 1
  fi

  mkdir -p "$EXPORT_DIR"
  cp -R "$APP_PATH" "$EXPORT_DIR/$APP_NAME.app"
  echo "✅ Exported: $EXPORT_DIR/$APP_NAME.app"
else
  echo "⏭️  Skipping build (--skip-build)"

  # Look for existing .app
  APP_PATH=$(find "$PROJECT_DIR" -path "*/Build/Products/Release/$APP_NAME.app" -type d 2>/dev/null | head -1)
  if [ -z "$APP_PATH" ]; then
    echo "❌ No .app found. Build first without --skip-build"
    exit 1
  fi

  mkdir -p "$EXPORT_DIR"
  cp -R "$APP_PATH" "$EXPORT_DIR/$APP_NAME.app"
  echo "✅ Using existing build: $APP_PATH"
fi

# Step 4: Create .dmg
echo ""
echo "💿 Creating .dmg..."

mkdir -p "$DMG_DIR"
cp -R "$EXPORT_DIR/$APP_NAME.app" "$DMG_DIR/"

# Create Applications symlink for drag-to-install
ln -sf /Applications "$DMG_DIR/Applications"

# Create DMG
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_DIR" \
  -ov \
  -format UDZO \
  "$DMG_OUTPUT" \
  2>&1 | grep -v "^$" || true

if [ ! -f "$DMG_OUTPUT" ]; then
  echo "❌ DMG creation failed"
  exit 1
fi

# Step 5: Copy to releases/
mkdir -p "$PROJECT_DIR/releases"
cp "$DMG_OUTPUT" "$PROJECT_DIR/releases/$APP_NAME.dmg"

# Step 6: Summary
DMG_SIZE=$(du -h "$DMG_OUTPUT" | cut -f1)

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo " ✅ Build Complete"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo " 📦 DMG: $DMG_OUTPUT"
echo " 📦 Release: $PROJECT_DIR/releases/$APP_NAME.dmg"
echo " 📏 Size: $DMG_SIZE"
echo ""
echo " To install: Open .dmg → drag to Applications"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
