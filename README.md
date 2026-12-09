# Real Visor Overlay

Assetto Corsa(CSP)용 Lua 앱이다. 운전자 시점의 헬멧 바이저를 KN5 메시로 그리고, 그 위에 GPU 빗물 시뮬레이션(RainFX2)과 바이저 광학을 더한다. 바이저 광학은 디포커스, 내부 반사상, 고스트, 코팅 / 스크래치, 테두리 렌즈를 포함한다.

- **버전:** 0.10.0 (2026-12-10). 버전별 내용과 기준 커밋은 [개발 버전 이력](docs/VERSION_HISTORY.md)에 있다.
- **목표:** 실제 헬멧 캠 / 바이저 레퍼런스에 맞는 장면이다. 물리 크기 / 질량과 표현용 배율을 분리하고, 눈(먼 초점, 동공)으로 보는 광학을 기준으로 삼는다. 수치 검사 통과와 화면 품질 통과는 따로 판정한다.
- **기준 상태:** 투명 바이저가 기준이고 틴트는 동적으로 바뀐다.

## 기능

### 빗물(RainFX2)
<img width="800" alt="image" src="https://github.com/user-attachments/assets/8bc8d5ef-c5a7-4114-b038-810d84df1d71" />

- 셀 기반 물방울 시뮬레이션과 비 세기별 크기 분포
- 방울별 접촉각에 따른 테두리 굴절과 가파른 테두리 음영
- 방울 렌즈 상과 좌표 정밀도 노이즈 제거
- 하나의 물 높이장으로 그리는 큰 방울과 마이크로 방울
- 마이크로 방울 halo와 크기별 defocus
- 하우징 마스크
- 꼬리 래스터와 꼬리 광학(목, 가는 물길)
- 꼬리 물 질량, 경로 고정점, 꼬리 주인과 곡선
- 합체 때 남는 고아 꼬리
- 보이는 꼬리를 따라가는 자취 끌림과 꼬리가 적신 길
- 지나간 꼬리 막의 잔류
- 흐름 굴곡과 물 양에 비례하는 물줄기 폭
- 바람과 정체점 반영
- 코팅 손상 패턴, 젖음 기억, 티어오프 상태
- 막 증발
- 건조 판정, 건조 잠들기, 잠든 동안 그리기 생략

### 바이저 광학
<img width="800" alt="image" src="https://github.com/user-attachments/assets/9b8f9f6b-5198-445d-830f-184d4d9da659" />

- INT 테두리 림 렌즈
- EXT 밴드 경계선 제거
- 광학 덮개 깊이
- COAT 스크래치 홈 벽 산란
- 화면 공간 전체 바이저 디포커스(V-D)
- 바이저 층 스택의 각도 LUT, 코팅 프리셋, 틴트 투과
- 눈 렌즈 기반 내부 반사상과 자동 동공
- 반사 광선의 외부 환경
- 반사상 속 해의 BVH 그림자와 월드 그림자
- 반사상 실내 조명, 재질 일치, SH 환경 ambient
- 해석적 해 고스트
- 발광 메시 램프 고스트와 다른 차 전조등 고스트
- 쐐기 편향과 난시 타원 고스트
- 티어오프 층별 박막 색 고스트
- DLSS 잔상 시험 토글

### 하우징 / 실내
<img width="800" alt="image" src="https://github.com/user-attachments/assets/b4197525-d2b6-4922-b138-d0fd08cee274" />

- 개구부 보충광
- BVH 해 가시성 버퍼
- CSP cloth 패브릭 재질
- 발라클라바 니트 재질
- 엔진 그림자가 깎은 해의 복원과 결 표현
- 고무 밴드 노멀맵과 검은 고무 재질
- 화면 공간 광택
- 야간 엔진 항 인계와 맵 앰비언트 가림
- 하우징 / 발라클라바 독립 UI

### 도구
- 디버그 뷰 0–34
- 조명 / 장면 수치 진단
- V-D 평가 도구
- 단계별 프로파일 마커
- 건조 로그 CSV

## 점검 사항(0.8.0)

자세한 판정과 순서는 [기능 목록과 남은 작업 검토](docs/RAINFX_V2_FEATURES_AND_PLAN.md)에 있다.

