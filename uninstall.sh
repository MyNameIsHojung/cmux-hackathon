#!/bin/bash
# 엄마의 잔소리 제거
set -e

echo "🗑  엄마의 잔소리 제거 중..."

# 데몬 정지
launchctl bootout "gui/$(id -u)/com.hojung.momnag" 2>/dev/null || true

# UI 종료
pkill -f "/Applications/MomNag.app" 2>/dev/null || true

# LaunchAgent 제거
rm -f "$HOME/Library/LaunchAgents/com.hojung.momnag.plist"

# 앱 제거
rm -rf "/Applications/MomNag.app"

echo "✓ 데몬 + LaunchAgent + 앱 제거"
echo
echo "사용자 데이터는 보존됩니다 (수동 삭제 필요):"
echo "  ~/Library/Application Support/MomNag/"
echo "  rm -rf ~/Library/Application\\ Support/MomNag"
