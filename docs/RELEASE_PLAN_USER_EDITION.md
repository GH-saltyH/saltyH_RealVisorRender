# RealVisor 일반 사용자 릴리즈 계획 (2026-12-12, 개정 1)

목표: 개발자가 튜닝한 값을 기본값으로 싣는다. 일반 사용자는 Content Manager에 압축 하나를 끌어다 놓아 설치하고, 탭 세 개에서 큼직한 선택만 한다. 개발 기능은 같은 코드 안에 남기고, `dev.flag` 파일이 있을 때만 보인다.

## 0. 확정된 결정 (사용자, 2026-12-12)

| 항목 | 결정 |
|---|---|
| dev 진입 | 앱 폴더의 `dev.flag` 파일 확인만 둔다. 숨은 클릭 같은 방식은 쓰지 않는다 |
| 코드 보호 | 바이너리화와 난독화는 하지 않는다. 동작에 필요한 최소 파일만 공개하고, 문서와 개발 도구는 비공개 |
| 설치 | Content Manager 드래그 앤 드롭, 압축 하나에 앱과 NeckFX 카메라를 함께 담는다. 크기가 허용하면 바이저 KN5까지 넣어 한 번에 설치 |
| 사용자 UI | 탭 세 개(Config / Camera override / Transform). 개발 탭은 이름에 `Dev`를 붙이고 맨 위에 빨간 "Very experimental" 경고를 둔다 |

## 1. 바이너리 / 보호 검토 결과 (요약)

- **Lua 바이트코드:** CSP가 `string.dump`를 막았고, LuaJIT ABI 호환을 보장하지 않는다고 SDK에 명시했다.
- **셰이더:** CSP가 HLSL 소스를 실행 중에 컴파일하므로 소스를 배포해야 한다.
- **결론:** 소스는 어차피 읽을 수 있다. 공개 범위를 실행 파일로 좁히는 정도가 합리적이다.
  - 문서(`docs/`, TRAIL_REVIEW 등), 개발 도구(`docs/tools/`), 원본 에셋(`ModelWorks/`, `texture/**/src`, `orig`)은 비공개 저장소에만 둔다.
  - 공개는 GitHub Release의 zip이다. 필요하면 실행 파일만 있는 별도 공개 저장소도 둘 수 있다.
- **선택:** 빌드에서 Lua 주석을 지우되 줄바꿈은 남긴다. 줄 번호가 원본과 같아서 사용자 오류 로그를 비공개 원본에 그대로 대조할 수 있다.

## 2. 패키지 구조 (원 드롭 설치)

### 2.1 압축 내부

```
RealVisor_<ver>.zip
├─ apps/lua/realvisor/                     ← CSP Lua 앱
│   ├─ manifest.ini, icon.png
│   ├─ realvisor.lua, visor_optics.lua, visor_stack.lua, material_settings.lua,
│   │  native_glass_state.lua, native_glass_occlusion.lua, user_ui.lua(신규)
│   ├─ rainfx2/ (init/physics/spray/surface/weather.lua, shaders/)
│   ├─ shaders/
│   ├─ texture/ (런타임 필요분만, 2.3)
│   ├─ visors/visor_lando_2025Champion_maxquality_diet_face.kn5
│   ├─ designs/default/design.ini
│   └─ defaults/ (settings.ini, settings_mats.ini, storage.ini, presets/*.ini)
└─ extension/lua/cockpit-camera/RealVisorCameras/   ← NeckFX 콕핏 카메라
    ├─ manifest.ini, cockpit.lua
    └─ settings.ini (기본값)
```

- **넣지 않는 것:**
  - `settings.ini`, `settings_mats.ini`(사용자 파일). 업데이트가 사용자 값을 덮지 않게 하려는 것이다.
  - `neck_diag.lua`, `tmp/`, `docs/`, `presets/`(개발 기록), `*.rar`, 미사용 KN5 2개, `*.npz`, `*_src*`, `orig/`.
