#!/bin/bash
set -euo pipefail
out=$(mktemp -d)
app="$out/Payload/DwelGram.app"
mkdir -p "$app"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
target=arm64-apple-ios16.0
src=Telegram/Telegram-iOS
# Only the palette is needed here. Peer lookup in the same file depends on TelegramCore.
sed -e '/^import TelegramCore/d' -e '/^public let avatarPlaceholderGrayscaleColors/,$d' submodules/AvatarPlaceholderColors/Sources/AvatarPlaceholderColors.swift > "$out/Palette.swift"
xcrun clang -isysroot "$sdk" -target "$target" -DDWELGRAM=1 -c "$src/main.m" -o "$out/main.o"
xcrun swiftc -sdk "$sdk" -target "$target" -swift-version 5 -parse-as-library -D DWEL_IPA -module-name DwelGram "$src/Application.swift" "$src"/DwelGram/*.swift "$out/Palette.swift" "$out/main.o" -framework UIKit -o "$app/DwelGram"
python3 - "$app" <<'PY'
import os,plistlib,sys
with open(sys.argv[1]+'/Info.plist','wb') as f:
    plistlib.dump(dict(CFBundleName="DwelGram",CFBundleDisplayName="DwelGram",
        CFBundleIdentifier="org.dwelgram.mobile",CFBundleExecutable="DwelGram",
        CFBundlePackageType="APPL",CFBundleInfoDictionaryVersion="6.0",
        CFBundleShortVersionString="0.1.0",CFBundleVersion=os.getenv("GITHUB_RUN_NUMBER","1"),
        LSRequiresIPhoneOS=True,MinimumOSVersion="16.0",UIDeviceFamily=[1],
        CFBundleSupportedPlatforms=["iPhoneOS"],UILaunchScreen={}),f)
PY
plutil -lint "$app/Info.plist"
xcrun lipo "$app/DwelGram" -verify_arch arm64
dest="$PWD/DwelGram-unsigned.ipa"
(cd "$out" && zip -qr "$dest" Payload)
unzip -t "$dest"
