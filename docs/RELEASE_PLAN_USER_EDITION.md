# RealVisor 일반 사용자 릴리즈 계획 (2026-12-12, 개정 2)

목표: 개발자가 튜닝한 값을 기본값으로 싣는다. 일반 사용자는 Content Manager에 압축 하나를 끌어다 놓아 설치하고, 탭 세 개에서 큼직한 선택만 한다. 개발 기능은 같은 코드 안에 남기고, `dev.flag` 파일이 있을 때만 보인다.

## 0. 확정된 결정 (사용자, 2026-12-12)

| 항목 | 결정 |
|---|---|
| dev 진입 | 앱 폴더의 `dev.flag` 파일 확인만 둔다. 숨은 클릭 같은 방식은 쓰지 않는다 |
| 코드 보호 | 바이너리화와 난독화는 하지 않는다. 동작에 필요한 최소 파일만 공개하고, 문서와 개발 도구는 비공개 |
| 설치 | Content Manager 드래그 앤 드롭, 압축 하나에 앱과 NeckFX 카메라를 함께 담는다. 크기가 허용하면 바이저 KN5까지 넣어 한 번에 설치 |
| 사용자 UI | 탭 세 개(Config / Camera override / Transform). 개발 탭은 이름에 `Dev`를 붙이고 맨 위에 빨간 "Very experimental" 경고를 둔다 |
| Show in Mirrors | 제공하지 않는다. 효익이 작고 미러 폴백 작업 비용이 더 크다 |
| 카메라 값 저장 | 차량 + 스킨 조합별로 분리 저장한다(차마다 카메라 위치가 다르다) |
| Transform | 카메라 오프셋 계산 기능을 포함하고, 무엇이고 왜 필요한지 툴팁으로 설명한다 |
| 에셋 경량화 | 첫 릴리즈에 포함한다. 경량 KN5의 정상 동작 테스트가 전제다 |
| 기본값 | 테스트 중 만든 현재 값을 모두 확정한다. 마지막 여러 날씨 테스트에서 높인 spray gain(코드 기본 1.0, RainFX `sprayK`)도 포함한다 |
| 최소 CSP | Custom Shaders Patch 0.3.1-preview2 (full). 개발 기준 버전만 명시하고, 그보다 낮은 버전(0.3.0 768 등)은 정상 동작을 보장하지 않는다고 적는다 |
| RainFX 안내 | "Pure 권장" |
| 순서 | 현재 버전 커밋·푸시(f04658d) → 경량화 목록 확정 → 계획 실행 |

## 1. 바이너리 / 보호 검토 결과 (요약)

- **Lua 바이트코드:** CSP가 `string.dump`를 막았고, LuaJIT ABI 호환을 보장하지 않는다고 SDK에 명시했다.
- **셰이더:** CSP가 HLSL 소스를 실행 중에 컴파일하므로 소스를 배포해야 한다.
- **결론:** 소스는 어차피 읽을 수 있다. 공개 범위를 실행 파일로 좁히는 정도가 합리적이다.
  - 문서(`docs/`, TRAIL_REVIEW 등), 개발 도구(`docs/tools/`), 원본 에셋(`ModelWorks/`, `texture/**/src`, `orig`)은 비공개 저장소에만 둔다.
  - 공개는 GitHub Release의 zip이다. 필요하면 실행 파일만 있는 별도 공개 저장소도 둘 수 있다.
- **공개/비공개 구조 (제안):**
  - **현재 저장소(`saltyH_RealVisorRender`)는 비공개로 전환**한다. 문서, 도구, 원본 에셋, 개발 이력이 모두 여기 있다.
    - 현재 PUBLIC이고 pack 크기는 약 617 MiB다. 지금까지 공개된 이력(포크·클론)은 되돌릴 수 없고, 앞으로의 노출만 막는다.
  - **공개 저장소를 새로 만든다(예: `RealVisor`).** 들어가는 것:
    - README(설치, 요구 사항, 콕핏 카메라 선택 방법), LICENSE, CHANGELOG, 스크린샷
    - Releases의 zip
    - 선택: 빌드 산출물(zip과 같은 실행 파일)을 그대로 커밋해서 이슈와 줄 번호를 공유할 수 있게 한다
  - **빌드 흐름:** 비공개 저장소에서 `build_release.py`를 실행해 zip을 만들고, 공개 저장소에 Release로 올린다. 공개 저장소에는 비공개 저장소의 이력이 넘어가지 않는다.
  - **이슈 접수:** 공개 저장소의 Issues로 받는다. 사용자 로그의 줄 번호는 "주석 제거, 줄 유지" 빌드라서 비공개 원본에 그대로 대조된다.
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
│   ├─ visors/visor_release_include_face&valaklava.kn5 (경량 KN5, 67.3 MB, §275)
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

