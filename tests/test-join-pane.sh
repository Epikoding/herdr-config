#!/bin/sh
# prefix+m join-pane-picker.sh 테스트 — migtest 세션 전용. 기본 세션은 건드리지 않는다.
. "$HOME/.config/herdr/tests/harness.sh"
S="$HOME/.config/herdr/bin/join-pane-picker.sh"
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
new_tab() {  # new_tab <ws> <label> → "tab_id pane_id"
  _r=$("$HERDR_BIN" tab create --workspace "$1" --cwd "$HOME" --label "$2" --no-focus) || exit 2
  printf '%s %s\n' "$(jget "$_r" 'd["result"]["tab"]["tab_id"]')" "$(jget "$_r" 'd["result"]["root_pane"]["pane_id"]')"
}
focused_pane() { "$HERDR_BIN" api snapshot | python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["snapshot"]["focused_pane_id"])'; }
tab_count() { "$HERDR_BIN" tab list --workspace "$1" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)["result"]["tabs"]))'; }
rect_of() {  # rect_of <pane> <field> — 그 pane이 속한 탭 레이아웃에서 x 또는 y
  "$HERDR_BIN" pane layout --pane "$1" | python3 -c 'import sys,json; l=json.load(sys.stdin)["result"]["layout"]; print(next(p["rect"][sys.argv[2]] for p in l["panes"] if p["pane_id"]==sys.argv[1]))' "$1" "$2"
}

# 준비: 워크스페이스 하나에 탭 셋 — 현재 탭(home), 다른 탭 둘(alpha·beta). 다른 워크스페이스(other)도 하나.
p_home=$(mk_ws jpA); ws=$(ws_of "$p_home"); t_home=$(tab_of "$p_home")
set -- $(new_tab "$ws" alpha); t_alpha=$1; p_alpha=$2
set -- $(new_tab "$ws" beta);  t_beta=$1;  p_beta=$2
"$HERDR_BIN" pane split "$p_beta" --direction right --no-focus >/dev/null
"$HERDR_BIN" pane rename "$p_alpha" "알파 작업" >/dev/null
p_other=$(mk_ws jpB); ws_other=$(ws_of "$p_other")
# 붙어 있는 클라이언트의 기본 워크스페이스(~) 같은 남의 워크스페이스는 목록 줄 수를 흐트러뜨린다 → 우리 것을 만든 뒤 닫는다
for _w in $("$HERDR_BIN" workspace list | python3 -c 'import sys,json; ws=json.load(sys.stdin)["result"]["workspaces"]; print(" ".join(w["workspace_id"] for w in ws if w["workspace_id"] not in sys.argv[1:]))' "$ws" "$ws_other"); do "$HERDR_BIN" workspace close "$_w" >/dev/null 2>&1; done
trap 'rm -f "${snap:-}" "${fake:-}"; teardown "$ws"; teardown "$ws_other" 2>/dev/null' EXIT   # 중간 실패해도 migtest 에 잔재를 안 남긴다
"$HERDR_BIN" workspace focus "$ws" >/dev/null; "$HERDR_BIN" tab focus "$t_home" >/dev/null
export HERDR_ACTIVE_WORKSPACE_ID="$ws" HERDR_ACTIVE_TAB_ID="$t_home" HERDR_ACTIVE_PANE_ID="$p_home"
snap=$(mktemp -t jp-test)
# rename 직후 스냅샷에 라벨이 아직 안 실릴 때가 있다(실측 flaky) → 라벨이 보일 때까지 최대 2초 재시도
for _i in 1 2 3 4 5 6 7 8 9 10; do
  "$HERDR_BIN" api snapshot > "$snap"
  grep -q '알파 작업' "$snap" && break; sleep 0.2
done

