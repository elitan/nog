#!/bin/zsh
set -e
cd "${0:A:h}"
mkdir -p Nog.app/Contents/MacOS Nog.app/Contents/Resources
cp Nog.icns Nog.app/Contents/Resources/
cat > Nog.app/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.nog</string>
<key>CFBundleName</key><string>Nog</string>
<key>CFBundleExecutable</key><string>Nog</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleIconFile</key><string>Nog</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
P
swiftc -O -swift-version 5 -enable-bare-slash-regex -target "$(uname -m)-apple-macos14.0" *.swift -o Nog.app/Contents/MacOS/Nog
codesign --force -s - Nog.app
