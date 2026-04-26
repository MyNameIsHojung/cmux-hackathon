#!/bin/bash
# 릴리즈 빌드 — dist/MomNag.app 생성
set -e
cd "$(dirname "$0")"

VERSION="${1:-1.0.0}"
BUNDLE_ID="com.hojung.momnag"
APP_NAME="MomNag"
APP="dist/${APP_NAME}.app"

echo "🍌 엄마의 잔소리 v${VERSION} 빌드 시작"
echo

# 1. 이전 결과 정리
rm -rf dist
mkdir -p dist

# 2. Rust 데몬 빌드
echo "🔨 [1/5] Rust 데몬 빌드..."
cargo build --release 2>&1 | tail -3

# 3. Swift 캘린더 리더 빌드 (Info.plist 임베드)
echo "🔨 [2/5] Swift 캘린더 리더 빌드..."
swiftc -O \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker swift-cal/Info.plist \
    swift-cal/cal_reader.swift -o dist/cal_reader

# 4. Swift UI 빌드
echo "🔨 [3/5] Swift UI 앱 빌드..."
swiftc -O swift-cal/MomNagUI.swift -o dist/MomNag -framework Cocoa

# 5. 이미지 자산 확인 (없으면 생성)
echo "🔨 [4/5] 이미지 자산 확인..."
if [ ! -f assets/tray_idle.png ] || [ ! -f assets/stage_explosive.png ]; then
    echo "  이미지 누락 — Nano Banana로 생성"
    ./scripts/gen_images.sh
fi

# 6. .app 번들 구성
echo "🔨 [5/5] .app 번들 패키징..."
mkdir -p "${APP}/Contents/MacOS"
mkdir -p "${APP}/Contents/Resources"

# 메인 실행 파일 (UI)
cp dist/MomNag "${APP}/Contents/MacOS/${APP_NAME}"

# 리소스: 데몬, 캘린더 리더, 이미지, 템플릿
cp target/release/mom-nag "${APP}/Contents/Resources/mom-nag"
cp dist/cal_reader "${APP}/Contents/Resources/cal_reader"
cp -R assets "${APP}/Contents/Resources/"
cp launchd/com.hojung.momnag.plist.template "${APP}/Contents/Resources/"

# Info.plist 작성
cat > "${APP}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}.ui</string>
    <key>CFBundleName</key><string>엄마의 잔소리</string>
    <key>CFBundleDisplayName</key><string>엄마의 잔소리</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>LSUIElement</key><true/>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>"오늘 일정 보기" 메뉴를 통해 Terminal을 여는 데 사용됩니다.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>오늘의 일정을 읽어 잔소리를 발사하기 위해 캘린더 접근이 필요합니다.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>오늘의 일정을 읽어 잔소리를 발사하기 위해 캘린더 접근이 필요합니다.</string>
</dict>
</plist>
EOF

# cal_reader도 별도 Info.plist 임베드 + 번들 ID 부여 (TCC용)
cp swift-cal/Info.plist "${APP}/Contents/Resources/cal_reader.plist"

# 코드 사이닝 (ad-hoc)
codesign --force --sign - --identifier "${BUNDLE_ID}.cal-reader" "${APP}/Contents/Resources/cal_reader"
codesign --force --sign - --identifier "${BUNDLE_ID}.daemon" "${APP}/Contents/Resources/mom-nag"
codesign --force --deep --sign - --identifier "${BUNDLE_ID}.ui" "${APP}"

# 임시 파일 정리
rm -f dist/MomNag dist/cal_reader

echo
echo "✅ 빌드 완료: ${APP}"
ls -la "${APP}/Contents/"
echo
echo "다음 단계:"
echo "  설치:    ./install.sh"
echo "  DMG:     ./make_dmg.sh"
