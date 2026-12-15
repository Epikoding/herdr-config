#!/bin/sh
. "$HOME/.config/herdr/tests/harness.sh"
S="$HOME/.config/herdr/bin/even-layout.sh"
p=$(mk_ws ev); ws=$(ws_of "$p")
q=$(jget "$("$HERDR_BIN" pane split "$p" --direction right --ratio 0.8 --no-focus)" 'd["result"]["pane"]["pane_id"]')
r=$(jget "$("$HERDR_BIN" pane split "$q" --direction right --ratio 0.9 --no-focus)" 'd["result"]["pane"]["pane_id"]')
# 트리: split(p | split(q | r)) → 균등이면 루트 1/3, 안쪽 1/2
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "exit 0"
exp=$(herdr_api layout.export "{\"pane_id\":\"$p\"}")
assert_eq "$(jget "$exp" 'round(d["result"]["layout"]["root"]["ratio"],3)')" 0.333 "root ratio 1/3"
assert_eq "$(jget "$exp" 'round(d["result"]["layout"]["root"]["second"]["ratio"],3)')" 0.5 "inner ratio 1/2"
# 회귀: 소켓이 죽어 layout.export가 빈 응답이면 exit 1. (예전엔 python 크래시가 exit 0으로 가려졌다)
HERDR_SOCKET_PATH="$HOME/.config/herdr/sessions/migtest/nope.sock" HERDR_ACTIVE_PANE_ID="$p" "$S" 2>/dev/null
assert_eq "$?" 1 "dead socket → exit 1"
teardown "$ws"; echo "ALL OK"
