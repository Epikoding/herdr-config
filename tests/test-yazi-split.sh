#!/bin/sh
. "$HOME/.config/herdr/tests/harness.sh"
S="$HOME/.config/herdr/bin/yazi-split.sh"
base=$(mktemp -d "$HOME/.config/herdr/state/yzcwd.XXXXXX") || exit 2
trap 'rm -rf "$base"' EXIT
cwd="$base/has space"; mkdir -p "$cwd" || exit 2
p=$(mk_ws yz); ws=$(ws_of "$p")
HERDR_ACTIVE_PANE_ID="$p" HERDR_ACTIVE_PANE_CWD="$cwd" YAZI_SPLIT_CMD="exec sleep 300" "$S"; assert_eq "$?" 0 "exit 0"
assert_eq "$(pane_count "$ws")" 2 "split created"
lay=$("$HERDR_BIN" pane layout --pane "$p")
right=$(jget "$lay" 'sorted(d["result"]["layout"]["panes"], key=lambda x: x["rect"]["x"])[1]["pane_id"]')
[ "$right" != "$p" ] || { echo "FAIL: new pane must be on the right"; exit 1; }; echo "ok   new pane right"
assert_eq "$(jget "$lay" 'd["result"]["layout"]["focused_pane_id"]')" "$right" "new pane focused"
w=$(jget "$lay" 'd["result"]["layout"]["splits"][0]["ratio"]'); assert_eq "$w" 0.5 "ratio 0.5"
assert_eq "$(jget "$("$HERDR_BIN" pane get "$right")" 'd["result"]["pane"]["cwd"]')" "$cwd" "new pane cwd = HERDR_ACTIVE_PANE_CWD"
# 새 pane 의 셸이 뜨는 시간은 부하에 따라 다르다 → 최대 10초까지 다시 본다
sent=1; for _i in $(seq 50); do "$HERDR_BIN" pane process-info --pane "$right" | grep -q '"sleep"' && { sent=0; break; }; sleep 0.2; done
assert_eq "$sent" 0 "command sent to new pane"
teardown "$ws"; rm -rf "$base"; echo "ALL OK"
