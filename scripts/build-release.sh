#!/usr/bin/env sh
set -e

REQUESTED_VERSION="${1:?usage: build-release.sh <version>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# The generated project gets its version from project.yml. A release tag
# must match it rather than silently overriding both bundle versions.
SETTINGS=$(xcodebuild -project "$ROOT/minimon.xcodeproj" -target minimon -configuration Release -showBuildSettings)
VERSION=$(printf '%s\n' "$SETTINGS" | awk '$1 == "MARKETING_VERSION" {print $3; exit}')
if ! printf '%s\n' "$VERSION" | grep -Eq '^0[.]0[.][1-9][0-9]*$' || [ "$REQUESTED_VERSION" != "$VERSION" ]; then
  echo "Expected the project version $VERSION (0.0.N). Check project.yml and regenerate with xcodegen." >&2
  exit 1
fi
BUILD_DIR="$ROOT/build"
ARCHIVE="$BUILD_DIR/minimon.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
ZIP="$BUILD_DIR/minimon-$VERSION.zip"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

xcodebuild \
  -project "$ROOT/minimon.xcodeproj" \
  -scheme minimon \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE" \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  archive

xcodebuild \
  -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$ROOT/scripts/ExportOptions.plist"

APP="$EXPORT_DIR/minimon.app"

# Stamp the UTC build date before signing — editing Info.plist afterwards breaks
# the signature.
BUILD_DATE=$(date -u +%Y-%m-%d)
/usr/libexec/PlistBuddy -c "Set :MinimonBuildDate $BUILD_DATE" "$APP/Contents/Info.plist"

codesign --force --deep --sign - "$APP"

ditto -c -k --keepParent "$APP" "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | awk '{print $1}')

echo "VERSION=$VERSION"
echo "ZIP=$ZIP"
echo "SHA256=$SHA"