- **Content Manager:** 압축 루트가 AC 루트(`apps/`, `extension/`) 구조와 같으면 CM이 한 번에 설치하도록 설계한다.
  - **검증 필요(P5):** CM이 `extension/lua/cockpit-camera/` 경로를 함께 설치하는지 실제 CM으로 확인한다.
  - 안 되면 대안이 두 가지다. (a) zip 두 개(앱, 카메라)를 한 Release에 올린다. (b) 하나의 zip을 AC 루트에 직접 풀도록 README에 안내한다.
- **설치 후 사용자가 할 일:**
  - CSP 설정에서 콕핏 카메라 스크립트로 `RealVisorCameras`를 선택한다. 자동으로 바꿀 수는 없다.
  - 앱의 상태 줄이 이 선택 여부를 감지해 안내한다(4.1).

### 2.2 크기 확인

| 구성 | 크기(비압축) |
|---|---|
| 바이저 KN5(`…diet_face.kn5`) | 110.6 MB, 그중 텍스처 95.1 MB(50장) |
| `texture/` 중 코드가 참조하는 파일 | 약 325 MB(`texture/` 전체는 416 MB, 미참조 약 110 MB) |
| Lua, 셰이더, 기타 | 약 1 MB |
| **합계** | **약 440 MB**. DDS(DXT) 압축률을 감안하면 zip은 약 250~350 MB로 예상 |

- **GitHub Release 한도:** 파일 하나가 2 GiB 미만이어야 한다. Release 전체 용량 제한은 없다.
- **결론:** 바이저를 포함한 원 드롭 zip이 한도 안에 충분히 들어간다.
- 줄이는 작업(2.3)은 한도 때문이 아니라 다운로드 크기와 VRAM 절약을 위한 선택이다.

### 2.3 에셋 경량화 (일회성 작업, 선택)

| 대상 | 관찰 | 방안 |
|---|---|---|
| KN5 4K/2K 텍스처 | `BODY_FABRIC_4K_txNormal` 22.4 MB, `Driver_face_HQ_diff.png` 9.3 MB, balaclava PNG 3장 13 MB, `BODY_GLASSLINE_2K_txNormal` 5.6 MB 등 | 메시가 오버레이로만 그려지고 장면에서는 숨겨지면(`visorLayerDrawnSet`) KN5 텍스처는 쓰이지 않는다. 512/256으로 다시 굽는다 |
| KN5와 `texture/GLASS/E1_GEOMETRY/` 중복 | `fabric_txNormal.dds` 22 MB, `face_txDiffuse.png` 9 MB, `balaklava_*` 등이 KN5 안과 별도 폴더에 모두 있다 | 실제로 쓰는 쪽 하나만 고해상도로 남긴다 |
| PNG 텍스처(KN5 안) | 압축되지 않은 PNG가 여러 장 | DDS(BC1/BC3/BC5)로 변환한다 |
| 변형 텍스처 | `fabric_fleece_pbr` v3/v4, `fabric_fleece_detail` v4 등 여러 버전이 함께 있다 | 현재 쓰는 버전만 남긴다 |
| 미참조 파일 | `*_transfer.npz` 3개 62 MB, `coat_scratch_rgba16.png`, `scratch_src_*`, `*_triangles.dds` 등 | 패키지에서 뺀다(빌드 단계에서 자동) |

- **절차:**
  1. 감사: 메시별로 실제 사용 경로(네이티브 / 오버레이 / 미러 / 숨김)를 확인한다. 레거시 셰이더가 은퇴한 메시를 표시한다.
  2. 다시 굽기: Blender/ksEditor에서 KN5를 다시 굽는다.
  3. 해시 갱신: `surface.verify`의 KN5 해시를 갱신한다.
  4. 검사: `check_installation --check-hashes`.
  5. 비교: 시각 A/B(콕핏, 외부, 미러)로 확인한다.
- **주의:** KN5를 다시 구우면 RainFX 표면 데이터의 해시 계약(`surface.verify`)이 바뀐다. 메시 형상과 UV는 그대로 두고 텍스처만 바꾼다.
- **예상 효과:** KN5는 110 MB에서 약 40~50 MB로, 전체 zip은 약 100~150 MB 줄어든다(추정, 감사 후 확정).

