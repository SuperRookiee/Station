#!/bin/bash
# 두 앱을 빌드해 Export 폴더에 ipa와 apk를 만들고, 연결된 아이폰에 설치해 실행한다.
#
#   Config/export.sh               빌드, 내보내기, 아이폰 설치·실행
#   Config/export.sh --no-install  아이폰 설치는 건너뛴다
#
# 아이폰이 여러 대면 DEVICE=<UDID>로 고른다. 지정하지 않으면 페어링된 실제 기기 중 첫 번째를 쓴다.
#
# ipa는 Release 구성에 개발용 서명이라, 개발 팀 프로파일에 등록된 기기에만 설치된다.
# apk는 릴리스 빌드를 디버그 키(~/.android/debug.keystore)로 서명한다. 직접 설치해 써 보는 용도이고
# 스토어에 올릴 수 있는 서명이 아니다.
# 두 파일 모두 Config/Secrets.xcconfig의 인증키가 들어가므로 Export 폴더는 저장소에 올리지 않는다.
#
# 중간 산출물과 로그는 build/export에 둔다.
set -euo pipefail

install=1
for arg in "$@"; do
    case "$arg" in
        --no-install) install=0 ;;
        *) echo "모르는 옵션: $arg" >&2; exit 2 ;;
    esac
done

root="$(cd "$(dirname "$0")/.." && pwd)"
work="$root/build/export"
out="$root/Export"
mkdir -p "$work" "$out"

step() { printf '\n==> %s\n' "$1"; }

# 실패하면 로그의 끝부분을 보여 주고 멈춘다.
run() {
    local log="$1"; shift
    if ! "$@" > "$log" 2>&1; then
        tail -40 "$log" >&2
        echo "실패. 전체 로그: $log" >&2
        exit 1
    fi
}

# ---------- iOS ----------

step "iOS 아카이브 (Release)"
archive="$work/Station.xcarchive"
rm -rf "$archive" "$work/ipa"
run "$work/archive.log" xcodebuild -project "$root/Station.xcodeproj" -scheme Station -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" -derivedDataPath "$work/DerivedData" \
    -allowProvisioningUpdates archive

ios_version="$(plutil -extract ApplicationProperties.CFBundleShortVersionString raw "$archive/Info.plist")"
team="$(plutil -extract ApplicationProperties.Team raw "$archive/Info.plist")"

step "ipa 내보내기 (개발용 서명)"
cat > "$work/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>debugging</string>
    <key>signingStyle</key><string>automatic</string>
    <key>teamID</key><string>$team</string>
    <key>thinning</key><string>&lt;none&gt;</string>
</dict>
</plist>
EOF
run "$work/export.log" xcodebuild -exportArchive -archivePath "$archive" -exportPath "$work/ipa" \
    -exportOptionsPlist "$work/ExportOptions.plist" -allowProvisioningUpdates
ipa="$out/Station-$ios_version.ipa"
cp "$work/ipa/Station.ipa" "$ipa"

# ---------- 안드로이드 ----------

step "안드로이드 테스트와 릴리스 빌드"
# JDK 25는 Homebrew에서 PATH에 들어가지 않으므로, JAVA_HOME이 비어 있으면 그 위치를 쓴다.
if [ -z "${JAVA_HOME:-}" ] && [ -d /opt/homebrew/opt/openjdk@25 ]; then
    export JAVA_HOME=/opt/homebrew/opt/openjdk@25
fi
if [ -n "${JAVA_HOME:-}" ]; then
    export PATH="$JAVA_HOME/bin:$PATH"
fi
(cd "$root/android" && run "$work/gradle.log" ./gradlew :core:test :app:testDebugUnitTest :app:assembleRelease --console=plain)

step "apk 정렬과 서명 (디버그 키)"
sdk="$(sed -n 's/^sdk\.dir=//p' "$root/android/local.properties")"
build_tools="$(ls -d "$sdk"/build-tools/*/ | sort -V | tail -1)"
keystore="$HOME/.android/debug.keystore"
[ -f "$keystore" ] || { echo "디버그 키가 없다: $keystore (디버그 빌드를 한 번 하면 생긴다)" >&2; exit 1; }
rm -f "$work/aligned.apk" "$work/signed.apk" "$work/signed.apk.idsig"
"$build_tools/zipalign" -p 4 "$root/android/app/build/outputs/apk/release/app-release-unsigned.apk" "$work/aligned.apk"
run "$work/apksigner.log" "$build_tools/apksigner" sign --ks "$keystore" --ks-key-alias androiddebugkey \
    --ks-pass pass:android --key-pass pass:android --out "$work/signed.apk" "$work/aligned.apk"
run "$work/apksigner-verify.log" "$build_tools/apksigner" verify "$work/signed.apk"
android_version="$("$build_tools/aapt2" dump badging "$work/signed.apk" | sed -n "s/^package:.* versionName='\([^']*\)'.*/\1/p")"
apk="$out/Station-$android_version.apk"
cp "$work/signed.apk" "$apk"

# ---------- 아이폰 설치 ----------

if [ "$install" = 1 ]; then
    step "아이폰에 설치"
    device="${DEVICE:-}"
    if [ -z "$device" ]; then
        xcrun devicectl list devices --json-output "$work/devices.json" > /dev/null 2>&1 || true
        device="$(python3 - "$work/devices.json" <<'EOF'
import json, sys
try:
    devices = json.load(open(sys.argv[1]))["result"]["devices"]
except Exception:
    devices = []
for d in devices:
    hw, conn = d.get("hardwareProperties", {}), d.get("connectionProperties", {})
    if hw.get("reality") == "physical" and hw.get("platform") == "iOS" and conn.get("pairingState") == "paired":
        print(hw["udid"])
        break
EOF
)"
    fi
    if [ -z "$device" ]; then
        echo "페어링된 아이폰을 찾지 못해 설치를 건너뛴다. (DEVICE=<UDID>로 지정할 수 있다)" >&2
    else
        bundle_id="$(plutil -extract ApplicationProperties.CFBundleIdentifier raw "$archive/Info.plist")"
        run "$work/install.log" xcrun devicectl device install app --device "$device" "$archive/Products/Applications/Station.app"
        echo "설치함: $device"
        # 기기가 잠겨 있으면 실행은 실패한다. 설치는 이미 됐으므로 멈추지 않는다.
        if xcrun devicectl device process launch --terminate-existing --device "$device" "$bundle_id" > "$work/launch.log" 2>&1; then
            echo "실행함: $bundle_id"
        else
            echo "앱을 실행하지 못했다 (기기가 잠겨 있을 수 있다). 로그: $work/launch.log" >&2
        fi
    fi
fi

step "끝"
ls -lh "$ipa" "$apk"
