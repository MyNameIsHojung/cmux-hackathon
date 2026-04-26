#!/bin/bash
# DMG 패키징 — dist/MomNag.app + Applications 심볼릭 링크
set -e
cd "$(dirname "$0")"

APP_NAME="MomNag"
APP_SRC="dist/${APP_NAME}.app"
DMG_NAME="MomNag-Installer"
DMG_TMP="dist/${DMG_NAME}-tmp.dmg"
DMG_FINAL="dist/${DMG_NAME}.dmg"
STAGING="dist/dmg_staging"

if [ ! -d "$APP_SRC" ]; then
    echo "❌ ${APP_SRC} 가 없습니다. 먼저 ./make_release.sh 실행하세요."
    exit 1
fi

rm -rf "$STAGING" "$DMG_TMP" "$DMG_FINAL"
mkdir -p "$STAGING"

# .app 복사
cp -R "$APP_SRC" "$STAGING/"

# /Applications 심볼릭 링크
ln -s /Applications "$STAGING/Applications"

# README
cat > "$STAGING/설치 방법.txt" <<'EOF'
엄마의 잔소리 설치 방법

1. 좌측의 MomNag.app을 우측의 Applications 폴더로 드래그 앤 드롭
2. /Applications/MomNag.app 더블클릭으로 실행
3. 첫 실행 시:
   - Google AI API 키 입력 (https://aistudio.google.com/apikey)
   - 캘린더 권한 "허용" 클릭
4. 메뉴바 우측 상단에 엄마 아이콘이 나타나면 완료!

문제 발생 시: 앱 메뉴 → "데몬 재시작" 클릭
EOF

# DMG 생성
echo "💿 DMG 생성 중..."
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -ov -format UDZO "$DMG_FINAL"

# 정리
rm -rf "$STAGING"

echo
echo "✅ DMG 생성 완료: $DMG_FINAL"
ls -lh "$DMG_FINAL"
