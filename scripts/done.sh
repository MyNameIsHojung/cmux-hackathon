#!/bin/bash
# 단축키 바인딩용 — 모든 진행 중 일정을 "했어!" 처리
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
"$PROJECT_DIR/bin/mom-nag" done
