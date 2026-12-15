#!/bin/sh
# test-center-zoom.sh — prefix+z 가운데 정렬 스크립트 테스트 (migtest 세션 전용).
# CZ_SCRIPT 로 검사할 스크립트 경로를 바꿀 수 있다(교체 전 .new 검증용).
. "$HOME/.config/herdr/tests/harness.sh"
S="${CZ_SCRIPT:-$HOME/.config/herdr/bin/center-zoom.sh}"
SD="$HOME/.config/herdr/state/center-zoom/migtest"   # 스크립트가 HERDR_SESSION 별로 나눠 쓰는 상태 폴더
sfile() { printf '%s/%s.json' "$SD" "$(printf '%s' "$1" | tr ':' '_')"; }
st() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$1" "$2"; }
sp() { jget "$("$HERDR_BIN" pane split "$1" --direction "$2" --ratio "$3" --no-focus)" 'd["result"]["pane"]["pane_id"]'; }
alive() { "$HERDR_BIN" pane get "$1" >/dev/null 2>&1; }
label_of() { "$HERDR_BIN" pane list --workspace "$1" | python3 -c 'import sys,json; print([p.get("label") for p in json.load(sys.stdin)["result"]["panes"] if p["pane_id"]==sys.argv[1]][0])' "$2"; }
tab_count() { "$HERDR_BIN" tab list | python3 -c 'import sys,json; print(len([t for t in json.load(sys.stdin)["result"]["tabs"] if t.get("workspace_id")==sys.argv[1]]))' "$1"; }
tab_panes() { "$HERDR_BIN" pane list --workspace "$1" | python3 -c 'import sys,json; print(len([p for p in json.load(sys.stdin)["result"]["panes"] if p["tab_id"]==sys.argv[1]]))' "$2"; }
# tree_json <pane> — 그 pane 이 속한 탭의 배치를 비교용 한 줄 JSON 으로(비율은 소수 4자리).
tree_json() { herdr_api layout.export "{\"pane_id\":\"$1\"}" | python3 -c '
import sys, json
r = json.load(sys.stdin)["result"]["layout"]["root"]
def norm(n):
    if n["type"] == "split":
        return {"t": "s", "d": n["direction"], "r": round(n["ratio"], 4), "a": norm(n["first"]), "b": norm(n["second"])}
    return {"t": "p", "id": n.get("pane_id")}
print(json.dumps(norm(r), sort_keys=True))'; }
subst() { python3 -c 'import sys; print(sys.argv[1].replace(sys.argv[2], sys.argv[3]))' "$1" "$2" "$3"; }

p=$(mk_ws cz); ws=$(ws_of "$p")
echo "info PTY_LIVE=$PTY_LIVE (1=클라이언트 붙음, PTY 크기 검사 수행)"
cleanup() { teardown "$ws"; rm -rf "${SD:?}"; }
trap cleanup EXIT

# 1) 단일 pane: 적용 → 3 pane, 가운데가 원본, 폭≈목표
HERDR_ACTIVE_PANE_ID="$p" CENTER_ZOOM_COLS=40 "$S"; assert_eq "$?" 0 "apply exit 0"
assert_eq "$(pane_count "$ws")" 3 "pads created"
lay=$("$HERDR_BIN" pane layout --pane "$p")
mid=$(jget "$lay" 'sorted(d["result"]["layout"]["panes"], key=lambda x: x["rect"]["x"])[1]["pane_id"]')
assert_eq "$mid" "$p" "main is middle"
w=$(jget "$lay" '[x for x in d["result"]["layout"]["panes"] if x["pane_id"]=="'"$p"'"][0]["rect"]["width"]')
if [ "$w" -ge 39 ] && [ "$w" -le 41 ]; then echo "ok   main width $w (~40)"; else echo "FAIL main width $w"; exit 1; fi
t=$(tab_of "$p"); sf=$(sfile "$t")
[ -f "$sf" ] && echo "ok   state file (session dir)" || { echo "FAIL state file $sf"; exit 1; }
assert_eq "$(st "$sf" 'len(d["pads"])')" 2 "state records 2 pads"
assert_eq "$(st "$sf" 'd["origin"]')" None "single pane: no origin"
# 2) 해제 → 1 pane, 상태 파일 삭제
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "release exit 0"
assert_eq "$(pane_count "$ws")" 1 "pads removed"
[ ! -f "$sf" ] && echo "ok   state removed" || { echo "FAIL state remains"; exit 1; }
# 2b) 낡은 상태 파일(main이 없는 pane) → 지우고 적용으로 흘러간다
printf '{"main":"w9:p99","pads":["w9:p98"],"origin":null}\n' > "$sf"
HERDR_ACTIVE_PANE_ID="$p" CENTER_ZOOM_COLS=40 "$S"; assert_eq "$?" 0 "stale state exit 0"
assert_eq "$(pane_count "$ws")" 3 "stale: fell through to apply"
assert_eq "$(st "$sf" 'd["main"]')" "$p" "stale: state rewritten for live pane"
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "stale cleanup exit 0"
assert_eq "$(pane_count "$ws")" 1 "stale cleanup: back to 1 pane"

# 3) 다중 pane(단순): p 왼쪽·q 오른쪽. p 적용 → 새 탭에 3개, 원 탭엔 q + 자리표시(↩ 라벨). 해제 → 원 탭 2개, p 첫 칸, 비율 0.5, 자리표시 닫힘
"$HERDR_BIN" pane rename "$p" "메인" >/dev/null
q=$(sp "$p" right 0.5)
t0=$(tab_of "$p")
HERDR_ACTIVE_PANE_ID="$p" CENTER_ZOOM_COLS=40 "$S"; assert_eq "$?" 0 "apply(multi) exit 0"
t1=$(tab_of "$p"); [ "$t1" != "$t0" ] && echo "ok   moved to new tab" || { echo "FAIL: new tab expected"; exit 1; }
assert_eq "$(pane_count "$ws")" 5 "origin(q+↩) 2 + zoom 3 panes"
sf1=$(sfile "$t1")
ph=$(st "$sf1" 'd["origin"]["placeholder"]')
assert_eq "$(tab_of "$ph")" "$t0" "placeholder sits in origin tab"
assert_eq "$(st "$sf1" 'd["origin"]["tab_id"]')" "$t0" "origin tab recorded"
assert_eq "$(label_of "$ws" "$ph")" "↩ 메인" "placeholder label = ↩ <main label>"
for pad in $(st "$sf1" '" ".join(d["pads"])'); do assert_eq "$(label_of "$ws" "$pad")" "·" "pad label ·"; done
lay=$("$HERDR_BIN" pane layout --pane "$p")
assert_eq "$(jget "$lay" 'sorted(d["result"]["layout"]["panes"], key=lambda x: x["rect"]["x"])[1]["pane_id"]')" "$p" "multi: main is middle of zoom tab"
w=$(jget "$lay" '[x for x in d["result"]["layout"]["panes"] if x["pane_id"]=="'"$p"'"][0]["rect"]["width"]')
if [ "$w" -ge 39 ] && [ "$w" -le 41 ]; then echo "ok   multi: main width $w (~40)"; else echo "FAIL multi: main width $w"; exit 1; fi
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "release(multi) exit 0"
assert_eq "$(tab_of "$p")" "$t0" "back to origin tab"
assert_eq "$(pane_count "$ws")" 2 "origin has 2 panes"
alive "$ph" && { echo "FAIL placeholder still alive"; exit 1; } || echo "ok   placeholder closed"
lay=$("$HERDR_BIN" pane layout --pane "$p")
assert_eq "$(jget "$lay" 'sorted(d["result"]["layout"]["panes"], key=lambda x: x["rect"]["x"])[0]["pane_id"]')" "$p" "main restored to first slot"
assert_eq "$(jget "$lay" 'd["result"]["layout"]["splits"][0]["ratio"]')" 0.5 "ratio restored"
assert_eq "$(tab_count "$ws")" 1 "zoom tab closed by herdr"

# 4) 좁은 화면 폴백: 목표 200 > 94 → zoom on, pane 수 불변
HERDR_ACTIVE_PANE_ID="$p" CENTER_ZOOM_COLS=200 "$S"; assert_eq "$?" 0 "narrow exit 0"
assert_eq "$(pane_count "$ws")" 2 "narrow: no pads"
assert_eq "$(jget "$("$HERDR_BIN" pane layout --pane "$p")" 'd["result"]["layout"]["zoomed"]')" True "narrow: zoomed"
# 4b) 폴백은 토글이다 — 한 번 더 누르면 확대가 풀린다 (tmux resize-pane -Z 동등)
HERDR_ACTIVE_PANE_ID="$p" CENTER_ZOOM_COLS=200 "$S"; assert_eq "$?" 0 "narrow toggle exit 0"
assert_eq "$(jget "$("$HERDR_BIN" pane layout --pane "$p")" 'd["result"]["layout"]["zoomed"]')" False "narrow: unzoomed by toggle"

# 5) 고정(--pin): 적용 → 새 탭 → --pin → origin 삭제 + 자리표시 닫힘 → 해제해도 새 탭에 남는다
"$HERDR_BIN" pane zoom "$p" --off >/dev/null 2>&1
t0=$(tab_of "$p")
HERDR_ACTIVE_PANE_ID="$p" "$S" --pin 2>/dev/null; assert_eq "$?" 1 "pin: 정렬 상태 아니면 exit 1"
HERDR_ACTIVE_PANE_ID="$p" CENTER_ZOOM_COLS=40 "$S"; assert_eq "$?" 0 "pin: apply(multi) exit 0"
t1=$(tab_of "$p"); [ "$t1" != "$t0" ] && echo "ok   pin: 새 탭으로 뺌" || { echo "FAIL pin: new tab expected"; exit 1; }
sf1=$(sfile "$t1")
ph=$(st "$sf1" 'd["origin"]["placeholder"]')
assert_eq "$(st "$sf1" 'd["origin"] is not None')" True "pin: 적용 직후엔 origin 있음"
HERDR_ACTIVE_PANE_ID="$p" "$S" --pin; assert_eq "$?" 0 "pin: --pin exit 0"
assert_eq "$(st "$sf1" 'd["origin"]')" None "pin: origin 지워짐"
assert_eq "$(st "$sf1" 'len(d["pads"])')" 2 "pin: pads 기록 유지"
alive "$ph" && { echo "FAIL pin: placeholder still alive"; exit 1; } || echo "ok   pin: 자리표시 닫힘"
assert_eq "$(tab_panes "$ws" "$t0")" 1 "pin: 원 탭엔 q 하나(자리 메움)"
HERDR_ACTIVE_PANE_ID="$p" "$S" --pin; assert_eq "$?" 0 "pin: 두 번 눌러도 exit 0(이미 고정)"
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "pin: release exit 0"
assert_eq "$(tab_of "$p")" "$t1" "pin: 해제 후에도 새 탭에 남음"
assert_eq "$(tab_panes "$ws" "$t1")" 1 "pin: 새 탭엔 pane 1개(여백 닫힘)"
"$HERDR_BIN" pane close "$q" >/dev/null 2>&1   # 원 탭을 비워 닫고 p 혼자 남긴다
assert_eq "$(pane_count "$ws")" 1 "pin: 정리 후 p 하나"

# 6) 깊은 배치(p 왼쪽 0.4 · 오른쪽 2×2 바둑판): 적용 → 원 탭 배치가 p→자리표시만 바뀐 채 그대로, 해제 → 원래 배치와 완전 동일
"$HERDR_BIN" pane rename "$p" "허브" >/dev/null
A=$(sp "$p" right 0.4); B=$(sp "$A" down 0.5); C=$(sp "$A" right 0.5); D=$(sp "$B" right 0.5)
before=$(tree_json "$p"); t0=$(tab_of "$p")
t_a=$(python3 -c "import time; print(time.time())")
HERDR_ACTIVE_PANE_ID="$p" CENTER_ZOOM_COLS=40 "$S"; assert_eq "$?" 0 "deep: apply exit 0"
t_b=$(python3 -c "import time; print(time.time())"); echo "info deep: apply $(python3 -c "print(round($t_b-$t_a,2))")s"
t1=$(tab_of "$p"); [ "$t1" != "$t0" ] && echo "ok   deep: moved to new tab" || { echo "FAIL deep: new tab expected"; exit 1; }
sf1=$(sfile "$t1"); ph=$(st "$sf1" 'd["origin"]["placeholder"]')
assert_eq "$(tree_json "$A")" "$(subst "$before" "$p" "$ph")" "deep: origin tree intact with placeholder in p's slot"
assert_eq "$(label_of "$ws" "$ph")" "↩ 허브" "deep: placeholder label"
pty_check "deep: after apply" "$p"
t_a=$(python3 -c "import time; print(time.time())")
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "deep: release exit 0"
t_b=$(python3 -c "import time; print(time.time())"); echo "info deep: release $(python3 -c "print(round($t_b-$t_a,2))")s"
assert_eq "$(tree_json "$p")" "$before" "deep: tree restored exactly (ids + ratios)"
pty_check "deep: after release" "$p"
alive "$ph" && { echo "FAIL deep: placeholder alive"; exit 1; } || echo "ok   deep: placeholder closed"
assert_eq "$(tab_count "$ws")" 1 "deep: zoom tab gone"
[ ! -f "$sf1" ] && echo "ok   deep: state removed" || { echo "FAIL deep: state remains"; exit 1; }

# 7) 자리표시 pane 에서 prefix+z → 같은 복귀
HERDR_ACTIVE_PANE_ID="$p" CENTER_ZOOM_COLS=40 "$S"; assert_eq "$?" 0 "from-ph: apply exit 0"
t1=$(tab_of "$p"); sf1=$(sfile "$t1"); ph=$(st "$sf1" 'd["origin"]["placeholder"]')
HERDR_ACTIVE_PANE_ID="$ph" "$S"; assert_eq "$?" 0 "from-ph: release via placeholder exit 0"
assert_eq "$(tree_json "$p")" "$before" "from-ph: tree restored exactly"
[ ! -f "$sf1" ] && echo "ok   from-ph: state removed" || { echo "FAIL from-ph: state remains"; exit 1; }
assert_eq "$(tab_count "$ws")" 1 "from-ph: zoom tab gone"

# 7b) 좁은 칸(바둑판 한 칸 A, 36칸 < 목표 40 → 세로 자리표시): 적용 → A가 가운데 40칸, 해제 → 배치 완전 복원
HERDR_ACTIVE_PANE_ID="$A" CENTER_ZOOM_COLS=40 "$S"; assert_eq "$?" 0 "narrow-cell: apply exit 0"
tA=$(tab_of "$A"); [ "$tA" != "$t0" ] && echo "ok   narrow-cell: moved to new tab" || { echo "FAIL narrow-cell: new tab expected"; exit 1; }
sfA=$(sfile "$tA"); phA=$(st "$sfA" 'd["origin"]["placeholder"]')
assert_eq "$(tree_json "$p")" "$(subst "$before" "$A" "$phA")" "narrow-cell: origin tree intact with placeholder in A's slot"
layA=$("$HERDR_BIN" pane layout --pane "$A")
assert_eq "$(jget "$layA" 'sorted(d["result"]["layout"]["panes"], key=lambda x: x["rect"]["x"])[1]["pane_id"]')" "$A" "narrow-cell: A is middle"
wA=$(jget "$layA" '[x for x in d["result"]["layout"]["panes"] if x["pane_id"]=="'"$A"'"][0]["rect"]["width"]')
if [ "$wA" -ge 39 ] && [ "$wA" -le 41 ]; then echo "ok   narrow-cell: A width $wA (~40)"; else echo "FAIL narrow-cell: A width $wA"; exit 1; fi
pty_check "narrow-cell: after apply" "$A"
HERDR_ACTIVE_PANE_ID="$A" "$S"; assert_eq "$?" 0 "narrow-cell: release exit 0"
assert_eq "$(tree_json "$p")" "$before" "narrow-cell: tree restored exactly"
pty_check "narrow-cell: after release" "$A"
assert_eq "$(tab_count "$ws")" 1 "narrow-cell: zoom tab gone"

# 8) 자리표시가 그새 닫힘 → 해제하면 여백만 닫고 새 탭에 남는다(알림), 상태 삭제
HERDR_ACTIVE_PANE_ID="$p" CENTER_ZOOM_COLS=40 "$S"; assert_eq "$?" 0 "ph-gone: apply exit 0"
t1=$(tab_of "$p"); sf1=$(sfile "$t1"); ph=$(st "$sf1" 'd["origin"]["placeholder"]')
"$HERDR_BIN" pane close "$ph" >/dev/null 2>&1
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "ph-gone: release exit 0"
assert_eq "$(tab_of "$p")" "$t1" "ph-gone: stays in zoom tab"
assert_eq "$(tab_panes "$ws" "$t1")" 1 "ph-gone: pads closed"
[ ! -f "$sf1" ] && echo "ok   ph-gone: state removed" || { echo "FAIL ph-gone: state remains"; exit 1; }
assert_eq "$(tree_json "$A")" "$(subst "$before" "$p" "$A" | python3 -c 'import sys,json; d=json.loads(sys.stdin.read()); print(json.dumps(d["b"], sort_keys=True))')" "ph-gone: origin grid collapsed to fill (as before this change)"

# 9) main 이 죽은 뒤 자리표시에서 prefix+z → 자리표시만 닫고 상태 삭제
HERDR_ACTIVE_PANE_ID="$A" CENTER_ZOOM_COLS=40 "$S"; assert_eq "$?" 0 "main-dead: apply(A) exit 0"
tA=$(tab_of "$A"); sfA=$(sfile "$tA"); phA=$(st "$sfA" 'd["origin"]["placeholder"]')
"$HERDR_BIN" pane close "$A" >/dev/null 2>&1
HERDR_ACTIVE_PANE_ID="$phA" "$S"; assert_eq "$?" 0 "main-dead: z on placeholder exit 0"
alive "$phA" && { echo "FAIL main-dead: placeholder alive"; exit 1; } || echo "ok   main-dead: placeholder closed"
[ ! -f "$sfA" ] && echo "ok   main-dead: state removed" || { echo "FAIL main-dead: state remains"; exit 1; }

# 10) 옛 형식 기록(이웃 pane 방식, placeholder 없음) → 자동 복귀하지 않고 여백만 닫고 남는다(알림), 상태 삭제
t1=$(tab_of "$p"); sf1=$(sfile "$t1")
printf '{"main":"%s","pads":[],"origin":{"tab_id":"%s","sibling":"%s","direction":"right","ratio":0.4,"main_first":true}}\n' "$p" "$t0" "$B" > "$sf1"
HERDR_ACTIVE_PANE_ID="$p" "$S"; assert_eq "$?" 0 "legacy: release exit 0"
assert_eq "$(tab_of "$p")" "$t1" "legacy: stays in its tab"
[ ! -f "$sf1" ] && echo "ok   legacy: state removed" || { echo "FAIL legacy: state remains"; exit 1; }
echo "ALL OK"