# 1) --list: 현재 탭만 뺀 전부 — 같은 ws 의 다른 탭 3개가 위, 다른 ws 의 1개가 아래. 탭 이름·라벨 표시.
list=$("$S" --list "$snap" "$t_home" | strip); assert_eq "$?" 0 "--list exit 0"
assert_eq "$(printf '%s\n' "$list" | wc -l | tr -d ' ')" 4 "list: 다른 탭 3 + 다른 space 1 = 4줄"
printf '%s\n' "$list" | grep -q "^$p_home	"; assert_eq "$?" 1 "list: 현재 탭 pane 제외"
printf '%s\n' "$list" | tail -1 | grep -q "^$p_other	.*\[t-jpB · .*\].*⚑ space 닫힘"; assert_eq "$?" 0 "list: 다른 space 는 맨 아래, [space · 탭] + 마지막 pane 표시"
printf '%s\n' "$list" | head -3 | grep -q "t-jpB\|⚑"; assert_eq "$?" 1 "list: 같은 space 줄에는 space 이름·⚑ 없음"
# 탭 이름은 herdr 가 셸 기동 뒤 폴더명으로 덮어쓸 수 있어(alpha→dj 실측) 스냅샷에 실린 이름을 기대값으로 쓴다
tab_label() { python3 -c 'import json,sys; s=json.load(open(sys.argv[1]))["result"]["snapshot"]; print(next(t["label"] for t in s["tabs"] if t["tab_id"]==sys.argv[2]))' "$snap" "$1"; }
printf '%s\n' "$list" | grep -q "^$p_alpha	.*\[$(tab_label "$t_alpha")\].*알파 작업"; assert_eq "$?" 0 "list: 탭 이름 + pane 라벨"
printf '%s\n' "$list" | grep -c "\[$(tab_label "$t_beta")\]" | grep -qx 2; assert_eq "$?" 0 "list: beta 탭 pane 2줄"
printf '%s\n' "$list" | grep -q "\[$(tab_label "$t_beta")\].*~$"; assert_eq "$?" 0 "list: 라벨 없는 pane 은 폴더(~)"
# 1b) --list: 다른 space(other)에서 보면 ws 의 pane 4개가 전부 "다른 space" 줄로, 자기 것은 없음
l2=$("$S" --list "$snap" "$(tab_of "$p_other")" | strip)
assert_eq "$(printf '%s\n' "$l2" | wc -l | tr -d ' ')" 4 "list(other): ws 의 pane 4개"
printf '%s\n' "$l2" | grep -vq "\[t-jpA · "; assert_eq "$?" 1 "list(other): 전부 [t-jpA · 탭] 표기"
printf '%s\n' "$l2" | grep -q "⚑"; assert_eq "$?" 1 "list(other): pane 이 여럿인 space 엔 ⚑ 없음"

# 2) --move: 오른쪽에 붙이기. 탭 ID 바뀌고, 원래 탭(alpha)은 비어서 닫히고, 커서는 현재 pane 유지.
"$S" --move "$p_alpha" right; assert_eq "$?" 0 "--move right exit 0"
assert_eq "$(tab_of "$p_alpha")" "$t_home" "move: alpha pane이 현재 탭으로"
[ "$(rect_of "$p_alpha" x)" -gt "$(rect_of "$p_home" x)" ] && echo "ok   move: 오른쪽에 배치" || { echo "FAIL move: 오른쪽 배치 아님"; exit 1; }
assert_eq "$(tab_count "$ws")" 2 "move: 비워진 alpha 탭 자동 닫힘"
assert_eq "$(focused_pane)" "$p_home" "move: 커서는 현재 pane 유지"
pty_check "move: alpha pty" "$p_alpha"; pty_check "move: home pty" "$p_home"   # herdr #5000 우회 검증
# 2b) --move down
"$S" --move "$p_beta" down; assert_eq "$?" 0 "--move down exit 0"
[ "$(rect_of "$p_beta" y)" -gt "$(rect_of "$p_home" y)" ] && echo "ok   move: 아래에 배치" || { echo "FAIL move: 아래 배치 아님"; exit 1; }
# 2c) 없는 pane → exit 1, 레이아웃 불변
n_before=$(pane_count "$ws")
"$S" --move "w9:p999" right 2>/dev/null; assert_eq "$?" 1 "move: 없는 pane → exit 1"
assert_eq "$(pane_count "$ws")" "$n_before" "move: 실패 시 pane 수 불변"

