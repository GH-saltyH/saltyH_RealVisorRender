# 옛 RainFX(v1) 제거 계획 (2026-12-07, 0.8.0 기준)

RainFX2가 자리를 잡았으므로 옛 RainFX(v1) 경로를 깨끗하게 걷어낸다. 이 문서는 범위, 남겨야 할 공유 기반, 단계, 확인 방법을 정한다. 근거는 TRAIL_REVIEW3 §252–253이다.

## 1. 지금 구조

- **v1의 상태:**
  - RainFX2가 켜지면 `rainfx2Arbitrate`가 `RAIN_ENABLED`를 끈다. v1 시뮬레이션과 그리기는 돌지 않는다.
  - 코드와 설정, UI, 셰이더, 기본값은 그대로 남아 있다. 앱 로드 시 v1 셰이더가 CSP 셰이더 목록에 올라가고, UI 탭과 RUNTIME 키 835개 중 상당수가 v1 몫이다.
- **유리 스택을 부르는 곳이 둘이다:**
  - `glassFallback`: `preparedFrame`이 이번 프레임이 아니면 부른다. RainFX2가 켜진 지금은 이것이 실제 경로다.
  - v1 물방울 그리기 콜백(realvisor.lua `render.on(... RAIN_DYNAMIC_DROP_DRAW_AT_*)`, ≈16371): v1이 프레임을 준비했을 때 'pre' / 'post'를 부른다.
- **RainFX2가 호스트에서 받는 것(`rainfx2Get` ctx):**

  | ctx | 출처 | 처리 |
  |---|---|---|
  | `targetMesh` | `rainTargetMesh`(GLASS_RAINFX) | 남긴다 |
  | `surface` | `rain_surface.lua` | 남긴다. RainFX2 전용 모듈로 옮길지 단계 3에서 판정 |
  | `maskPath` | `textureRainBoundaryMask` | 남긴다 |
  | `housingMask` | `r2HousingMask`(H-mask3) | 남긴다 |
  | `glassProbe` | `r2GlassProbe`(D2 진단) | 진단 전용이다. 단계 4에서 판정 |
  | `surfaceOffset` | `RAIN_DYNAMIC_SURFACE_TEST_OFFSET_M` | 키 이름만 v1 계열이다. 새 이름으로 옮긴다 |

## 2. 규모 (realvisor.lua 21.5k 줄)

| 묶음 | 대략 | 예 |
|---|---|---|
| v1 시뮬레이션 / 상태 | ≈5.7k 줄 | `updateRainGPUState`, `initializeRainGPUState`, `requestRainDynamicStateReadback`, `waterField*`(UpdateTrail, DrawStamps, ImpactSheet, Splash*), `updateBirthMask`, `updateTrailMask`, `smear*`, `gpuSplashRender`, `newTrailMode`, `preparePhysics*` |
| v1 메시 / 표면 테스트 | ≈1.3k 줄 | `initializeRainDynamicSurfaceTest`, `initializeRainDynamicMeshTest`, `applyRainDynamicStateToSurfaceMesh`, `rainDynamicSurface*Lookup`, `updateMergeCommands`, `gpuHeadsRun`, `gpuOverrideWrite` |
| v1 UI | ≈1.6k 줄 | `newTrailUI`(1.0k), `rainUIUpdateProfile` 일부, 도움말 표(`uiHelp`의 RAIN_DYNAMIC_*) |
| P0 / 오버레이 프로브 | ≈1.5k 줄 + docs 트리 | `probeCapture`(1.0k), `rainOverlayHud`, `s282ProductUI`, `docs/archive/p0/runtime/s282`, `docs/archive/p0/probes/s151`, `docs/prototypes/*`(실행 코드 일부) |
| 인라인 HLSL | 45 블록 중 v1 몫 | `RAINFXDYNAMICDROP` 등 |
| RUNTIME 키 | ≈835개 중 ≈350개 | `RAIN_DYNAMIC_WATER/SMEAR/TRAIL/MICRO/DROP/HAZE/BIRTH/IMPACT/MESH/STATE`, `RAIN_GPU_*`, `RAIN_NEW_TRAIL_*`, `RAIN_FILM_*`, `RAIN_PHYSICS_*`, `RAIN_FORCE_*`, `RAIN_SURFACE_COAT_*` |
| Lua 모듈 | 6개 | `rain_birth_gpu`, `rain_birth_model`, `rain_environment`, `rain_film`, `rain_physics_units`, `rain_trails`(`rain_surface`는 1번 표 참고) |
| 셰이더 파일 | 약 30개 | `rainBirth*`, `rainFilm*`, `rainMeta*`, `rainPhysicsSI`, `rainStateEntry`, `rainSurfaceMetric`, `rainTrail*`, `rainVisorDynamicDrop`, `rainVisorScreen`(확인 필요), `rainMirrorWater`(확인 필요) |