### 2.3 에셋 경량화 — 확정 목록 (첫 릴리즈 포함)

**판정 기준:** 사용자 모드의 모든 상태(콕핏, 외부, 미러, 리플레이, 바이저 타입과 필름 설정 변경)에서 KN5 안의 텍스처가 한 번도 샘플링되지 않는 경우만 "대체됨"으로 판정한다.

**조사한 경로:**
- KN5 메시 26개, 재질 16개, 텍스처 47개(모두 어떤 재질의 슬롯이 참조)
- 런타임 경로
  - `visorLayerDrawnSet`: 장면에서 숨기고 오버레이로 그리는 메시
  - `mrrCleanUpdate`(§264, 266b, 266c): *_MRR 텍스처 교체
  - `updateCspCloth`(E-1 §131~162): 천 셰이더 교체
  - 미러 패스(`visorLayerPassSwitch`, `tintExtDraw(true)`)
  - E-1 캡처 사본(`ensureUniqueMaterials` 후 단색)
  - 비활성화(`visor:setVisible(false)`)

#### A1. 대체됨: 유리 텍스처 교체(MRR clean) — 수십 KB로 줄여 다시 구워도 됨 (7장, 12.94 MB)

| KN5 텍스처 | 크기 | 재질.슬롯 | 런타임에 대신 쓰는 것 |
|---|---|---|---|
| `COAT_reflective_diffuse.dds` | 1.40 MB (2048×512 DXT5) | mtGLASS_COATING.txDiffuse | `MRR/coat_diffuse_film.png`(필름 켬) 또는 `coat_diffuse_clean.png` |
| `COAT_normal.dds` | 1.40 MB | mtGLASS_COATING.txNormal | `MRR/coat_normal_clean.png` |
| `GLASS_COAT_NOISE1.png` | 3.11 MB | mtGLASS_COATING.txDetail | `MRR/coat_detail_clean.png` |
| `INT_txDiffuse.dds` | 1.40 MB | mtGLASS_INT.txDiffuse | `MRR/int_diffuse_band.png` |
| `GLASS_INT_txDetail.png` | 2.83 MB | mtGLASS_INT.txDetail | 단색 rgbm(`mrr_clean.json` int_detail_rgba) |
| `EXT_dark_diffuse.dds` | 1.40 MB | mtGLASS_EXT.txDiffuse | `MRR/ext_diffuse_clear.png` |
| `STICKER_balanced_diffuse.dds` | 1.40 MB | mtGLASS_STICKER.txDiffuse | `MRR/sticker_diffuse_clear.png`(필름 켬) 또는 `MRR/orig/` 사본 |

- **성립 조건:** 아래 조건이 모두 지켜져야 한다. 어느 하나라도 깨지면 이 7장이 화면에 그대로 나온다.
  1. `RAIN_VISOR_OPTICS_MRR_CLEAN`과 `MRR_CLEAN_COCKPIT`이 켜져 있어야 한다. 둘 다 현재 1이다. 사용자 모드에서는 이 값을 고정하고 UI로 노출하지 않는다.
  2. KN5 파일 이름을 바꾸지 않는다. `mrr_clean.json`의 `kn5`가 `MODEL_PATH`와 일치해야 교체가 동작한다. 이름이 다르면 "KN5 originals"로 남는다.
  3. `texture/GLASS/MRR/`의 교체 파일 9개가 패키지에 들어 있어야 한다. 파일이 없으면 교체를 건너뛴다(`io.fileExists`).
- **로드 직후 한계:** 첫 `mrrCleanUpdate`가 돌기 전 몇 프레임은 KN5 텍스처가 보일 수 있다. 줄인 텍스처를 원본의 평균색으로 만들면 눈에 띄지 않는다.
- **같은 재질의 다른 슬롯은 대체되지 않는다(유지):** `EXT_normal.dds` 1.40 MB, `EXT_dark_maps.dds` 1.40 MB, `INT_txNormal_…_16bit.png` 1.71 MB. 이 메시들은 장면에서 네이티브로 그려진다(외부 시점, 미러).
- **4×4 이하 작은 텍스처는 제외한다:** `STICKER_balanced_maps.dds`(INT 쪽은 교체되지만 STICKER 쪽은 네이티브), `COAT_reflective_maps.dds`, `neutral_*` 등. 효익이 없다.