- **INT 림 렌즈 소스:** 자체 'post' 복사(물방울 + 밴드 포함)를 쓴다. V-D 배경을 쓰는 토글(`RIM_SRC_VD`)은 복사 하나를 아끼지만 림 구역에서 방울 / 밴드가 빠져 기본 끔이다.
- **V-D는 필수다:** 끄면 패브릭이 플라스틱처럼 보이고 E7(반사상, 고스트, 자동 동공) 입력이 검정이 된다. 끄면 UI에 경고가 뜬다.
- **고스트 게인:** 램프 고스트 = GHOST_GAIN 0.0007 × LIGHT_GAIN 19(밤 기준 조정값), 해 고스트 = GHOST_SUN_GAIN 1(물리값).
- **옛 RainFX(v1) 설정:** `RAIN_NEW_TRAIL_*`, `RAIN_DYNAMIC_*` 등은 RainFX2가 켜지면 쓰이지 않는다. 기본값은 게임 값으로 맞췄고, 제거 후보다.
- **그림자 캐스터:** 숨긴 메시, 사본, 나사 / 윙은 그림자를 내지 않는다. 남은 캐스터와 삼각형 수는 INT 패널 상태 줄에 나온다.
- **성능(밤 폭우 피크, AbuDhabi, RTX 3070, 출력 3240×1823):** 내부 100 %에서 49.6 FPS(우리 ≈6.5 ms), DLSS Ultra Performance(33 %)에서 80.9 FPS(우리 ≈2.9 ms). 내부 해상도는 사용자 선택이며 참고 수치다. 최적화는 해상도와 무관한 고정 비용을 줄이는 쪽으로 한다(§252–254).
- **밤 / 그늘 반사 가시도:** 환경광 가림과 그림자 광원은 없다. 사용자 판정으로 통과 수준이며 추가 작업은 보류다.
- **DLSS:** 머리에 고정된 반사상이 배경 모션 벡터에 끌리는 잔상이 있다. 평가 중이다.

## 설치와 배포

- **앱 경로:** `<Assetto Corsa>/apps/lua/RealVisor/`. 진입 파일은 `realvisor.lua`, 설정은 `settings_mats.ini`다.
- **CSP:** lights-patch 0.3.1-preview2 이상에서 개발했다. 셰이더 오류는 조용히 실패하므로 `Documents/Assetto Corsa/logs/custom_shaders_patch.log`를 본다.
- **기본 KN5:** Git의 `visors/` 분할 RAR에서 압축을 푼다. `.kn5`는 `.gitignore` 대상이라 clone만으로는 없다.
- **실행 파일:** 앱이 읽는 Lua 파일은 `docs/development/runtime_dependencies.json`에 있다. `docs/` 아래는 실행에 필요 없다(옛 P0 경로는 옛 RainFX 정리 단계 4, TRAIL_REVIEW3 §265d에서 끊었다).
- **설치 산출물:** `Release/`는 현재 소스와 같다고 보장하지 않는다.
- **설치 불필요:** `lights-patch-*`, 외부 셰이더 소스, 영상, 실험 산출물은 설치에 필요 없다.
- **라이선스:** 저장소의 MIT 라이선스는 외부 CSP 바이너리나 제3자 자산의 재배포 권리를 대신하지 않는다.

설치 파일 점검(읽기 전용, 저장소 루트 기준):

```powershell
python docs/tools/check_installation.py --root 'D:/Games/Assetto Corsa/apps/lua/RealVisor' --check-hashes
```

이 검사는 실행 Lua 파일과 로드 때 검증하는 자산만 본다. `--check-hashes`는 KN5와 경계 마스크를 `texture/RAIN_GEOMETRY/surface.verify`와 비교한다. 게임 동작, 화면 품질, FPS를 보증하지 않는다.

설치본 `settings_mats.ini` 정리(게임을 끈 상태에서). 앱이 더는 읽지 않는 `[CUSTOM_SHADER]` 키를 보여 주고, `--apply`를 붙이면 백업(`settings_mats.ini.bak-<시각>`)을 만든 뒤 지운다. 재질(`[MESH:*]`) 값은 건드리지 않는다.

```powershell
python docs/tools/prune_settings_mats.py --ini 'D:/Games/Assetto Corsa/apps/lua/RealVisor/settings_mats.ini'
```

## 문서

| 목적 | 문서 |
|---|---|
| 버전과 기준 커밋 | [개발 버전 이력](docs/VERSION_HISTORY.md) |
| 기능 목록, 남은 작업, 점검 사항 | [기능 목록과 남은 작업 검토](docs/RAINFX_V2_FEATURES_AND_PLAN.md) |
| 0.7.5 이후 전체 작업 기록(§1–265e) | [TRAIL_REVIEW3](docs/RAINFX_V2_TRAIL_REVIEW3.md) |
| 물방울 외형 채택 상태와 빗물 로드맵 | [DROP_LOOK_STATE](docs/RAINFX_V2_DROP_LOOK_STATE.md) |
| 고스트 모델 조사 | [GHOST_MODEL_STUDY](docs/RAINFX_V2_GHOST_MODEL_STUDY.md) |
| 성능 측정과 지침 | [PERF](docs/RAINFX_V2_PERF.md), [PERF_GUIDELINES](docs/RAINFX_V2_PERF_GUIDELINES.md) |
| 설치, 운용, 개발, 유지보수 안내(2026-10-25 기준, 0.7 이전) | [guide](docs/guide/CURRENT_STATUS.md) |
| 이전 문서 색인 | [docs/README.md](docs/README.md) |
| 옛 RainFX(v1) 문서와 P0 코드 기록 | [docs/archive](docs/archive/README.md) |
| 옛 RainFX 정리 계획(단계 0–5) | [LEGACY_REMOVAL_PLAN](docs/RAINFX_LEGACY_REMOVAL_PLAN.md) |

과거 문서의 "current", "next", "pending"은 그 문서를 쓴 시점의 상태다. 지금 상태는 위 두 문서(버전 이력, 기능 목록과 남은 작업 검토)를 기준으로 본다.

라이선스: [LICENSE](LICENSE).
