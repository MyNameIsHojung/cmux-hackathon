#!/bin/bash
# 엄마의 잔소리 LaunchAgent 설치 스크립트
set -e

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DATA_DIR="$HOME/Library/Application Support/MomNag"
PLIST_NAME="com.hojung.momnag.plist"
TARGET="$HOME/Library/LaunchAgents/$PLIST_NAME"

echo "📁 프로젝트 디렉토리: $PROJECT_DIR"
echo "📁 데이터 디렉토리: $DATA_DIR"

mkdir -p "$HOME/Library/LaunchAgents"
mkdir -p "$DATA_DIR"

# Use the template form
sed -e "s|__MOMNAG_BIN__|$PROJECT_DIR/bin/mom-nag|g" \
    -e "s|__DATA_DIR__|$DATA_DIR|g" \
    -e "s|__CAL_READER__|$PROJECT_DIR/bin/cal_reader|g" \
    -e "s|__ASSETS_DIR__|$PROJECT_DIR/assets|g" \
    "$PROJECT_DIR/launchd/com.hojung.momnag.plist.template" > "$TARGET"

echo "✓ plist 설치: $TARGET"

# Unload first if already loaded
launchctl bootout "gui/$(id -u)/com.hojung.momnag" 2>/dev/null || true

launchctl bootstrap "gui/$(id -u)" "$TARGET"
launchctl enable "gui/$(id -u)/com.hojung.momnag"
launchctl kickstart -k "gui/$(id -u)/com.hojung.momnag"

echo "✓ launchd 등록 + 시작"
echo ""
echo "상태 확인: launchctl print gui/\$(id -u)/com.hojung.momnag | head"
echo "정지:     launchctl bootout gui/\$(id -u)/com.hojung.momnag"
echo "로그:     tail -f $PROJECT_DIR/data/momnag.out.log"