## 3. 기본값 탑재

- **흩어진 튜닝 값:**
  - 게임 폴더 `settings.ini`(프로필 3개), `settings_mats.ini`(40개 섹션)
  - `ac.storage`(`camcfg_`, `f6cam_<차>`, `v2c_`, `fovov_`, `rfx2_`)
  - 카메라 확장 `settings.ini`와 CSP 상태 파일
- **모으는 방법:** dev UI의 `Export developer defaults` 버튼이 위 값을 `defaults/`로 내보낸다. 결과는 비공개 저장소에 커밋한다.
- **로드 순서:** 코드 `cfg` → `defaults/*` → 선택한 품질 프리셋 → 사용자 값.
- **사용자 값 저장:** 바꾼 키만 저장한다. 그래서 새 버전의 기본값 개선이 손대지 않은 항목에 자동으로 반영된다.
- **기본값 변경 안내:** `DEFAULTS_VERSION`이 오르면 "새 기본값 적용 / 유지"를 한 번 묻는다.
- **초기화:** 각 탭 아래에 `Reset this tab` 버튼을 둔다.

## 4. 사용자 UI 명세 (요청안과 코드 대응, 검토 의견)

### 4.0 공통

- **창 크기:** 기본 420×520(manifest), 최소 360×400. 탭 하나가 스크롤 없이 이 크기에 들어가도록 줄 수를 맞춘다.
- **켜고 끄기와 프리셋은 한 줄:** `[✓] RainFX2   High | Med | Low`처럼 둔다. 끄면 프리셋을 **흐리게(1안)** 표시하는 것을 권장한다. 줄 높이가 변하지 않아 레이아웃이 튀지 않고, 끄면 무엇을 잃는지도 보인다.
- **새 UI 위치:** `user_ui.lua` 모듈에 만든다. realvisor.lua의 main chunk local 200개 한도를 지키기 위해서다. 상태는 기존 상태 테이블 필드를 쓴다.

### 4.1 (제안) 상태 줄 — 모든 탭 맨 위에 한 줄

`● RealVisor 0.12  |  Profile 1  |  NeckFX ✓  |  ⚠ shader compiling…`

- 탭1의 Sector1(Enable과 활성 프로필 표시)을 여기로 옮겨 모든 탭에서 보이게 하면 줄도 아낀다.
- 경고는 클릭하면 펼쳐진다.
  - CSP 버전 낮음(`ac.getPatchVersionCode()`)
  - 콕핏 카메라가 RealVisorCameras가 아님(카메라 링크의 beat로 감지)
  - 셰이더 컴파일 실패. 조용히 실패하므로, 앱이 상태 문구로 알고 있는 실패를 요약한다.
  - 날씨 스크립트에 비 데이터가 없음

### 4.2 탭1: Config

**Sector1 Enable RealVisor**
- 대응: `activeEnableMode`.
- 의견: 상태 줄로 통합할 것을 권장한다.

**Sector2 Visor Effects**

