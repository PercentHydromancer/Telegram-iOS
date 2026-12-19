#!/bin/bash
set -euo pipefail
out=$(mktemp -d)
app="$out/Payload/DwelGram.app"
mkdir -p "$app"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
target=arm64-apple-ios16.0
src=Telegram/Telegram-iOS
cp "$src"/BlueIcon.alticon/BlueIcon@*x.png "$app/"
# Only the palette is needed here. Peer lookup in the same file depends on TelegramCore.
sed -e '/^import TelegramCore/d' -e '/^public let avatarPlaceholderGrayscaleColors/,$d' submodules/AvatarPlaceholderColors/Sources/AvatarPlaceholderColors.swift > "$out/Palette.swift"
xcrun clang -isysroot "$sdk" -target "$target" -DDWELGRAM=1 -c "$src/main.m" -o "$out/main.o"
python3 DwelGram/assets.py "$app"
cp -R submodules/lottie-ios/Sources "$out/Lottie"
sed -i '' '/^import Display/d' "$out/Lottie/Public/Animation/AnimationView.swift"
find "$out/Lottie" -name '*.swift' > "$out/sources"
echo submodules/Display/Source/DisplayLinkAnimator.swift >> "$out/sources"
files=()
while IFS= read -r file; do files+=("$file"); done < "$out/sources"
ls -d /Applications/Xcode*.app
xcrun swiftc -sdk "$sdk" -target "$target" -swift-version 5 -whole-module-optimization -emit-module -emit-module-path "$out/Lottie.swiftmodule" -emit-library -static -module-name Lottie "${files[@]}" -o "$out/libLottie.a"
xcrun swiftc -I "$out" -L "$out" -lLottie -sdk "$sdk" -target "$target" -swift-version 5 -parse-as-library -D DWEL_IPA -module-name DwelGram "$src/Application.swift" "$src"/DwelGram/*.swift "$out/Palette.swift" "$out/main.o" -framework UIKit -o "$app/DwelGram"
python3 - "$app" <<'PY'
import os,plistlib,sys
with open(sys.argv[1]+'/Info.plist','wb') as f:
    plistlib.dump(dict(CFBundleName="DwelGram",CFBundleDisplayName="DwelGram",
        CFBundleIdentifier="org.dwelgram.mobile",CFBundleExecutable="DwelGram",
        CFBundlePackageType="APPL",CFBundleInfoDictionaryVersion="6.0",
        CFBundleIcons=dict(CFBundlePrimaryIcon=dict(CFBundleIconFiles=["BlueIcon"])),CFBundleShortVersionString="0.4.0",CFBundleVersion=os.getenv("GITHUB_RUN_NUMBER","1"),
        LSRequiresIPhoneOS=True,MinimumOSVersion="16.0",UIDeviceFamily=[1],
        CFBundleSupportedPlatforms=["iPhoneOS"],UILaunchScreen={}),f)
PY
plutil -lint "$app/Info.plist"
xcrun lipo "$app/DwelGram" -verify_arch arm64
dest="$PWD/DwelGram-unsigned.ipa"
(cd "$out" && zip -qr "$dest" Payload)
unzip -t "$dest"
