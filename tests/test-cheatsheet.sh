#!/bin/sh
# keys-cheatsheet.sh — herdr 서버 불필요(default-config + config.toml 만 읽음)
S="$HOME/.config/herdr/bin/keys-cheatsheet.sh"
out=$(HERDR_BIN_PATH="$(command -v herdr 2>/dev/null || printf %s /opt/homebrew/bin/herdr)" "$S"); rc=$?
[ "$rc" = 0 ] && echo "ok   exit 0" || { echo "FAIL exit $rc"; exit 1; }
chk() { printf '%s' "$out" | grep -q -- "$1" && echo "ok   $2" || { echo "FAIL $2 (missing: $1)"; exit 1; }; }
chk 'prefix+%' '세로 분할 = config 오버라이드 반영'
chk 'prefix+shift+z' 'zoom 이동 반영'
chk 'prefix+?' '기본값(help) 반영'
chk 'prefix+h / ctrl+alt+h' '배열 바인딩 표기'
chk '가운데 정렬' '사용자 명령 description'
chk 'prefix+\[' '복사 모드 기본값'
chk 'prefix+/' '치트시트 자기 자신'
chk 'prefix+shift+h *pane 왼쪽과 교환' 'pane 교환 내장키 반영'
chk '덮임(last_pane) *pane 오른쪽과 교환' 'pane 교환 키 충돌 표시'
chk '복사 모드 (prefix+\[)' '고정 키 절'
n=$(printf "%s\n" "$out" | grep -o "prefix+" | wc -l | tr -d " "); [ "$n" -ge 40 ] && echo "ok   바인딩 수 $n (≥40)" || { echo "FAIL 바인딩 수 $n"; exit 1; }
# list 모드(기본): 한 줄에 키 하나 + 절 태그, 미배정("-")은 제외, 화면(75줄)에 맞게 66줄 이하
chk '\[사용자 명령\]' 'list: 절 태그'
printf '%s\n' "$out" | grep -q '^ -  ' && { echo "FAIL list: 미배정 키가 남음"; exit 1; } || echo "ok   list: 미배정 키 제외"
rows=$(printf '%s\n' "$out" | wc -l | tr -d ' '); [ "$rows" -le 68 ] && echo "ok   list: $rows 줄 (≤68, 팝업 72 안·화면 75)" || { echo "FAIL list: $rows 줄 — config 의 prefix+/ height 를 올려야 함"; exit 1; }
# cols 모드: 예전 다단 배치가 그대로 남아 있다
cols=$(CHEAT_MODE=cols CHEAT_COLS=2 HERDR_BIN_PATH="$(command -v herdr 2>/dev/null || printf %s /opt/homebrew/bin/herdr)" "$S"); rc=$?
[ "$rc" = 0 ] && echo "ok   cols: exit 0" || { echo "FAIL cols exit $rc"; exit 1; }
printf '%s\n' "$cols" | grep -q '■ 사용자 명령' && echo "ok   cols: 절 제목" || { echo "FAIL cols: 절 제목 없음"; exit 1; }
echo "ALL OK"