| UI | 대응 | 의견 |
|---|---|---|
| Visor reflections (내/외부 반사상 On/Off) | `RAIN_VISOR_OPTICS_ENABLED` 계열. 라이저 등 형상 광학은 항상 켜 둔다 | 끄면 어떤 메시가 무엇으로 그려지는지 정리해야 한다(P2) |
| Image quality: Ultra / Very High / High / Med / Low | `RAIN_VISOR_OPTICS_WIDTH` = 4096 / 2048 / 1536 / 1024 / 512 | 해상도 외에 묶을 후보: `RAIN_VISOR_OPTICS_LENS_TAPS`(현재 24), `REFL_WORLD_SHADOW_MAP`(텍셀 단위 그림자맵), H2a 하우징 태양 BVH, `RAIN_VISOR_LAYER_E1_SOURCE_QUALITY`(0~3), `E1_PRIMARY_RESOLVE_SCALE`. 각각 비용을 Render Stats로 측정한 뒤 등급별 표를 확정한다 |
| Depth of Field (V-D) On/Off + High / Med / Low | `RAIN_VISOR_LAYER_VD_TAPS` = 24 / 16 / 12 | V-D는 광학 합성에 필수이므로, DOF Off는 "흐림 최소(taps 최소, CoC 0)"로 구현하고 V-D 경로 자체는 유지한다. 참고: 현재 기본 12는 §209에서 24 대비 0.65~0.70 ms 절약하고 실제 크기에서 차이가 없다는 판단으로 채택됐다. 권장 기본은 Low(12)나 Med(16)이고, Ultra 품질에서는 Off를 권한다 |
| Show in Mirrors | 미러 패스 `tintExtDraw(true)`와 `frameRainDraw(true)`. 미러에서는 오버레이 메시를 숨긴다(`visorLayerPassSwitch`) | 끄면 미러에서 외피 필름과 비 그리기를 건너뛰면 된다. 다만 숨긴 KN5 메시를 미러 패스에서 네이티브로 다시 보이게 하는 폴백이 필요하다. 그렇지 않으면 미러에서 바이저가 빈다. 미러 패스 비용을 먼저 측정해서 0.1 ms 미만이면 UI를 만들지 않는다(요청 조건) |

**Sector3 RainFX**
- 안내: "Requires a CSP weather script with rain (Pure recommended)".
- 근거: 코드는 CSP의 `sim.rainIntensity`와 `rainWetness`를 쓰고, Pure(GAMMA/LCS)에서만 검증했다.
- 요청대로 "Pure 필수"로 쓸지, "권장"으로 쓸지 정해야 한다.

| UI | 대응 | 의견 |
|---|---|---|
| RainFX2 On/Off | RainFX2 전체 + CSP 차량 비(§268 frame rain) 차단/허용 | 요청대로 둘을 함께 묶는다 |
| RainFX2 High / Med / Low | High = 전체 패스. Med와 Low 후보: `sourceScale` 0.5→0.35/0.25, haze 계열(`hzm`/`hzv`/`haze`), `big`·`tailtex` 갱신 주기, 진단 패스 | 진단 패스(`metrics`, `audit`, `sizes`, `dryany`)는 user 모드에서 프리셋과 무관하게 항상 끈다. 패스별 비용을 측정한 뒤 확정한다(P2) |
| 외피 RainFX On/Off | CSP 바이저 표면 비(frame rain on FRAME_MAIN) | |

**Sector4 Visor Type**

| UI | 대응 | 의견 |
|---|---|---|
| 바이저 타입 선택 | `RAIN_VISOR_OPTICS_STACK_PRESET`: 1 clear, 2 light smoke, 3 dark smoke, 4 iridium blue, 5 iridium gold, 6 user RGB, 그리고 외피 미러 코팅 | 사용자에게는 "Clear / Light smoke / Dark smoke / Iridium blue / Iridium gold"만 보이고, User RGB는 dev 전용으로 둔다 |
| [✓] Auto: sunny → 선택한 바이저, 그 외 → Clear | 태양 고도(`sim.lightDirection`), 강수(`sim.rainIntensity`), 구름/안개 조건 | 날씨가 경계값 근처에서 흔들릴 때 바이저가 깜박이지 않도록 히스테리시스와 최소 유지 시간(예: 60 s)을 둔다. 바꾸는 순간에는 0.5 s 페이드를 둔다(제안) |
| 차량·스킨별 저장 | `ac.getCarID()` + `ac.getCarSkinID()` 키의 `ac.storage` | 기록이 없는 차는 마지막 선택이나 기본값을 쓴다 |

**(제안) 그 밖의 큰 토글 후보**
- 확인 결과 사용자에게 의미 있는 것만 넣는다.
  - Tear-off film(`RAIN_VISOR_OPTICS_STICKER_FILM`)
  - Lamp ghosts(`GHOST_LIGHT`)
- 둘 다 기본 On이다. 성능 차이가 작으면 고급 항목으로도 내놓지 않고 숨긴다.

### 4.3 탭2: Camera override

