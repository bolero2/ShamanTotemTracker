local ADDON_NAME, STT = ...
if GetLocale() ~= "koKR" then return end

local L = STT.L

-- General
L["Shaman Totem Tracker"] = "샤먼 토템 추적기"
L["ADDON_LOADED"] = "샤먼 토템 추적기 v%s 로드됨. /stt 로 설정을 열 수 있습니다."
L["NOT_SHAMAN"] = "샤먼 토템 추적기: 샤먼이 아닙니다. 애드온이 비활성화됩니다."

-- Totem Elements
L["Fire"] = "불"
L["Earth"] = "대지"
L["Water"] = "물"
L["Air"] = "바람"
L["Empty"] = "비어있음"

-- UI
L["Icon Bar"] = "아이콘 바"
L["Grid Panel"] = "그리드 패널"
L["Lock"] = "잠금"
L["Unlock"] = "잠금 해제"
L["Left-Click"] = "좌클릭"
L["Right-Click"] = "우클릭"
L["Toggle UI"] = "UI 전환"
L["Open Settings"] = "설정 열기"

-- Alerts
L["TOTEM_EXPIRED"] = "%s 소멸됨!"
L["TOTEM_EXPIRING"] = "%s %d초 후 소멸!"
L["TOTEM_SUMMONED"] = "%s 소환됨."
L["TOTEM_DESTROYED"] = "%s 파괴됨!"

-- Group Tracker
L["Group Totems"] = "그룹 토템"
L["No shamans in group"] = "그룹에 샤먼이 없습니다"

-- Presets
L["Presets"] = "프리셋"
L["Save Preset"] = "프리셋 저장"
L["Load Preset"] = "프리셋 불러오기"
L["Delete Preset"] = "프리셋 삭제"
L["Enter preset name"] = "프리셋 이름 입력:"
L["Preset saved: %s"] = "프리셋 저장됨: %s"
L["Preset loaded: %s"] = "프리셋 불러옴: %s"
L["Preset deleted: %s"] = "프리셋 삭제됨: %s"
L["Max presets reached"] = "최대 10개 프리셋에 도달했습니다."

-- Settings
L["Settings"] = "설정"
L["General"] = "일반"
L["UI Mode"] = "UI 모드"
L["UI Mode Desc"] = "아이콘 바 또는 그리드 패널 표시 선택"
L["Scale"] = "크기"
L["Scale Desc"] = "추적기 크기 조절"
L["Lock Position"] = "위치 잠금"
L["Lock Desc"] = "추적기 프레임 위치 고정"
L["Show Minimap Button"] = "미니맵 버튼 표시"
L["Minimap Desc"] = "미니맵 버튼 표시/숨기기"

L["Alerts"] = "알림"
L["Enable Alerts"] = "알림 활성화"
L["Alerts Desc"] = "토템 소멸 또는 소멸 임박 시 알림 표시"
L["Alert Text"] = "알림 텍스트"
L["Alert Sound"] = "알림 소리"
L["Sound Desc"] = "토템 소멸 시 소리 재생"
L["Expiry Warning"] = "소멸 경고 (초)"
L["Expiry Desc"] = "토템 남은 시간이 이 값 이하일 때 경고"

L["Group"] = "그룹"
L["Enable Group Tracker"] = "그룹 추적기 활성화"
L["Group Desc"] = "파티/레이드 내 다른 샤먼의 토템 추적"

-- Time format
L["%ds"] = "%d초"
L["%dm %ds"] = "%d분 %d초"

-- v2
L["ACTIVE_ROW"] = "활성 토템"
L["CAST_HINT"] = "좌클릭: 시전"
L["DESTROY_HINT"] = "우클릭: 이 토템 회수"
L["READY"] = "준비됨"
L["ON_COOLDOWN"] = "재사용 대기 중"
L["ACTIVE_REMAIN"] = "활성 - %s 남음"
L["EST_SUFFIX"] = " (추정)"
L["CAST_CLICK"] = "클릭 시전"
L["VISIBILITY"] = "표시 모드"

L["PROC_ONLY"] = "자동 발동형 토템 (직접 시전 불가)"
L["POS_RESET"] = "토템 바 위치를 초기화했습니다."
L["HELP_TOGGLE"] = "토템 바 표시/숨기기"
L["HELP_CONFIG"] = "설정 창 열기"
L["HELP_LOCK"] = "바 위치 잠금/해제"
L["HELP_RESET"] = "바 위치 초기화"
L["HELP_SCAN"] = "토템 재검색 (진단 출력)"
L["HELP_SLOTS"] = "활성 슬롯 진단 출력"
L["NO_ACTIVE"] = "활성 토템 없음"
L["SOUND_LABEL"] = "알림 소리:"
L["SND_READY"] = "사용 가능"
L["SND_EXPIRE"] = "소멸"
L["SND_WARNING"] = "임박"
L["BAR_IN_COMBAT"] = "전투 중에는 바 표시를 전환할 수 없습니다."

L["OPT_GENERAL"] = "일반"
L["OPT_DISPLAY"] = "표시"
L["OPT_TOTEM_LIST"] = "토템 목록"
L["OPT_ICON_SIZE"] = "아이콘 크기"
L["OPT_SPACING"] = "아이콘 간격"
L["OPT_COLUMNS"] = "열 수 (0 = 한 줄)"
L["OPT_VIS_ALWAYS"] = "항상 표시"
L["OPT_VIS_COMBAT"] = "전투 중에만"
L["OPT_VIS_SMART"] = "전투 중 또는 토템 활성 시"
L["RESCAN"] = "재검색"
L["TOTEM_LIST_HINT"] = "체크를 해제하면 바에서 숨겨집니다."
L["GROUP_BASE"] = "기본"
L["GROUP_TALENT"] = "특성"
L["GROUP_HERO"] = "영웅"
L["GROUP_PVP"] = "PvP"
L["GROUP_ETC"] = "기타"

L["CONFIG_IN_COMBAT"] = "전투 중에는 설정 창을 열 수 없습니다 - 전투가 끝나면 자동으로 열립니다."
L["TOTEM_READY"] = "%s 사용 가능!"
L["READY_ALERT"] = "사용 가능 알림"
L["READY_ALERT_TIP"] = "이 토템의 재사용 대기시간이 끝나면 알림을 표시합니다."
L["READY_ALERT_SHORT"] = "알림"
