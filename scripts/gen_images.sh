#!/bin/bash
# Nano Banana로 페르소나별 이미지 생성
set -e
cd "$(dirname "$0")/.."

source .env
MODEL="gemini-2.5-flash-image"
URL="https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent?key=${GOOGLE_API_KEY}"
mkdir -p assets

generate() {
    local name="$1"
    local prompt="$2"
    local out="assets/${name}.png"
    if [ -f "$out" ]; then
        echo "skip ${name} (이미 존재)"
        return
    fi
    echo "🍌 생성 중: ${name}"
    curl -sS -X POST "$URL" \
        -H "Content-Type: application/json" \
        -d "{\"contents\":[{\"parts\":[{\"text\":${prompt}}]}],\"generationConfig\":{\"responseModalities\":[\"IMAGE\"]}}" \
        -o "/tmp/banana_${name}.json"
    python3 -c "
import json, base64, sys
with open('/tmp/banana_${name}.json') as f: r = json.load(f)
parts = r['candidates'][0]['content']['parts']
for p in parts:
    if 'inlineData' in p:
        with open('${out}', 'wb') as f:
            f.write(base64.b64decode(p['inlineData']['data']))
        print('  saved', '${out}')
        break
else:
    print('  ERROR:', r); sys.exit(1)
"
    sleep 1
}

# === 엄마 (mom) — 기존 ===
generate "tray_idle" '"Simple flat-design icon of a Korean mom face, neutral expression, kawaii minimal style, white background, square 512x512, clean lines"'
generate "stage_gentle" '"Cute cartoon Korean mom, gentle reminding expression, slightly raised eyebrow, warm but knowing look, simple flat colors, square 1024x1024, white background"'
generate "stage_nagging" '"Cute cartoon Korean mom, disappointed and nagging expression, hands on hips, simple flat colors, square 1024x1024, white background"'
generate "stage_angry" '"Cute cartoon Korean mom, angry expression with one finger pointing accusingly, frowning, simple flat colors, square 1024x1024, white background"'
generate "stage_explosive" '"Cute cartoon Korean mom, furious expression with steam from ears, mouth wide open shouting, eyes flaming, exaggerated cartoon style, white background"'

# === 아빠 (dad) ===
generate "dad_tray" '"Simple flat-design icon of a Korean dad face, stern stoic expression, short hair, kawaii minimal style, white background, square 512x512"'
generate "dad_gentle" '"Cute cartoon Korean dad, mild concerned expression, arms crossed, short hair, simple flat colors, square 1024x1024, white background"'
generate "dad_nagging" '"Cute cartoon Korean dad, disappointed stern look, frowning, arms crossed, simple flat colors, square 1024x1024, white background"'
generate "dad_angry" '"Cute cartoon Korean dad, angry stern expression, pointing finger, raised voice, simple flat colors, square 1024x1024, white background"'
generate "dad_explosive" '"Cute cartoon Korean dad, furious explosive yelling, red face, vein on forehead, exaggerated cartoon, white background"'

# === 할머니 (grandma) ===
generate "grandma_tray" '"Simple flat-design icon of a Korean grandma face, kind wise expression, gray hair bun, kawaii minimal, white background, square 512x512"'
generate "grandma_gentle" '"Cute cartoon Korean grandma, gentle worried expression, gray hair bun, traditional hanbok hint, simple flat colors, square 1024x1024, white background"'
generate "grandma_nagging" '"Cute cartoon Korean grandma, finger wagging, disapproving look, gray hair bun, simple flat colors, square 1024x1024, white background"'
generate "grandma_angry" '"Cute cartoon Korean grandma, angry frown, hands on hips, gray hair bun, exaggerated stern, white background"'
generate "grandma_explosive" '"Cute cartoon Korean grandma, exploding fury, cane raised, gray hair flying, exaggerated cartoon, white background"'

# === 누나/언니 (sister) ===
generate "sister_tray" '"Simple flat-design icon of a young Korean woman face, slightly annoyed expression, modern hairstyle, kawaii minimal, white background, square 512x512"'
generate "sister_gentle" '"Cute cartoon young Korean sister, mildly annoyed look, eye roll, modern hair, simple flat colors, square 1024x1024, white background"'
generate "sister_nagging" '"Cute cartoon young Korean sister, sassy fed up expression, hand on hip, modern hair, white background"'
generate "sister_angry" '"Cute cartoon young Korean sister, very annoyed pointing, modern style, frowning, white background"'
generate "sister_explosive" '"Cute cartoon young Korean sister, exploding angry yelling, hair flying, modern hipster style, exaggerated, white background"'

# === 칭찬 (praise) — 모든 페르소나 공용 ===
generate "praise_mom" '"Cute cartoon Korean mom, proud loving smile, gentle warm expression, hand reaching out softly, simple flat colors, white background, square 1024x1024"'
generate "praise_dad" '"Cute cartoon Korean dad, proud subtle smile, arms loose, approving nod, simple flat colors, white background"'
generate "praise_grandma" '"Cute cartoon Korean grandma, beaming proud smile, hand on chest, gray hair bun, simple flat colors, white background"'
generate "praise_sister" '"Cute cartoon young Korean sister, slight impressed grin, thumbs up, modern style, white background"'

echo ""
echo "✅ 이미지 생성 완료"
ls -la assets/
