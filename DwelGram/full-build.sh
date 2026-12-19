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
git submodule update --init --jobs 6 --depth 1 -- $(git ls-files -s | awk '$1=="160000" && $4!="third-party/tinyasr/tinyasr" {print $4}')
asr=third-party/tinyasr/tinyasr
if ! test -f "$asr/src/lib.rs"; then
    git clone --no-checkout --filter=blob:none --depth 1 https://github.com/dkaraush/tinyasr.git "$asr"
    git -C "$asr" sparse-checkout set src include
    git -C "$asr" fetch --filter=blob:none --depth 1 origin "$(git rev-parse HEAD:$asr)"
    git -C "$asr" checkout --detach FETCH_HEAD
fi
python3 DwelGram/assets.py DwelGram/Assets
python3 - <<'PY'
import json
config=json.load(open("build-system/template_minimal_development_configuration.json"))
config.update(bundle_id="org.dwelgram",api_id="0",api_hash="0"*32,team_id="0000000000",app_specific_url_scheme="dwelgram")
with open("build-input-dwel.json","w") as out:
    json.dump(config,out)
PY
# Keep AVFoundation deprecations visible without failing the compatibility build.
for module in ICloudResources MediaPlayer TextInputMenu ShareItems TelegramUI/Components/{Chat/ChatInputDictation,MediaEditor,TextFieldComponent,ChatMediaEditorScreen}; do
    sed -i '' '/"-warnings-as-errors",/d' "submodules/$module/BUILD"
done
echo "Compiling full //Telegram:DwelGram dependency graph"
python3 build-system/Make/Make.py --overrideXcodeVersion --cacheDir="$HOME/telegram-bazel-cache" build \
  --configurationPath=build-input-dwel.json --xcodeManagedCodesigning \
  --buildNumber="${GITHUB_RUN_NUMBER:-1}" --configuration=debug_sim_arm64 --continueOnError --target=//Telegram:DwelGram