# 3) 본 경로(가짜 fzf): --expect 형식(첫 줄 키, 둘째 줄 선택)으로 돌려준다.
fake=$(mktemp -t jp-fzf); chmod +x "$fake"
cat > "$fake" <<'EOF'
#!/bin/sh
# 가짜 fzf: FAKE_PICK pane 행을 고른다. FAKE_KEY 는 --expect 로 눌린 키(빈값=Enter). FAKE_PICK 비면 Esc.
in=$(cat); [ -n "${FAKE_PICK:-}" ] || exit 130
printf '%s\n' "${FAKE_KEY:-}"; printf '%s\n' "$in" | grep "^$FAKE_PICK	"
EOF
set -- $(new_tab "$ws" gamma); t_gamma=$1; p_gamma=$2
"$HERDR_BIN" api snapshot > "$snap"
FAKE_PICK="$p_gamma" FAKE_KEY="" FZF_BIN="$fake" "$S"; assert_eq "$?" 0 "main: Enter 선택 → exit 0"
assert_eq "$(tab_of "$p_gamma")" "$t_home" "main: gamma pane이 현재 탭으로(오른쪽)"
set -- $(new_tab "$ws" delta); t_delta=$1; p_delta=$2
FAKE_PICK="$p_delta" FAKE_KEY="ctrl-d" FZF_BIN="$fake" "$S"; assert_eq "$?" 0 "main: ctrl-d 선택 → exit 0"
assert_eq "$(tab_of "$p_delta")" "$t_home" "main: delta pane이 현재 탭으로(아래)"
[ "$(rect_of "$p_delta" y)" -gt "$(rect_of "$p_home" y)" ] && echo "ok   main: ctrl-d 는 아래 배치" || { echo "FAIL main: ctrl-d 아래 배치 아님"; exit 1; }
set -- $(new_tab "$ws" eps); t_eps=$1; p_eps=$2
n_before=$(tab_count "$ws")
FAKE_PICK="" FZF_BIN="$fake" "$S"; assert_eq "$?" 0 "main: Esc → exit 0"
assert_eq "$(tab_count "$ws")" "$n_before" "main: Esc 후 탭 수 불변"
# 3b) 가져올 pane이 없으면 안내 후 exit 0 (Enter 대기는 stdin 이 /dev/null 이라 바로 끝남)
for _p in $("$HERDR_BIN" pane list --workspace "$ws" | python3 -c 'import sys,json; print(" ".join(p["pane_id"] for p in json.load(sys.stdin)["result"]["panes"] if p["tab_id"]!=sys.argv[1]))' "$t_home"); do "$HERDR_BIN" pane close "$_p" >/dev/null; done   # eps + beta 의 남은 짝
assert_eq "$(tab_count "$ws")" 1 "prep: 다른 탭 전부 비움"
# 3c) 다른 space 에서 가져오기(본 경로): pane ID 가 바뀌고 빈 space 는 사라진다
"$HERDR_BIN" api snapshot > "$snap"
FAKE_PICK="$p_other" FAKE_KEY="" FZF_BIN="$fake" "$S"; assert_eq "$?" 0 "main: 다른 space pane 선택 → exit 0"
assert_eq "$(pane_count "$ws")" 6 "main: 다른 space pane 이 현재 탭에 합류(6개)"
"$HERDR_BIN" workspace list | python3 -c 'import sys,json; sys.exit(0 if all(w["workspace_id"]!=sys.argv[1] for w in json.load(sys.stdin)["result"]["workspaces"]) else 1)' "$ws_other"; assert_eq "$?" 0 "main: 비워진 space 는 사라짐"
# 빈 목록 검사는 이 ws 하나만 남은 상태여야 한다 — 3c 에서 other 가 사라졌으므로 성립
out=$(HERDR_ACTIVE_TAB_ID="$t_home" FZF_BIN="$fake" "$S" </dev/null); assert_eq "$?" 0 "main: 빈 목록 → exit 0"
printf '%s\n' "$out" | grep -q '다른 탭에 pane'; assert_eq "$?" 0 "main: 빈 목록 안내 문구"

echo "ALL OK"
