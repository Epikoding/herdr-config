#!/bin/sh
# harness.sh — migtest 세션 전용 테스트 헬퍼. 기본 세션은 절대 건드리지 않는다.
export HERDR_SESSION=migtest
export HERDR_SOCKET_PATH="$HOME/.config/herdr/sessions/migtest/herdr.sock"
export HERDR_BIN_PATH="$(command -v herdr 2>/dev/null || printf %s /opt/homebrew/bin/herdr)"
[ -S "$HERDR_SOCKET_PATH" ] || { echo "migtest 서버 없음: cd ~ && nohup herdr --session migtest server >/dev/null 2>&1 &" >&2; exit 2; }
. "$HOME/.config/herdr/bin/lib.sh"
mk_ws() { _r=$("$HERDR_BIN" workspace create --cwd "$HOME" --label "t-$1" --focus) || exit 2; jget "$_r" 'd["result"]["root_pane"]["pane_id"]'; }
ws_of() { _r=$("$HERDR_BIN" pane get "$1"); jget "$_r" 'd["result"]["pane"]["workspace_id"]'; }
tab_of() { _r=$("$HERDR_BIN" pane get "$1"); jget "$_r" 'd["result"]["pane"]["tab_id"]'; }
pane_count() { _r=$("$HERDR_BIN" pane list --workspace "$1"); jget "$_r" 'len(d["result"]["panes"])'; }
assert_eq() { if [ "$1" = "$2" ]; then echo "ok   $3"; else echo "FAIL $3: expected [$2] got [$1]"; exit 1; fi; }
# PTY 크기 검사 — 클라이언트가 붙어 있을 때만 의미가 있다(headless 서버는 PTY 를 칸에 맞추지 않음, 2026-11-10 실측).
# 붙이는 법: 일반 터미널에서 `herdr --session migtest`(또는 scratch 의 pty_attach.py 처럼 HERDR_*·CLAUDE* env 를 지운 pty 자식).
PTY_LIVE=0; pgrep -f 'herdr --session migtest$' >/dev/null 2>&1 && PTY_LIVE=1
pty_of() { _pid=$("$HERDR_BIN" pane process-info --pane "$1" | python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["process_info"]["shell_pid"])'); printf '/dev/%s' "$(ps -o tty= -p "$_pid" | tr -d ' ')"; }
rect_wh() { "$HERDR_BIN" pane layout --pane "$1" | python3 -c 'import sys,json; l=json.load(sys.stdin)["result"]["layout"]; r=[p["rect"] for p in l["panes"] if p["pane_id"]==sys.argv[1]][0]; print(r["width"], r["height"])' "$1"; }
# pty_check <라벨> <pane> — PTY 가 칸 크기와 맞는지(스크롤바·테두리 몫으로 폭 ≤4·높이 ≤3 차이 허용). headless 면 건너뛴다.
pty_check() {
  [ "$PTY_LIVE" = 1 ] || return 0
  _l=$1; _p=$2; set -- $(rect_wh "$_p") $(stty -f "$(pty_of "$_p")" size 2>/dev/null | awk '{print $2, $1}')
  if [ "${3:-0}" -ge $(( $1 - 4 )) ] && [ "${3:-0}" -le "$1" ] && [ "${4:-0}" -ge $(( $2 - 3 )) ] && [ "${4:-0}" -le "$2" ]; then echo "ok   $_l: pty ${3}x${4} ~ rect ${1}x${2}"; else echo "FAIL $_l: pty ${3:-?}x${4:-?} vs rect ${1}x${2}"; exit 1; fi
}
teardown() { for _p in $("$HERDR_BIN" pane list --workspace "$1" | python3 -c 'import sys,json; print(" ".join(p["pane_id"] for p in json.load(sys.stdin)["result"]["panes"]))'); do "$HERDR_BIN" pane close "$_p" >/dev/null 2>&1; done; }