#### A2. 대체됨: 천 셰이더(E-1 cloth) — §274 적용 후 (4장, 32.74 MB)

- **사용자 확인 (2026-12-12):** `BODY_FABRIC_CULL`은 렌더 가능한 모든 시야에서 완전히 가려진다. 그래서 같은 재질(`mtBODY_FABRIC`)을 원래 텍스처로 그려도 화면에 드러나지 않는다.
- **§274 코드 변경 (완료):** 천 교체를 광학 스위치와 분리했다.
  - `updateCspCloth`가 `RAIN_VISOR_OPTICS_ENABLED` 확인보다 먼저 돈다.
  - `optics:dispose()`가 `restoreAllCsp()`를 더 이상 부르지 않는다.
  - 원래 텍스처로 돌아가는 경우는 `CSP_CLOTH` 또는 `CSP_BALAKLAVA`를 끌 때뿐이다(dev 전용).

| KN5 텍스처 | 크기 | 재질.슬롯 | 런타임에 대신 쓰는 것 (현재 설정) |
|---|---|---|---|
| `BODY_FABRIC_4K_txNormal.dds` | 22.37 MB (4096² DXT5) | mtBODY_FABRIC.txNormal | 평평한 노멀 rgbm (`CSP_CLEAN_NORMAL`=1) + `fabric_fleece_pbr_v3.dds` 디테일 |
| `BODY_FABRIC_2K_txDiff.dds` | 5.59 MB | mtBODY_FABRIC.txDiffuse | 단색 알베도 0.361 (`CSP_INPUT`=1, `INPUT_ALBEDO`) + `fabric_fleece_detail.dds` |
| `BODY_FABRIC_2K_txMaps_alcantara_v1.png` | 2.62 MB | mtBODY_FABRIC.txMaps | 중립 맵 rgbm (`CSP_NEUTRAL_MAPS`=1) |
| `balaclava_txMaps.png` | 2.16 MB | mtBalaklava.txMaps | 중립 맵 rgbm (`BALA_NEUTRAL_MAPS`=1) |

- **성립 조건:** 사용자 모드에서 아래 값을 고정한다.
  - `CSP_CLOTH`, `CSP_CLEAN_NORMAL`, `CSP_NEUTRAL_MAPS`, `CSP_BALAKLAVA`, `BALA_NEUTRAL_MAPS`가 켜져 있다.
  - `CSP_INPUT` ≥ 1.
  - 두 메시(TRACE, BALAKLAVA)의 표시가 켜져 있다.
- **dev에서 끌 때:** 천 교체를 끄면 경량 텍스처가 보인다. dev 전용이므로 허용한다. 원본 비교가 필요하면 원본 KN5로 바꾼다.
- **로드 직후:** 첫 적용 전 한두 프레임은 원래 텍스처가 쓰인다. 원본 평균색으로 줄이면 눈에 띄지 않는다.
- **발라클라바 diffuse(4.09 MB)와 normal(6.88 MB)은 유지한다.** 원래 텍스처를 그대로 쓰는 설정(`BALA_CLEAN_NORMAL`=false, `BALA_INPUT` 없음 = 0)이기 때문이다.

#### 합계

| 묶음 | 장수 | 절감 |
|---|---|---|
| A1 유리 | 7 | 12.94 MB |
| A2 천 | 4 | 32.74 MB |
| **합계** | **11** | **45.68 MB** (KN5 텍스처 95.1 MB의 48 %) |

- KN5는 110.6 MB에서 약 65 MB가 된다(줄인 텍스처 11장은 장당 수십 KB로 계산).

#### B. 추가 후보 — 시각 결정이 필요 (이번 목록 제외)

| 대상 | 크기 | 메모 |
|---|---|---|
| 발라클라바 `balaclava_txNormal.png`, `balaclava_txDiff_gray.png` | 6.88 + 4.09 MB | `BALA_CLEAN_NORMAL`=true, `BALA_INPUT`≥1로 바꾸면 패브릭처럼 대체된다. 외형이 바뀌므로 A/B 확인 뒤 결정한다 |
| `texture/GLASS/E1_GEOMETRY/fabric_txNormal.dds`, `fabric_txDiffuse.dds`, `fabric_txMaps.png` (KN5 밖, 반사 트레이서 입력) | 22 + 5 + α MB | 보이는 패브릭은 이미 평평한 노멀과 단색 알베도인데, 반사 트레이서는 원래 텍스처 사본을 읽는다. 트레이서 입력을 보이는 재질과 맞추면 크기도 줄고 반사의 일관성도 나아질 수 있다. 반사 A/B가 필요하다 |

