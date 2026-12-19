#!/bin/bash
set -euo pipefail
version=$(python3 -c 'import json;print(json.load(open("versions.json"))["xcode"])')
if [[ -d "/Applications/Xcode_$version.app" ]]; then
    export DEVELOPER_DIR="/Applications/Xcode_$version.app/Contents/Developer"
fi
if [[ -z "${DEVELOPER_DIR:-}" ]] && [[ -d /Applications/Xcode_26.3.app ]]; then export DEVELOPER_DIR=/Applications/Xcode_26.3.app/Contents/Developer; fi
xcodebuild -version
sw_vers
if [[ $(sw_vers -productVersion | cut -d. -f1) -lt 26 ]]; then echo "SwiftTL requires macOS 26 with this SDK"; exit 1; fi
df -h .
echo "Preparing pinned dependencies"
git submodule update --init --jobs 6 --depth 1 --recursive
python3 DwelGram/check_sources.py
python3 DwelGram/assets.py DwelGram/Assets
python3 - <<'PY'
import json
config=json.load(open("build-system/template_minimal_development_configuration.json"))
config.update(bundle_id="org.dwelgram",api_id="0",api_hash="0"*32,team_id="0000000000",app_specific_url_scheme="dwelgram")
with open("build-input-dwel.json","w") as out:
    json.dump(config,out)
PY
# Keep AVFoundation deprecations visible without failing the compatibility build.
find submodules -name BUILD -type f -exec sed -i '' '/^[[:space:]]*"-warnings-as-errors",/d' {} +
# Xcode 26 crashes optimizing the nested table editing closure.
sed -i '' '/module_name = "RichTextEngineEditor",/,/copts = \[/s/copts = \[/copts = ["-Onone",/' submodules/TelegramUI/Components/RichTextEditor/BUILD
sed -i '' '/module_name = "ShareScreen",/,/copts = \[/s/copts = \[/copts = ["-Onone",/' submodules/TelegramUI/Components/ShareScreen/BUILD
# Match the Swift canImport guard for SDKs before iOS 27.
if [[ ! -d "$(xcrun --sdk iphoneos --show-sdk-path)/System/Library/Frameworks/ScreenCaptureKit.framework" ]]; then
    sed -i '' 's/"-Wl,-weak_framework,ScreenCaptureKit"//' submodules/TelegramCallsUI/BUILD
fi
# Unprovisioned archive for later signing. Do not embed a profile when signing is disabled.
python3 - <<'PATCH'
from pathlib import Path
rule = Path("build-system/bazel-rules/rules_apple/apple/internal/ios_rules.bzl")
text = rule.read_text()
needle = "if platform_prerequisites.platform.is_device:\n        processor_partials.append(\n            partials.provisioning_profile_partial("
assert needle in text
guard = 'if platform_prerequisites.platform.is_device and not (label.name == "DwelGram" and "disable_legacy_signing" in features and not provisioning_profile):'
rule.write_text(text.replace(needle, guard + needle[needle.index("\n"):], 1))
PATCH
echo "Compiling full //Telegram:DwelGram dependency graph"
printf '\nbuild --features=disable_legacy_signing\nbuild --//Telegram:disableProvisioningProfiles\n' >> .bazelrc
python3 build-system/Make/Make.py --overrideXcodeVersion --cacheDir="$HOME/telegram-bazel-cache" build \
  --configurationPath=build-input-dwel.json --xcodeManagedCodesigning \
  --buildNumber="${GITHUB_RUN_NUMBER:-1}" --configuration=release_arm64 --continueOnError --target=//Telegram:DwelGram
ipa=bazel-bin/Telegram/DwelGram.ipa
unzip -tq "$ipa"
unzip -Z1 "$ipa" > "$RUNNER_TEMP/package-files"
for framework in TelegramUI TelegramCore Postbox; do
    grep -E "/Frameworks/[^/]*$framework[^/]*\.framework/" "$RUNNER_TEMP/package-files" >/dev/null
done
unzip -p "$ipa" Payload/DwelGram.app/DwelGram > "$RUNNER_TEMP/dwel-binary"
xcrun lipo "$RUNNER_TEMP/dwel-binary" -verify_arch arm64
xcrun vtool -show-build "$RUNNER_TEMP/dwel-binary" | grep -E 'platform IOS$'
bytes=$(stat -f %z "$ipa")
echo "ARM64 archive bytes $bytes"
if ((bytes > 160000000)); then echo "Archive exceeds 160 MB"; exit 1; fi
cp "$ipa" DwelGram-unsigned.ipa
