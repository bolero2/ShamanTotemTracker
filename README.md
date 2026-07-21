# 🪶 Shaman Totem Tracker

> **한밤(Midnight) 12.x 완전 대응 주술사 토템 대시보드**
> 지금 어떤 토템이 내려가 있고, 무엇을 쓸 수 있는지 — 한눈에.

![Interface: 120007](https://img.shields.io/badge/Interface-120007-blue)
![Class: Shaman](https://img.shields.io/badge/Class-Shaman-orange)
![Locale: koKR / enUS](https://img.shields.io/badge/Locale-koKR%20%2F%20enUS-green)

주술사는 토템을 잘 써야 잘하는 클래스입니다. 하지만 토템은 종류가 많고, 행동 단축바 어딘가에 흩어져 있어 상태를 한눈에 보기 어렵습니다. **Shaman Totem Tracker**는 내 캐릭터가 배운 모든 토템을 한 곳에 모아, 활성/사용 가능/재사용 대기 상태를 실시간으로 보여주고, 클릭으로 바로 시전할 수 있게 해주는 애드온입니다.

---

## ✨ 특징

| | 기능 | 설명 |
|---|---|---|
| 🟢 | **활성 토템 스트립** | 지금 내려가 있는 토템을 설치 순서대로, 남은 시간 스윕과 함께 표시. 같은 토템 2개(치유의 토템 충전 등)도 각자의 타이머로 따로 표시됩니다. 전투 중에도 즉시 갱신. |
| 🎯 | **토템 바** | 배운 모든 토템을 기본 → 특성 → 영웅 → PvP 순서(각 그룹 안에서는 쿨다운 짧은 순)로 정렬. **좌클릭으로 바로 시전**합니다. |
| 🔍 | **완전 자동 감지** | 주문책·특성 트리·PvP 특성을 스캔해 토템을 자동 인식합니다. 스펠 ID 하드코딩 없음 — 새 패치에서 토템이 추가되어도 자동으로 잡힙니다. 전문화/특성/영웅 특성 변경도 즉시 반영. |
| ⚡ | **발동형 토템 추적** | 격노의 토템, 불타는 토템처럼 직접 시전하지 않는 발동형 토템도 표시하고, 발동되면 점등합니다. |
| 🔔 | **알림** | 소멸 임박(노랑)·소멸(빨강)·**사용 가능(초록)** 알림. 사용 가능 알림은 토템별로 골라서 켤 수 있고, 은은한 차임 소리로 울립니다. 소리는 이벤트별로 개별 ON/OFF. |
| ⚙️ | **설정 패널** | `/stt config` 하나로 크기·배치·표시 모드(항상/전투 중/스마트)·알림·토템별 표시 여부까지 전부 관리. 전투 중에는 자동으로 닫히고 전투가 끝나면 다시 열립니다. |

---

## 📦 설치

1. 이 폴더(`ShamanTotemTracker`)를 다음 경로에 넣습니다.
   ```
   World of Warcraft/_retail_/Interface/AddOns/
   ```
2. 게임 재시작 또는 캐릭터 선택 화면에서 애드온 활성화.
3. 주술사로 접속하면 자동으로 동작합니다. (다른 클래스에서는 비활성)

---

## 🕹️ 사용법

| 명령어 | 기능 |
|---|---|
| `/stt` | 토템 바 표시/숨기기 |
| `/stt config` | 설정 창 열기 (미니맵 버튼 우클릭과 동일) |
| `/stt lock` | 바 위치 잠금/해제 |
| `/stt reset` | 바 위치 초기화 (화면 밖으로 나갔을 때) |
| `/stt scan` | 토템 재검색 + 감지 목록 출력 (진단용) |
| `/stt slots` | 활성 슬롯 상태 출력 (진단용) |

- **좌클릭** — 토템 시전 (지면 지정 토템은 이후 바닥 클릭)
- **드래그** — 바 이동 (잠금 해제 상태에서)
- **설정 → 토템 목록** — 아이콘에 마우스를 올리면 툴팁, 체크 해제로 특정 토템 숨기기, "알림" 체크로 사용 가능 알림 등록

---

## 🌙 한밤(Midnight) 12.x 대응에 관하여

한밤부터 블리자드는 **Secret Values** 시스템으로 전투 데이터(쿨다운·토템 시간 등)를 애드온이 직접 읽지 못하게 봉인했습니다. 많은 유명 애드온이 이 변화로 중단된 상태입니다. 이 애드온은 봉인을 우회하지 않고, 블리자드가 공인한 경로로 **정면 대응**합니다:

1. **위젯 통과 렌더링** — 봉인된 값이라도 쿨다운 위젯에 그대로 전달하면 스윕과 숫자는 정확하게 그려집니다. 화면에 보이는 시간은 언제나 서버 기준 진짜 값입니다.
2. **정밀 판독** — 값이 읽히는 상황(비전투 등)에서는 정확한 값으로 상태를 계산합니다. 봉인 대상이 아닌 플래그(`isActive` 등)를 활용해 전투 중에도 "쿨다운 중인가"를 정확히 판정합니다.
3. **이벤트 추정** — 값이 완전히 봉인된 상황에서는 시전 이벤트·토템 슬롯 이벤트·버프 감지의 3중 채널로 상태를 추정합니다. 추정값은 툴팁에 `(추정)`으로 정직하게 표기됩니다.

---

## ⚠️ 알려진 한계

숨기지 않고 적어둡니다. 모두 게임이 데이터를 제공하지 않는 영역입니다.

- 한밤의 토템 슬롯 API는 **약 5개까지만** 데이터를 노출합니다. 6개 이상 동시에 깔면 초과분은 슬롯 데이터 없이 추정 시간으로 표시되며, 그 토템이 **조기 파괴되어도 감지할 수 없습니다** (기록된 지속시간이 끝나면 사라짐).
- 같은 주문의 토템 2개 중 1개가 슬롯에서 밀려나는 경우, 밀린 개체는 개별 표시되지 않습니다.
- 전투 중 봉인 상태에서는 발동형 토템의 정체 식별이 늦을 수 있습니다 (아이콘·시간은 표시되고, 전투 종료 시 자동 보정됩니다).
- **불타는 토템**(토템술사 '활기찬 토템' 패시브 소환)은 게임의 토템 슬롯 시스템 **밖의 독립 개체**로 소환됩니다 — 슬롯 API에 잡히지 않는 것을 실측으로 확인했으며, 시전 이벤트도 없어 추적이 불가능합니다.

---

## 🇬🇧 English

**Shaman Totem Tracker** is a totem dashboard for Midnight (12.x) retail: a live strip of your active totems (per-instance timers, combat-safe), plus a click-to-cast bar of every totem you know — auto-detected from your spellbook and talents with zero hardcoded spell lists, ordered baseline → talent → hero → PvP, shortest cooldown first. Includes proc-totem tracking (Totem of Wrath), color-coded expiring/expired/ready alerts with per-totem opt-in ready chimes, and a full settings panel (`/stt config`). Built natively around Midnight's **Secret Values** system: widget passthrough for always-accurate sweeps, exact reads when values are open, and a triple-channel (cast / slot / aura) estimator when they are not — estimates are honestly labeled in tooltips. Localized in English and Korean.

---

## 🧾 정보

- **버전**: 2.x · **지원 클라이언트**: 한밤(Midnight) 12.0.7+
- **제작**: Bolero
- 버그 제보 시 `/stt scan`, `/stt slots` 출력을 함께 첨부해 주시면 큰 도움이 됩니다.
