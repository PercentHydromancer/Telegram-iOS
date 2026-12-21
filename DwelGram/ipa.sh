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
# Compile the original bubble corner rules from TelegramPresentationData in the preview.
{
    echo 'import UIKit'
    sed -n '/^public enum MessageBubbleImageNeighbors {/,/^}/p; /^public func messageBubbleArguments(/,/^}/p' submodules/TelegramPresentationData/Sources/ChatMessageBubbleImages.swift
} > "$out/Bubble.swift"
xcrun clang -isysroot "$sdk" -target "$target" -DDWELGRAM=1 -c "$src/main.m" -o "$out/main.o"
intro=submodules/RMIntro
# Compile the same pure layout calculations for the standalone simulator.
sed -e '/^import Display$/d' -e 's/scale: CGFloat = UIScreenScale/scale: CGFloat = UIScreen.main.scale/' submodules/TelegramUI/Components/TabBarLayout/Sources/TabBarItemsLayout.swift > "$out/TabFrames.swift"
echo 'private func floorToScreenPixels(_ x: CGFloat) -> CGFloat { let s = UIScreen.main.scale; return floor(x * s) / s }' >> "$out/TabFrames.swift"
sed -n '/^public enum ProfileCurve {/,/^}/p; /^public enum ProfileCollapseMetrics {/,/^}/p' submodules/TelegramUI/Components/PeerInfo/ProfileModel/Sources/ProfileCollapse.swift >> "$out/TabFrames.swift"
cp "$src"/Resources/intro/*.png "$app/"
cp DwelGram/Assets/*.png "$app/"
cp DwelGram/Assets/*.apng "$app/"
# Full builds already include these PremiumUI resources via the Telegram target.
cp submodules/PremiumUI/Resources/{particles.png,badgestar.png,texture.jpg,diagonal_shine.png,flecks.jpg} "$app/"
cp submodules/TelegramUI/Resources/emoji1.txt "$app/DwelEmoji.txt"
flags=(-isysroot "$sdk" -target "$target" -DDWEL_STANDALONE -I"$intro/PublicHeaders/RMIntro" -Wno-deprecated-declarations)
while IFS= read -r dir; do flags+=("-I$dir"); done < <(find "$intro/Sources" -type d)
mkdir -p "$out/native"
while IFS= read -r file; do
    opts=()
    if [[ "$file" == *.m ]]; then opts+=(-fobjc-arc); fi
    xcrun clang "${flags[@]}" ${opts[@]+"${opts[@]}"} -c "$file" -o "$out/native/$(basename "$file").o"
done < <(find "$intro/Sources" \( -name '*.c' -o -name '*.m' \))
python3 DwelGram/assets.py "$app"
cp -R submodules/lottie-ios/Sources "$out/Lottie"
sed -i '' '/^import Display/d' "$out/Lottie/Public/Animation/AnimationView.swift"
find "$out/Lottie" -name '*.swift' > "$out/sources"
echo submodules/Display/Source/DisplayLinkAnimator.swift >> "$out/sources"
files=()
while IFS= read -r file; do files+=("$file"); done < "$out/sources"
ls -d /Applications/Xcode*.app
xcrun swiftc -sdk "$sdk" -target "$target" -swift-version 5 -whole-module-optimization -emit-module -emit-module-path "$out/Lottie.swiftmodule" -emit-library -static -module-name Lottie "${files[@]}" -o "$out/libLottie.a"
xcrun swiftc -I "$out" -L "$out" -lLottie -sdk "$sdk" -target "$target" -swift-version 5 -parse-as-library -D DWEL_IPA -module-name DwelGram "$src/Application.swift" "$src"/DwelGram/*.swift submodules/TelegramUI/Components/PeerInfo/ProfileModel/Sources/{ProfileHeaderLayout,ProfileMusicIsland,ProfilePull}.swift "$out/TabFrames.swift" "$out/Palette.swift" "$out/Bubble.swift" "$out/main.o" "$out"/native/*.o -import-objc-header "$intro/PublicHeaders/RMIntro/RMIntroViewController.h" -framework GLKit -framework OpenGLES -framework UIKit -o "$app/DwelGram"
python3 - "$app" <<'PY'
import os,plistlib,sys
with open(sys.argv[1]+'/Info.plist','wb') as f:
    plistlib.dump(dict(CFBundleName="DwelGram",CFBundleDisplayName="DwelGram",
        CFBundleURLTypes=[dict(CFBundleURLSchemes=["dwelgram"])],CFBundleIdentifier="org.dwelgram.mobile",CFBundleExecutable="DwelGram",
        CFBundlePackageType="APPL",CFBundleInfoDictionaryVersion="6.0",
        CFBundleIcons=dict(CFBundlePrimaryIcon=dict(CFBundleIconFiles=["BlueIcon"])),CFBundleShortVersionString="0.5.0",CFBundleVersion=os.getenv("GITHUB_RUN_NUMBER","1"),
        NSPhotoLibraryAddUsageDescription="Для сохранения выбранной фотографии профиля.",NSMicrophoneUsageDescription="Для записи голосовых сообщений в DwelGram.",LSRequiresIPhoneOS=True,MinimumOSVersion="16.0",UIDeviceFamily=[1],
        CFBundleSupportedPlatforms=["iPhoneOS"],UILaunchScreen={}),f)
PY
plutil -lint "$app/Info.plist"
xcrun lipo "$app/DwelGram" -verify_arch arm64
dest="$PWD/DwelGram-unsigned.ipa"
(cd "$out" && zip -qr "$dest" Payload)
unzip -t "$dest"