#### C. 대체되지 않음 — 네이티브로 그려짐 (유지)

| 메시 | 재질과 텍스처 |
|---|---|
| FRAME_MAIN | `BODY_FRAME_2K_*` |
| BAND_INNER | `BODY_GLASSLINE_*` |
| BAND_UPPER, BODY_NECK, SCREW_BLACK_BODY | `SCREW_BLACK_BODY_*` |
| DRIVER_FACE | `Driver_face_HQ_*` |
| DRIVER_BALAKLAVA | diffuse, normal |
| CAM, CAM_COVER, CAM_FABRIC | `CAM_*` |
| SCREW_*, WING_* | 각 재질 텍스처 |

- E-1 하우징 트레이서는 `texture/GLASS/E1_GEOMETRY/`의 별도 사본을 쓴다. 그러나 장면 렌더는 KN5 텍스처를 쓰므로 둘 다 필요하다.

#### 경량 KN5 절차와 검증

1. **입력:** 원본 고해상도 KN5(ModelWorks)에서 A1과 A2의 11장만 교체한다. 메시, UV, 재질 속성, 텍스처 이름은 그대로 둔다. 확장자가 `.png`인 항목도 같은 이름으로 둔다.
2. **교체 이미지:** 원본 평균색의 4×4~64×64 DDS(또는 PNG). 장당 수십 KB 이하.
3. **검사:** `python docs/tools/kn5_slim_check.py <원본.kn5> <경량.kn5>`
   - 메시 목록, 정점, 인덱스, 변환, 재질(셰이더, 슬롯, 속성), 텍스처 이름이 원본과 같은지 확인한다.
   - 내용이 바뀐 텍스처가 A1·A2 목록(도구의 `ALLOWED`) 안에만 있는지 확인한다.
   - 새 SHA-256을 출력한다.
   - ksEditor로 다시 내보내면 정점 순서나 속성 값이 바뀔 수 있다. 이 검사가 실패하면 형상이 바뀐 것이다. 그때는 RainFX 표면을 다시 구워야 한다.
4. **해시 갱신:** 검사가 통과하면 `--write-verify`로 `surface.verify`, `spawn.verify`, `atlas.verify`의 첫 줄(KN5 해시)을 갱신한다. 형상이 같으므로 다시 굽지 않는다.
5. **도구 입력:** `bake_rain_surface.py`, `build_e1_housing_bvh.py`, `build_glass_mrr_clean.py`는 앞으로도 원본 고해상도 KN5를 읽게 한다. `build_glass_mrr_clean.py`는 KN5 텍스처에서 `MRR/orig` 사본을 만든다.
6. **게임 테스트:**
   - 콕핏, 외부 시점, 미러
   - 맑음과 비
   - 바이저 타입 전체, 틴트 필름과 코팅 필름 켬/끔
   - **광학 끔 상태에서 패브릭, 밴드, 외부 유리가 원래(경량) 텍스처로 돌아가지 않는지(§274)**
   - 앱 재로드 직후의 첫 프레임
   - RainFX 상태가 "RainFX KN5 and alpha boundary verified"인지
7. **패키지:** 경량 KN5만 넣는다. `MRR/orig/`(약 13 MB)는 사용자 모드에서 쓰지 않으므로(want가 항상 참) 패키지에서 빼도 된다. 다만 `want`가 거짓이 되는 경로가 없음을 P2에서 고정한 뒤에 뺀다.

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
| Image quality: Ultra / Very High / High / Med / Low | `RAIN_VISOR_OPTICS_QUALITY` 4..0 → `st:applyQuality` (§276): bake 4096 / 2048 / **1536 (기준, 현재 값 고정)** / 1024 / 512, taps 48 / 32 / 24 / 16 / 12, lens smooth·rough px는 해상도에 비례, H2 sun 버퍼는 High 폭 이상 | 구현됨(dev UI의 라디오 버튼). **High = 권장이자 기본값**(§277). 등급별 비용은 P1에서 Render Stats로 측정한다 |
| Depth of Field (V-D) On/Off + High / Med / Low + **강도 슬라이더** | `RAIN_VISOR_LAYER_VD_TAPS` = 24 / 16 / 12, 강도 = `RAIN_VISOR_LAYER_VD_MAX_PX`(max CoC 반경, 0~40, 기본 5) | V-D는 광학 합성에 필수이므로, DOF Off는 "흐림 최소(taps 최소, CoC 0)"로 구현하고 V-D 경로 자체는 유지한다. §277: 번짐은 렌더 해상도 배율에 따라 달라진다(DLSS 33%에서는 강하고 네이티브·DLAA에서는 약함). 그래서 사용자가 max CoC를 0~40에서 고른다. 권장 기본은 Low(12)나 Med(16)이다 |

