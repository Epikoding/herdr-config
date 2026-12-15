#!/bin/sh
. "$HOME/.config/herdr/tests/harness.sh"
S="$HOME/.config/herdr/bin/command-prompt.sh"
p=$(mk_ws cp); ws=$(ws_of "$p")
printf 'pane split %s --direction right --no-focus\n' "$p" | HERDR_ACTIVE_PANE_ID="$p" "$S" >/dev/null; assert_eq "$?" 0 "split via prompt exit 0"
assert_eq "$(pane_count "$ws")" 2 "prompt executed split"
printf 'herdr tab list\n' | HERDR_ACTIVE_PANE_ID="$p" "$S" | grep -q '"tab_list"'; assert_eq "$?" 0 "herdr 접두 벗기고 출력 표시"
printf '\n' | HERDR_ACTIVE_PANE_ID="$p" "$S" >/dev/null; assert_eq "$?" 0 "empty → exit 0"
# `herdr ` — 접두를 벗기면 토큰이 0개가 된다. 인자 없이 herdr를 부르면 모달 팝업 안에서 중첩 attach를
# 시도하므로, 조용히 exit 0 하고 pane·workspace를 하나도 만들면 안 된다. (매달리면 timeout이 잡는다)
TMO=$(command -v timeout || command -v gtimeout || echo "")
run_cp() { if [ -n "$TMO" ]; then HERDR_ACTIVE_PANE_ID="$p" "$TMO" 5 "$S"; else HERDR_ACTIVE_PANE_ID="$p" "$S"; fi; }
ws_count() { "$HERDR_BIN" workspace list | python3 -c 'import sys,json; print(len(json.load(sys.stdin)["result"]["workspaces"]))'; }
pc0=$(pane_count "$ws"); wc0=$(ws_count)
out0=$(printf 'herdr \n' | run_cp 2>&1); rc0=$?
assert_eq "$rc0" 0 "'herdr ' 토큰0 → exit 0 (5초 내)"
# 가드 이전에는 인자 없는 herdr가 TUI를 띄우려다 panic 메시지를 뱉었다 — 무출력이 진짜 회귀 탐지기다.
assert_eq "$(printf '%s' "$out0" | wc -c | tr -d ' ')" 0 "'herdr ' 무출력 (중첩 attach 미시도)"
assert_eq "$(pane_count "$ws")" "$pc0" "'herdr ' 후 pane 수 불변"
assert_eq "$(ws_count)" "$wc0" "'herdr ' 후 workspace 수 불변"
printf 'no-such-cmd\n' | HERDR_ACTIVE_PANE_ID="$p" "$S" 2>&1 | grep -q '오류'; assert_eq "$?" 0 "error shown"
ls -l "$HOME/.config/herdr/state/command-prompt-history" | grep -q '^-rw-------'; assert_eq "$?" 0 "history 0600"
# 셸 메타문자는 herdr의 인자일 뿐이어야 한다 — eval이면 INJECTED가 출력된다
printf 'tab list; echo INJECTED\n' | HERDR_ACTIVE_PANE_ID="$p" "$S" 2>&1 | grep -q 'INJECTED'; assert_eq "$?" 1 "메타문자 비활성 (INJECTED 미출력)"
# 따옴표로 묶은 인자는 한 낱말로 보존되어야 한다
qout=$(printf 'workspace create --cwd %s --label "a b" --no-focus\n' "$HOME" | HERDR_ACTIVE_PANE_ID="$p" "$S")
qws=$(jget "$qout" 'd["result"]["workspace"]["workspace_id"]')
printf 'workspace list\n' | HERDR_ACTIVE_PANE_ID="$p" "$S" | grep -q '"label":"a b"'; assert_eq "$?" 0 "따옴표 인자 보존"
teardown "$qws"
teardown "$ws"; echo "ALL OK"
