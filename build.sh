#!/bin/bash
set -e
cd "$(dirname "$0")"

mkdir -p bin audio_cache data

echo "🔨 Swift 캘린더 리더 빌드 중..."
swiftc -O \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker swift-cal/Info.plist \
    swift-cal/cal_reader.swift -o bin/cal_reader
codesign --force --sign - --identifier com.hojung.momnag.cal-reader bin/cal_reader
echo "✓ bin/cal_reader (signed)"

echo "🔨 Rust 데몬 빌드 중..."
cargo build --release
cp target/release/mom-nag bin/mom-nag
echo "✓ bin/mom-nag"

echo ""
echo "✅ 빌드 완료"
echo ""
echo "사용법:"
echo "  ./bin/mom-nag list          # 오늘 일정 목록"
echo "  ./bin/mom-nag test          # TTS 동작 테스트"
echo "  ./bin/mom-nag test-nag      # 잔소리 생성+재생 테스트"
echo "  ./bin/mom-nag done          # 진행 중 일정 모두 완료 처리"
echo "  ./bin/mom-nag run           # 데몬 실행"
