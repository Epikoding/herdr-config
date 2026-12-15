#!/bin/sh
. "$HOME/.config/herdr/tests/harness.sh"
r=$(herdr_api ping); assert_eq "$?" 0 "ping ok"
assert_eq "$(jget "$r" 'd["result"]["type"]')" pong "pong"
herdr_api layout.export '{"pane_id":"w9:p9"}' >/dev/null; assert_eq "$?" 1 "error → return 1"
p=$(mk_ws lib); ws=$(ws_of "$p")
assert_eq "$(pane_count "$ws")" 1 "mk_ws 1 pane"
# resync_sizes(herdr #5000 우회) — 클라이언트가 붙어 있을 때만 PTY 를 검사한다
q=$(jget "$("$HERDR_BIN" pane split "$p" --direction right --ratio 0.5 --no-focus)" 'd["result"]["pane"]["pane_id"]')
"$HERDR_BIN" pane move "$q" --new-tab --no-focus >/dev/null; sleep 0.5          # q 혼자인 새 탭 + p 혼자 남음 → 둘 다 옛 크기
resync_sizes "$q"; assert_eq "$?" 0 "resync_sizes(root-only) exit 0"; sleep 0.5
pty_check "resync root-only: q" "$q"; pty_check "resync root-only: p(남은 쪽)" "$p"
t0=$(tab_of "$p"); "$HERDR_BIN" pane move "$q" --tab "$t0" --split right --target-pane "$p" --ratio 0.5 --no-focus >/dev/null; sleep 0.5
resync_sizes "$p"; assert_eq "$?" 0 "resync_sizes(split) exit 0"; sleep 0.5
pty_check "resync split: p" "$p"; pty_check "resync split: q" "$q"
echo "info PTY_LIVE=$PTY_LIVE"
teardown "$ws"; echo "ALL OK"