- 숫자는 함수 이름으로 묶은 추정이다. 단계 0의 실행 기록으로 확정한다.

## 3. 원칙

- **화면 불변:** 제거 전후 RainFX2 + 바이저 광학 화면이 같아야 한다. debug 0 같은 구도의 전후 스크린샷과 성능 보고서로 비교한다.
- **추측으로 지우지 않는다:** 이름이 v1처럼 보여도 공유 기반인 것이 있다. 예를 들면 `RAIN_DYNAMIC_SHOT_TONE_FRAME_DEPTH_REVERSED`는 V-D와 차폐가 읽고, `RAIN_DYNAMIC_DROP_DRAW_AT_*`는 유리 스택 콜백의 등록 위치를 정한다. 실행 기록과 참조 검사로 판정한다.
- **한 단계 = 한 커밋:** 단계마다 Lua 컴파일, valcheck(셰이더 g* ↔ Lua values), 게임 확인을 거친다.
- **설정 파일:** 지운 키는 ini에 남아도 해가 없다(읽히지 않는다). 정리 도구로 별도로 걷어낸다.

## 4. 단계

### 단계 0: 실행 기록(측정만, 화면 불변)

- 개발용 토글 하나로 함수 진입 기록을 켠다: `rainDynamicSceneCopyState`의 함수와 최상위 로컬 함수를 감싸 호출 횟수를 센다.
- 장면: 콕핏 맑음 / 약한 비 / 폭우 / 밤, 외부 카메라, 미러, UI 탭 전체 열기.
- 결과: "RainFX2 세션에서 한 번도 불리지 않은 함수" 목록을 파일로 남긴다. 이것이 단계 1–3의 삭제 목록이다.
- **구현(2026-12-10, TRAIL_REVIEW3 §265):**
  - realvisor.lua 맨 위의 `RV_TRACE`(전역)가 `debug.sethook('call')`로 모든 Lua 함수 진입을 `source:linedefined`로 센다. 지역 함수와 모듈 함수도 포함된다.
  - 플래그 파일 `tmp/legacy_trace.on`이 있으면 앱 로드부터 기록한다. 그래서 로드 때만 도는 코드도 잡힌다.
  - UI는 RainFX 탭 → 'Legacy trace'다. 장면 이름을 고르고 저장하면 `tmp/legacy_trace_<시각>_<장면>.txt`가 생긴다.
  - `docs/tools/legacy_trace_report.py`가 파일을 합쳐 `tmp/legacy_trace_report.md`를 만든다. 파일별로 한 번도 들어가지 않은 함수(줄, 대략 크기, 이름)와 장면별 커버리지가 나온다.
  - 기록과 분석은 같은 realvisor.lua 판에서 해야 한다(줄 번호 기준).

### 단계 1: 유리 스택 구동 일원화

- `glassFallback`을 유일한 경로로 둔다(이름을 `glassFrame` 등으로 바꾼다).
- v1 물방울 그리기 콜백에서 유리 스택 호출, `preparedFrame` 분기를 걷어낸다.
- 콜백 등록 위치를 정하던 `RAIN_DYNAMIC_DROP_DRAW_AT_*`를 유리 스택 전용 키로 옮긴다.
- 확인: 콕핏 / 외부 / 미러에서 화면 불변, 'Glass pre / post' 측정이 한 번씩만 기록된다.

### 단계 2: v1 시뮬레이션 / 그리기 제거

- 단계 0 목록의 v1 상태, 물 필드, 꼬리 / 마스크, smear, birth, splash, readback, 메시 테스트 함수를 지운다.
- `rainfx2Arbitrate`와 `RAIN_ENABLED`, v1 셰이더 등록(`RAINFXDYNAMICDROP` 등)과 인라인 HLSL, 셰이더 파일, Lua 모듈 6개를 지운다.
- 확인: 셰이더 목록에서 v1 ID가 사라지고 CSP 로그에 경고가 없다. 앱 로드 시간과 메모리 변화도 기록한다.
- **구현(2026-12-10, TRAIL_REVIEW3 §265b):** realvisor.lua 22.5k → 12.1k 줄, 모듈 6개, 셰이더 30개, v1 텍스처 3개. `docs/tools/lua_blocks.py`로 문장 단위 판정과 남은 참조 검사를 했다. v1 표면 메시에 기대던 오버레이 실험과 v1 튜닝 팝업도 함께 지웠다(단계 4에서 옮겨 옴).