**Sector3 RainFX**
- 안내: "Pure weather recommended (tested with Pure GAMMA/LCS)". 확정.
- 근거: 코드는 CSP의 `sim.rainIntensity`와 `rainWetness`를 쓰고, Pure에서만 검증했다.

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

- **저장 단위 (확정):** 이 탭의 모든 값을 차량 + 스킨(`ac.getCarID()` + `ac.getCarSkinID()`)별로 저장한다.
  - 지금은 `camcfg_`가 전역이고 `f6cam_<차>`는 차량 단위다. 둘 다 `<차>_<스킨>` 키로 옮긴다.
  - 기록이 없는 조합은 같은 차의 다른 스킨 값 → 공통 기본값 순서로 가져온다.
  - 헤더에 "이 차(스킨)에 저장됨 / 기본값 사용" 표시와 `Copy from…`(같은 차 다른 스킨에서 복사) 버튼을 둔다(제안).
- **Sector1:** 시점별 트랜스폼 프리셋 배정과 바이저 앵커. 대응: `camAnchorNames`(Game camera + offset / Driver neck / Hidden), anchor bone.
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
- **카메라 오프셋 계산 기능(포함, 확정):** 대응 §262a `Camera anchor from the neck transform` + `Capture camera`(`v2c_`).
  - 하는 일: 목(넥)에 맞춰 둔 바이저 위치를, 게임 카메라에 붙이는 앵커에서도 그대로 쓰도록 오프셋과 회전으로 바꿔 준다. NeckFX 콕핏 카메라가 실제로 만든 카메라 자세를 잡아서(Capture) 쓴다. 원래 값은 덮어쓰지 않는다.
  - `(?)` 툴팁 초안:
    > "Converts the visor position you set on the driver's neck into an offset for the camera anchor. Use it when you fitted the visor on 'Driver neck' and want the same fit while the visor follows the game camera (smoother, no neck lag). Open the cockpit view with the RealVisor NeckFX camera, press Capture camera, then turn this on. Your neck values are kept; the converted offset is used only on the camera anchor and is saved per car and skin."
  - 화면 표시는 "in use / idle"과 변환된 값 한 줄만 남기고, 세부 수치는 dev 전용으로 둔다.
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
| P0 경량 KN5 | 2.3 A1·A2 11장 교체 → `kn5_slim_check.py` → 해시 갱신 → 게임 테스트 | 경량 KN5(첫 릴리즈 포함) |
| P1 측정 | 품질 후보별 비용 표(광학 해상도와 부가 파라미터, V-D taps, RainFX2 패스별) | 등급별 파라미터 표 |
| P2 기본값과 모드 | Export 버튼, `defaults/` 로더, 차분 저장, `dev.flag`, dev 비용 차단, 반사 Off·DOF Off·미러 폴백 경로 | dev 동작 변화 없음 |
| P3 사용자 UI | `user_ui.lua`, 상태 줄, 탭 3개, 차량·스킨별 바이저 타입, Auto 바이저, NeckFX 강도 | user 모드 UI |
| P4 빌드 | `build_release.py`(화이트리스트, 주석 제거·줄 유지, 2.1 구조, 검사 연결) | `dist/RealVisor_<ver>.zip` |
| P4b 텍스처 정리 | `texture/` 미참조 파일 제외, 변형 버전 정리(fleece v3/v4 등), 2.3-B는 다음 버전 | 패키지 크기 축소 |
| P5 베타 | 깨끗한 AC/CSP에 CM 드래그 앤 드롭(두 폴더 설치 확인), 첫 실행, 프리셋, 업데이트 덮어쓰기, 차 3~5대 | 체크리스트 결과 |
| P6 릴리즈 | 태그, GitHub Release(zip), README(설치, 콕핏 카메라 선택 방법, 요구 사항: CSP 최소 버전, 날씨 스크립트) | v1.0.0 후보 |

## 6. 남은 결정

1. 공개/비공개 구조: 현재 저장소를 비공개로 돌리고 공개 저장소를 새로 만드는 안(1장)에 동의하는지, 공개 저장소에 실행 파일 소스도 둘지.
2. 라이선스 문구.
3. 2.3-B 추가 후보(발라클라바 노멀·알베도, 트레이서 패브릭 사본)를 A/B로 확인할지.