- **Sector1:** 시점별 트랜스폼 프리셋 배정과 바이저 앵커. 대응: `camAnchorNames`(Game camera + offset / Driver neck / Hidden), anchor bone, `camcfg_`.
- **Sector2 F6 카메라:**
  - 카메라별로 접고 펼치는 헤더(F6-1 … F6-6)를 쓴다. 기본은 닫힘이다.
  - 헤더 줄에 체크박스(override On), 카메라 이름, "수정됨" 표시를 둔다.
  - 차량별 저장(`f6cam_<차>`)은 그대로 둔다.
- **(제안) NeckFX 섹션:**
  - 상태: 콕핏 카메라 스크립트가 선택됐는지.
  - 강도 하나(0~150 %). 카메라 확장의 shift/rotation 게인에 공통 배율로 들어간다. 링크 구조체에 필드를 추가한다.
  - 리플레이 bob 대체 입력(§273a)은 자동으로 동작하므로 UI가 필요 없다.

### 4.4 탭3: Transform

- 프리셋 선택기, `Show original head`(축소 방식, §272), 프리셋별 트랜스폼 슬라이더.
- 모션 안내 한 줄(예): "Motion: the visor is not glued to the camera; it lags and sways slightly so you can feel head movement."
- (제안) 슬라이더마다 `↺`(기본값) 버튼을 두고, 범위는 안전 구간으로 제한한다.

### 4.5 Dev 탭

- `dev.flag`가 있을 때만 보인다.
- 기존 Config / Transform / Camera / KN5 / RainFX 탭을 `Dev: …` 이름으로 바꾼다.
- 각 탭 맨 위에 빨간 `VERY EXPERIMENTAL — developer settings, may break rendering` 경고를 둔다.
- neck_diag, A/B, `Export developer defaults`도 dev 전용이다.
- user 모드에서는 dev 전용 비용(진단 readback, 디버그 패스, 1 Hz 상태 수집, 로그)을 실행하지 않는다.

## 5. 단계 계획 (갱신)

| 단계 | 내용 | 산출물 |
|---|---|---|
| P1 측정 | 품질 후보별 비용 표(광학 해상도와 부가 파라미터, V-D taps, RainFX2 패스별, 미러 패스) | 등급별 파라미터 표, Show in Mirrors 제공 여부 |
| P2 기본값과 모드 | Export 버튼, `defaults/` 로더, 차분 저장, `dev.flag`, dev 비용 차단, 반사 Off·DOF Off·미러 폴백 경로 | dev 동작 변화 없음 |
| P3 사용자 UI | `user_ui.lua`, 상태 줄, 탭 3개, 차량·스킨별 바이저 타입, Auto 바이저, NeckFX 강도 | user 모드 UI |
| P4 빌드 | `build_release.py`(화이트리스트, 주석 제거·줄 유지, 2.1 구조, 검사 연결) | `dist/RealVisor_<ver>.zip` |
| P4b 경량화(선택) | 2.3 감사 → 다시 굽기 → 해시 갱신 → A/B | 경량 KN5, 텍스처 정리 |
| P5 베타 | 깨끗한 AC/CSP에 CM 드래그 앤 드롭(두 폴더 설치 확인), 첫 실행, 프리셋, 업데이트 덮어쓰기, 차 3~5대 | 체크리스트 결과 |
| P6 릴리즈 | 태그, GitHub Release(zip), README(설치, 콕핏 카메라 선택 방법, 요구 사항: CSP 최소 버전, 날씨 스크립트) | v1.0.0 후보 |

## 6. 남은 결정

1. RainFX 안내 문구: "Pure 필수"와 "비를 제공하는 날씨 스크립트 필요(Pure 권장)" 중 선택.
2. 공개 범위: 비공개 저장소 + Release zip만 공개할지, 실행 파일만 있는 공개 저장소를 따로 둘지.
3. 에셋 경량화(P4b)를 첫 릴리즈에 넣을지, 다음 버전으로 미룰지.
4. 최소 지원 CSP 버전과 라이선스 문구.