### 단계 3: 공유 기반 정리

- `rain_surface.lua`: RainFX2만 쓰는 부분을 남기고, `rainfx2/`로 옮길지 판정한다.
- 톤 / 지오메트리 샷(`shotToneUpdate`, `geometryShot`), `rainOcclusion`: 유리 스택과 V-D가 읽는 것만 남긴다.
- RUNTIME 키: 남는 공유 키를 새 접두어로 옮기고, 기본값 표와 `uiHelp`를 정리한다.
- **구현(2026-12-10, TRAIL_REVIEW3 §265c):** `rainfx2/surface.lua`(검증만), 톤 / 지오메트리 샷 분기와 미호출 차폐 / 프로브 함수 제거, 공유 키 2개를 `RAIN_GLASS_*`로 옮김, 읽히지 않는 기본값 키 446개와 `uiHelp` 67개 제거, 저장 접두어에서 v1 몫 제거.

### 단계 4: UI / 진단 / P0 정리

- `newTrailUI`와 v1 탭을 지운다. P0(`probeCapture`, `rainOverlayHud`, `s282ProductUI`)를 지우고, `docs/runtime` / `docs/probes` / `docs/prototypes`에서 실행 코드 의존을 끊는다.
- `r2GlassProbe`(D2)는 진단 가치가 남았는지 사용자 판단으로 정한다.
- README의 "docs 일부는 실행 코드" 주의를 지운다.
- **구현(2026-12-10, TRAIL_REVIEW3 §265d):** stage probe, s49 그림자 프로브(셰이더 포함), `RAIN_VISOR_OVERLAY` 제거. `runtime_dependencies.json` / `check_project.py` / `check_installation.py`를 실제 실행 파일 기준으로 다시 썼다. `r2GlassProbe`(D2)는 사용자 결정으로 단계 5 커밋에서 지웠다(§265e).

### 단계 5: 설정 / 문서 마무리

- 설정 정리 도구: `settings_mats.ini`에서 코드에 없는 키를 백업 뒤 지운다(지금 84개 + 단계 2–4에서 생기는 것).
- 문서: v1 설계 문서는 `archive/`로 옮기고, docs 색인과 README를 갱신한다.
- **구현(2026-12-10, TRAIL_REVIEW3 §265e):** `docs/tools/prune_settings_mats.py`(dry run / `--apply` + 백업), 저장소 ini에서 읽히지 않는 키 236개 제거. v1 문서 276개를 `docs/archive/rainfx_v1/`, P0 코드 트리를 `docs/archive/p0/`로 옮기고 링크를 고쳤다. D2 유리 프로브도 지웠다. 정리 계획은 여기서 끝난다.

## 5. 위험과 대응

| 위험 | 대응 |
|---|---|
| 이름이 v1인 공유 함수 / 키를 지움 | 단계 0 실행 기록 + 전후 화면 비교 |
| 콜백 등록 순서가 바뀌어 유리 스택 순서가 달라짐 | 단계 1에서 등록 위치를 키 그대로 옮기고, 측정 순서를 확인 |
| main chunk 로컬 변수 한도(200) | 함수를 지우는 쪽이라 여유가 생긴다. 새 코드는 `rainDynamicSceneCopyState` 필드로 둔다 |
| 셰이더 레지스터 / cbuffer 충돌(t13, X3004) | 셰이더 파일을 지운 뒤 valcheck, CSP 로그 확인 |
| 사용자 설치본 ini의 옛 키 | 읽히지 않으므로 해가 없다. 단계 5 도구로 정리 |

## 6. 예상 효과

- 코드: realvisor.lua에서 대략 8–10k 줄, Lua 모듈 6개, 셰이더 파일 약 30개.
- 실행 비용: v1이 이미 꺼져 있어 프레임 비용 변화는 작다. 로드 시간(셰이더 컴파일), 메모리, UI 반응, 유지보수 부담이 준다.
