#!/bin/sh
# Builds, self-tests and installs ~/Applications/NotchAwake.app.
set -e
cd "$(dirname "$0")"
# Built outside this folder: iCloud tags files in Documents, which breaks code signing.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/NotchAwake.app"
mkdir -p "$app/Contents/MacOS" ~/Applications
cp -X Info.plist "$app/Contents/"
swiftc -O -target arm64-apple-macos26.0 Sources/*.swift -o "$app/Contents/MacOS/NotchAwake"
codesign --force --sign - "$app"
"$app/Contents/MacOS/NotchAwake" --self-test
rm -rf ~/Applications/NotchAwake.app
mv "$app" ~/Applications/
