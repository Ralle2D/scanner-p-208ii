#!/bin/zsh
# Baut "Scanner P-208II.app" für Apple Silicon.
set -e
cd "$(dirname "$0")"
VERSION="1.10.5"
APP="build/Scanner P-208II.app"

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -parse-as-library -swift-version 5 -target arm64-apple-macos14.0 \
  Sources/*.swift -o "$APP/Contents/MacOS/Scanner"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleName</key><string>Scanner P-208II</string>
  <key>CFBundleDisplayName</key><string>Scanner P-208II</string>
  <key>CFBundleIdentifier</key><string>io.github.ralle2d.scanner-p208ii</string>
  <key>CFBundleExecutable</key><string>Scanner</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSDesktopFolderUsageDescription</key><string>Scans are saved to the desktop.</string>
  <key>NSDocumentsFolderUsageDescription</key><string>Scans can be saved to the Documents folder.</string>
</dict>
</plist>
EOF

if [ -f AppIcon.icns ]; then cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"; fi

# Sprachen: die Ordner sagen macOS, welche Sprachen die App kann (auch für Menüs und Systemfenster)
mkdir -p "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/de.lproj"
cat > "$APP/Contents/Resources/en.lproj/InfoPlist.strings" <<EOF
"NSDesktopFolderUsageDescription" = "Scans are saved to the desktop.";
"NSDocumentsFolderUsageDescription" = "Scans can be saved to the Documents folder.";
EOF
cat > "$APP/Contents/Resources/de.lproj/InfoPlist.strings" <<EOF
"NSDesktopFolderUsageDescription" = "Scans werden auf dem Schreibtisch gespeichert.";
"NSDocumentsFolderUsageDescription" = "Scans können im Dokumente-Ordner gespeichert werden.";
EOF

# Eigenständig: SANE in die App packen
if [ "$1" != "--ohne-sane" ]; then cp -R driver/sane "$APP/Contents/Resources/sane"; chmod +x "$APP/Contents/Resources/sane/bin/scanimage"; fi

codesign --force --deep --sign - "$APP"
echo "Fertig: $APP (Version $VERSION)"
