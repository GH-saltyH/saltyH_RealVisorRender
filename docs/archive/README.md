# docs/archive — 옛 RainFX(v1)와 P0 기록

2026-12-10 옛 RainFX 정리 단계 5(TRAIL_REVIEW3 §265e, [정리 계획](../RAINFX_LEGACY_REMOVAL_PLAN.md))에서 옮긴 기록이다. 앱은 이 폴더를 읽지 않는다.

| 폴더 | 내용 |
|---|---|
| `rainfx_v1/` | v1 RainFX 설계 / 단계 문서 276개. s62–s282 단계 문서, 꼬리 / 필름 / smear / 물 필드 / 오버레이 / stage probe 문서 등. |
| `p0/runtime/s282`, `p0/probes/s151`, `p0/prototypes/s144–s278` | 옛 P0 연속 물리 프리뷰의 Lua 코드. 단계 2에서 실행 연결(`s282ProductUI`)을 지웠고, 단계 4에서 점검 도구의 의존을 끊었다. |

- **고른 기준:** `RAINFX_V2_*`가 아니고, 실행 코드(Lua / HLSL, 주석 포함)가 이름으로 가리키지 않는 RainFX 문서를 옮겼다. 실행 코드가 가리키는 `RAINFX_VISOR_LAYER.md`, `RAINFX_VISOR_GLASS.md`, `RAINFX_SMEAR_MASK.md`, `RAINFX_TRAIL_REFRACTION.md`, `RAINFX_CSP728_RE2_OPTIMAL_PLAN.md`는 `docs/`에 남겼다.
- **링크:** 옮기면서 Markdown 링크와 `docs/…` 경로 표기를 새 위치로 고쳤다. 깨진 상대 링크 수는 옮기기 전과 같다(원래 있던 4개).
- **P0 코드 안의 경로:** P0 Lua 파일 안의 `docs/prototypes/…` 같은 경로 문자열은 고치지 않았다. 다시 실행하려면 경로를 되돌려야 한다.
- **문서 안의 "현재 / 다음":** 작성 당시의 기록이다. 지금 상태는 [README](../../README.md)와 [TRAIL_REVIEW3](../RAINFX_V2_TRAIL_REVIEW3.md)를 본다.
