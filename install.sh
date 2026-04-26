#!/bin/bash
# 엄마의 잔소리 설치 — dist/MomNag.app을 /Applications/로 복사하고 실행
set -e
cd "$(dirname "$0")"

APP_NAME="MomNag"
APP_SRC="dist/${APP_NAME}.app"
APP_DST="/Applications/${APP_NAME}.app"

if [ ! -d "$APP_SRC" ]; then
    echo "❌ ${APP_SRC} 가 없습니다. 먼저 ./make_release.sh 실행하세요."
    exit 1
fi

echo "📦 /Applications/ 에 설치 중..."

# 기존 데몬 정지
launchctl bootout "gui/$(id -u)/com.hojung.momnag" 2>/dev/null || true

# 기존 앱 종료
pkill -f "/Applications/${APP_NAME}.app" 2>/dev/null || true
sleep 1

# 복사 (덮어쓰기)
rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"

echo "✅ 설치 완료: $APP_DST"
echo
echo "🚀 앱 실행..."
open "$APP_DST"

echo
echo "📌 첫 실행 시 안내:"
echo "  1. API 키 입력 다이얼로그가 뜨면 Google AI API 키 입력"
echo "  2. 캘린더 권한 다이얼로그가 뜨면 '허용' 클릭"
echo "  3. 메뉴바 우측 상단에 엄마 아이콘 확인"
echo
echo "데몬 로그:  ~/Library/Application Support/MomNag/momnag.out.log"
echo "제거:      ./uninstall.sh"
