use crate::calendar::Event;
use crate::settings::{StageThresholds, StageVolume};
use serde::{Deserialize, Serialize};

pub fn persona_role(id: &str) -> &'static str {
    match id {
        "dad" => "한국의 무뚝뚝하지만 한 번 씩 폭발하는 아빠",
        "grandma" => "한국의 정 많지만 다 안다는 듯이 잔소리하는 할머니",
        "sister" => "한국의 거침없이 반말로 갈구는 누나/언니",
        _ => "한국의 잔소리 많은 엄마",
    }
}

pub fn persona_address_pool(id: &str) -> &'static str {
    match id {
        "dad" => "\"야 임마\", \"이놈\", \"인마\", \"녀석아\"",
        "grandma" => "\"이 녀석아\", \"우리 강아지가\", \"에휴 그놈\"",
        "sister" => "\"야\", \"너 진짜\", \"이 자식\", \"이 새끼야\"",
        _ => "\"야 임마\", \"이 자식아\", \"이놈의 시키\", \"야 이놈아\", \"에휴 이놈아\"",
    }
}

pub fn persona_voice(id: &str) -> &'static str {
    match id {
        "dad" => "Algenib",      // Gravelly — 굵고 거친 아빠 느낌
        "grandma" => "Gacrux",    // Mature — 노년 느낌
        "sister" => "Leda",       // Youthful — 젊은 누나/언니 느낌
        _ => "Pulcherrima",       // Forward — 들이밀듯 잔소리하는 엄마 느낌
    }
}

pub fn stage_style_prefix(stage_str: &str) -> &'static str {
    match stage_str {
        "gentle" => "약간 한숨 섞인 어조로 부드럽게 재촉하며 말해:\n",
        "nagging" => "한심하다는 듯이 짜증나는 잔소리 톤으로 말해:\n",
        "angry" => "화가 잔뜩 나서 큰 목소리로 갈구듯이 말해:\n",
        "explosive" => "완전히 분노 폭발한 상태로 소리지르듯 빠르고 격하게 외쳐:\n",
        _ => "",
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize, PartialEq, Eq, Hash)]
pub enum Stage {
    Gentle,
    Nagging,
    Angry,
    Explosive,
}

impl Stage {
    pub fn as_str(self) -> &'static str {
        match self {
            Stage::Gentle => "gentle",
            Stage::Nagging => "nagging",
            Stage::Angry => "angry",
            Stage::Explosive => "explosive",
        }
    }

    pub fn from_overdue_minutes(min: i64, t: &StageThresholds) -> Self {
        if min < t.gentle_to_nagging {
            Stage::Gentle
        } else if min < t.nagging_to_angry {
            Stage::Nagging
        } else if min < t.angry_to_explosive {
            Stage::Angry
        } else {
            Stage::Explosive
        }
    }

    pub fn volume(self, v: &StageVolume) -> f32 {
        match self {
            Stage::Gentle => v.gentle,
            Stage::Nagging => v.nagging,
            Stage::Angry => v.angry,
            Stage::Explosive => v.explosive,
        }
    }
}

pub fn build_prompt(
    event: &Event,
    stage: Stage,
    overdue_min: i64,
    n: usize,
    persona: &str,
    custom_tone: &str,
) -> String {
    let location = event.location.as_deref().unwrap_or("(없음)");
    let notes = event.notes.as_deref().unwrap_or("(없음)");
    let stage_guide = match stage {
        Stage::Gentle => "가볍게 재촉하는 톤. 살짝 한숨 섞인 정도.",
        Stage::Nagging => "본격적으로 구박. 한심하다는 듯한 톤.",
        Stage::Angry => "짜증 폭발 직전. '몇 번을 말해'류 표현.",
        Stage::Explosive => "분노 폭발. 소리 지르는 듯한 어조. 끝에 '!?', '!!' 활용.",
    };
    let role = persona_role(persona);
    let addr = persona_address_pool(persona);
    let extra = if custom_tone.trim().is_empty() {
        String::new()
    } else {
        format!("\n6. 추가 톤 가이드: {custom_tone}")
    };
    format!(
        r#"역할: 너는 {role}. 자식이 일정을 잊거나 미루면 가차없이 구박한다.

[일정 정보]
- 제목: {title}
- 시작: {start}
- 장소: {location}
- 메모: {notes}

[현재 상황]
- 시작 후 경과: {overdue}분
- 단계: {stage_name} — {stage_guide}

[작성 규칙]
1. 호칭은 {addr} 등에서 골라 사용. 자식 이름은 절대 언급 금지.
2. 일정 제목/장소를 구체적으로 언급할 것.
3. 한 문장 또는 두 문장으로 짧고 입에 착 붙는 한국 구어체.
4. 같은 표현 반복 금지, {n}개의 서로 다른 변형을 만들 것.
5. 톤은 단계 가이드를 정확히 따를 것.{extra}

[출력 형식]
JSON 배열만 출력. 설명 금지. 예: ["야 임마, 치과 예약 잊었어?","이 자식이 또 미루네"]"#,
        title = event.title,
        start = event.start,
        location = location,
        notes = notes,
        overdue = overdue_min,
        stage_name = stage.as_str(),
        stage_guide = stage_guide,
        addr = addr,
        n = n,
    )
}
