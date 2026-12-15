#!/bin/sh
# prefix+shift+m flip-split.sh 테스트 — migtest 세션 전용.
. "$HOME/.config/herdr/tests/harness.sh"
S="$HOME/.config/herdr/bin/flip-split.sh"
rect() { "$HERDR_BIN" pane layout --pane "$1" | python3 -c 'import sys,json; l=json.load(sys.stdin)["result"]["layout"]; p=next(p for p in l["panes"] if p["pane_id"]==sys.argv[1]); print(p["rect"][sys.argv[2]])' "$1" "$2"; }
splits() { "$HERDR_BIN" pane layout --pane "$1" | python3 -c 'import sys,json; l=json.load(sys.stdin)["result"]["layout"]; print(" ".join(s["direction"] for s in l["splits"]))'; }
focused() { "$HERDR_BIN" pane layout --pane "$1" | python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["layout"]["focused_pane_id"])'; }
p=$(mk_ws fs); ws=$(ws_of "$p"); t=$(tab_of "$p")
trap 'teardown "$ws"' EXIT
# 0) 단일 pane → exit 1, 레이아웃 불변
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 1 "single: exit 1"
assert_eq "$(pane_count "$ws")" 1 "single: pane 수 불변"
# 1) 위아래(p 위, q 아래, 0.3) → 뒤집기 → 좌우(p 왼쪽), 비율 유지, 커서 p, 탭 수 1
q=$(jget "$("$HERDR_BIN" pane split "$p" --direction down --ratio 0.3 --no-focus)" 'd["result"]["pane"]["pane_id"]')
assert_eq "$(splits "$p")" "down" "prep: down 분할"
"$S" --origin "$p" | python3 -c 'import sys,json; d=json.load(sys.stdin); assert d["direction"]=="down" and d["sibling"]==sys.argv[1] and d["main_first"] is True, d' "$q"; assert_eq "$?" 0 "--origin: 방향·이웃·순서"
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "flip1: exit 0"
assert_eq "$(splits "$p")" "right" "flip1: right 분할로"
assert_eq "$(tab_of "$p")" "$t" "flip1: 같은 탭"
assert_eq "$("$HERDR_BIN" tab list --workspace "$ws" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)["result"]["tabs"]))')" 1 "flip1: 임시 탭 닫힘"
[ "$(rect "$p" x)" -lt "$(rect "$q" x)" ] && echo "ok   flip1: p 가 왼쪽(순서 유지)" || { echo "FAIL flip1: 순서"; exit 1; }
assert_eq "$("$HERDR_BIN" pane layout --pane "$p" | python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["layout"]["splits"][0]["ratio"])')" 0.3 "flip1: 비율 0.3 유지"
assert_eq "$(focused "$p")" "$p" "flip1: 커서는 p"
pty_check "flip1: p pty" "$p"; pty_check "flip1: q pty" "$q"   # herdr #5000 우회 검증
# 2) 다시 뒤집기 → 위아래, p 위
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "flip2: exit 0"
assert_eq "$(splits "$p")" "down" "flip2: down 분할로"
[ "$(rect "$p" y)" -lt "$(rect "$q" y)" ] && echo "ok   flip2: p 가 위(순서 유지)" || { echo "FAIL flip2: 순서"; exit 1; }
# 3) 둘째(q, 아래) 쪽에서 뒤집기 → 좌우, q 가 오른쪽
HERDR_ACTIVE_PANE_ID="$q" "$S"; assert_eq "$?" 0 "flip3(q): exit 0"
assert_eq "$(splits "$p")" "right" "flip3: right 분할로"
[ "$(rect "$q" x)" -gt "$(rect "$p" x)" ] && echo "ok   flip3: q 가 오른쪽(순서 유지)" || { echo "FAIL flip3: 순서"; exit 1; }
assert_eq "$(focused "$q")" "$q" "flip3: 커서는 q"
# 4) 3-pane: r 를 q 아래에 추가 후 p 뒤집기 → 오류 없이 p 는 같은 탭, pane 3개
r=$(jget "$("$HERDR_BIN" pane split "$q" --direction down --no-focus)" 'd["result"]["pane"]["pane_id"]')
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "flip4(3-pane): exit 0"
assert_eq "$(tab_of "$p")" "$t" "flip4: 같은 탭"
assert_eq "$(pane_count "$ws")" 3 "flip4: pane 3개 유지"
echo "ALL OK"
