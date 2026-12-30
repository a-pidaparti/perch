#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=../Perch.app
mkdir -p "$app/Contents/MacOS" .build
compile() {
 swiftc -swift-version 5 -sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk -target arm64-apple-macos26 -module-cache-path "$PWD/.build/modules" "$@"
}
compile Sources/Perch/Core.swift Tests/PerchTests/main.swift -o .build/check
.build/check
compile Sources/Perch/*.swift -o .build/Perch
cp .build/Perch "$app/Contents/MacOS/"
cp Info.plist "$app/Contents/"
r="$app/Contents/Resources"
mkdir -p "$r/MediaRemoteAdapter.framework"
cp Vendor/bin/*.pl Vendor/LICENSE "$r/"
clang -isysroot /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk -dynamiclib -fobjc-arc -IVendor/src -IVendor/include Vendor/src/{adapter,private,utility}/*.m -framework AppKit -framework Foundation -framework UniformTypeIdentifiers -o "$r/MediaRemoteAdapter.framework/MediaRemoteAdapter"
codesign --force --sign - "$r/MediaRemoteAdapter.framework/MediaRemoteAdapter"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
