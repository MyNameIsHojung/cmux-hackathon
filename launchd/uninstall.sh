#!/bin/bash
set -e
launchctl bootout "gui/$(id -u)/com.hojung.momnag" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/com.hojung.momnag.plist"
echo "✓ 엄마의 잔소리 데몬 제거 완료"
