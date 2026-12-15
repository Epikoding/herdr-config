#!/bin/sh
# prefix+z — 확대 대신 "가운데 정렬" (tmux center-zoom.sh 대응).
# 좌우에 빈 pane을 붙여 본문을 CENTER_ZOOM_COLS(기본 140)칸으로 좁힌다. 한 번 더 누르면 해제.
# 다중 pane 탭이면 현재 pane을 새 탭으로 빼서 정렬한다. 빼낼 때 그 자리에 빈 pane(자리표시, 라벨 "↩ <이름>")을
# 남겨 두고, 해제 때 그 옆에 붙인 뒤 자리표시를 닫는다 — herdr는 pane이 닫히면 옆 pane이 그 칸을 그대로
# 물려받으므로 배치가 아무리 깊어도 원래 칸·비율로 돌아온다(2026-11-10 실측, 이웃 하나만 기록하던 옛 방식은
# 이웃이 묶음일 때 그 묶음 안의 한 칸에 끼어들어 배치가 어긋났다).
# 자리표시 pane에서 prefix+z 를 눌러도 같은 복귀다. 원래 자리가 사라졌으면 알림을 띄우고 새 탭에 남긴다.
# 속도: 본문 pane의 크기 변경(=에이전트 화면 다시 그리기)을 최소로 한다. 새 탭은 layout.apply 한 번으로
# 여백 2개(셸 없이 sleep)까지 보이지 않게 먼저 완성하고, 본문은 왼쪽 여백 옆으로 한 번 옮겨 중앙에 바로 앉힌다
# (적용 2회·해제 2회. 여백을 하나씩 나누던 방식은 적용 5회·해제 4회 — 2026-11-10 실측 적용 0.71→0.47초, 해제 0.99→0.13초).
# 탭 사이 pane 맞바꾸기(swap)는 herdr가 거부한다(reason cross_tab) — 그래서 move 로 간다.
# 상태: ~/.config/herdr/state/center-zoom[/<세션>]/<탭id>.json  (':'→'_')  — 세션별로 나눠 테스트 세션과 섞이지 않게.
#   {"main":pane,"pads":[...],"origin":{"tab_id":원래탭,"placeholder":자리표시 pane} | null}
# --pin (prefix+alt+z): 새 탭으로 빼서 정렬한 pane을 그 탭에 고정 — origin을 지우고 자리표시 pane을 닫는다.
#       이후 prefix+z 해제는 여백만 닫고 pane은 그 탭에 남는다. 원래 탭으로 데려가려면 거기서 prefix+m.
set -u
. "$(dirname "$0")/lib.sh"
STATE_DIR="$HOME/.config/herdr/state/center-zoom${HERDR_SESSION:+/$HERDR_SESSION}"; mkdir -p "$STATE_DIR"
TARGET="${CENTER_ZOOM_COLS:-140}"; MIN_PAD="${CENTER_ZOOM_MIN_PAD:-8}"
MODE="${1:-}"   # 아래 set -- 가 위치 인자를 덮어쓰므로 먼저 담아 둔다
P="${HERDR_ACTIVE_PANE_ID:-}"
[ -n "$P" ] || { notify "가운데 정렬" "대상 pane 없음"; exit 1; }
info=$("$HERDR_BIN" pane get "$P") || exit 1
set -- $(jget "$info" 'd["result"]["pane"]["tab_id"] + " " + d["result"]["pane"]["workspace_id"]') || exit 1
T=$1; WS=$2
state_file() { printf '%s/%s.json' "$STATE_DIR" "$(printf '%s' "$1" | tr ':' '_')"; }
sf=$(state_file "$T")
# fail [상세]  — 정렬 도중 실패. 상세는 선택(생략하면 제목만). W/N 판독보다 먼저 정의해야
# 그 자리에서도 쓸 수 있다(sh는 정의 이전 호출이 command not found로 새어 나간다).
fail() { notify "가운데 정렬 실패 (한 번 더 눌러 되돌리기)" "${1:-}"; exit 1; }

# pane_tab <pane_id> — 살아 있으면 tab_id를 찍고 0, 없으면 아무것도 안 찍고 1.
pane_tab() {
  _i=$("$HERDR_BIN" pane get "$1" 2>/dev/null) || return 1
  jget "$_i" 'd["result"]["pane"]["tab_id"]' 2>/dev/null
}
# st_get <state-json> <python식> — 상태 JSON에서 값 하나. 실패하면 빈 문자열.
st_get() { jget "$1" "$2" 2>/dev/null; }
# close_placeholder <state-json> — origin의 자리표시 pane이 살아 있으면 닫는다(없으면 조용히 통과).
close_placeholder() {
  _ph=$(st_get "$1" '(d.get("origin") or {}).get("placeholder") or ""')
  [ -n "$_ph" ] && "$HERDR_BIN" pane get "$_ph" >/dev/null 2>&1 && "$HERDR_BIN" pane close "$_ph" >/dev/null 2>&1
  return 0
}
# close_pads <state-json> <탭id> — 그 탭에 아직 있는 여백 pane만 닫는다(id 재사용 시 남의 pane을 닫지 않도록).
close_pads() {
  for _pad in $(st_get "$1" '" ".join(d["pads"])'); do
    [ "$(pane_tab "$_pad" 2>/dev/null)" = "$2" ] || continue
    "$HERDR_BIN" pane close "$_pad" >/dev/null 2>&1
  done
}

# release <state-json> <state-file> — main을 원래 자리로 되돌리고 여백을 닫는다. main은 살아 있어야 한다.
# 순서가 속도다: 먼저 main을 옮기고(크기 변경 1) 자리표시를 닫은 뒤(2), 이제 안 보이는 정렬 탭의 여백을 치운다.
# 여백을 먼저 닫으면 main이 그때마다 넓어지며 다시 그린다.
release() {
  _st=$1; _sf=$2
  _main=$(st_get "$_st" 'd["main"]'); _ztab=$(pane_tab "$_main") || return 1
  rm -f "$_sf"
  if [ "$(st_get "$_st" 'd.get("origin") is not None')" = "True" ]; then
    _ph=$(st_get "$_st" '(d.get("origin") or {}).get("placeholder") or ""')
    if [ -z "$_ph" ]; then
      # 자리표시 없는 origin = 2026-11-10 이전 스크립트가 남긴 기록(이웃 pane 방식). 자동 복귀하지 않는다.
      notify "옛 기록이라 자동 복귀 못 함 · 이 탭에 남김" "원래 탭에서 prefix+m 으로 가져가기"
    elif _ptab=$(pane_tab "$_ph"); then
      # 자리표시 옆에 붙인 뒤 자리표시를 닫으면 main이 그 칸을 그대로 물려받는다. 방향·비율은 결과에 영향 없음.
      "$HERDR_BIN" pane move "$_main" --tab "$_ptab" --split right --target-pane "$_ph" --ratio 0.5 --focus >/dev/null \
        || { notify "복귀 실패 · 이 탭에 남김" "pane move 오류"; close_pads "$_st" "$_ztab"; return 1; }
      "$HERDR_BIN" pane close "$_ph" >/dev/null 2>&1
    else
      notify "원래 자리 없음 · 이 탭에 남김" "되돌릴 ↩ pane 이 닫혀 있음"
    fi
  fi
  close_pads "$_st" "$_ztab"   # main이 떠났으면 탭이 비어 herdr가 닫는다
  return 0
}

# ---------------- 고정 (--pin) ----------------
if [ "$MODE" = "--pin" ]; then
  [ -f "$sf" ] || { notify "고정할 정렬 상태 없음" "이 탭은 가운데 정렬 중이 아님"; exit 1; }
  st=$(cat "$sf")
  main=$(st_get "$st" 'd["main"]')
  [ -n "$main" ] && [ "$(pane_tab "$main" 2>/dev/null)" = "$T" ] || { notify "고정할 정렬 상태 없음" "상태 파일이 낡음"; exit 1; }
  if [ "$(st_get "$st" 'd["origin"] is None')" = "True" ]; then
    notify "이미 이 탭에 고정됨" "prefix+z 는 여백만 닫음"; exit 0
  fi
  printf '%s' "$st" | python3 -c 'import sys,json; d=json.load(sys.stdin); d["origin"]=None; print(json.dumps(d))' > "$sf.tmp" && mv "$sf.tmp" "$sf" || { notify "고정 실패" "상태 파일 쓰기 실패"; exit 1; }
  close_placeholder "$st"
  notify "이 탭에 고정됨" "prefix+z 는 여백만 닫고 pane 은 여기 남음 · 원래 자리의 ↩ 는 닫음"
  exit 0
fi

# ---------------- 자리표시 pane 에서 누름 → 그 pane 이 가리키는 main 을 되돌린다 ----------------
for f in $(grep -l "\"placeholder\": *\"$P\"" "$STATE_DIR"/*.json 2>/dev/null); do
  st=$(cat "$f")
  [ "$(st_get "$st" '(d.get("origin") or {}).get("placeholder") or ""')" = "$P" ] || continue
  main=$(st_get "$st" 'd["main"]')
  if [ -n "$main" ] && "$HERDR_BIN" pane get "$main" >/dev/null 2>&1; then
    release "$st" "$f"; exit $?
  fi
  # main 이 이미 죽었다 — 되돌릴 것이 없으니 빈 자리만 치운다.
  rm -f "$f"
  "$HERDR_BIN" pane close "$P" >/dev/null 2>&1
  notify "되돌릴 pane 없음 · 빈 자리 닫음"
  exit 0
done

# ---------------- 해제 (정렬된 탭 안에서 누름) ----------------
if [ -f "$sf" ]; then
  st=$(cat "$sf")
  main=$(st_get "$st" 'd["main"]')
  # 낡은 상태 파일 방어: 탭·워크스페이스가 정렬된 채로 닫히면 파일만 남는다.
  # main이 살아 있고 지금 탭에 속할 때만 해제로 간다(id 재사용 시 남의 pane을 닫지 않도록).
  if [ -n "$main" ] && [ "$(pane_tab "$main" 2>/dev/null)" = "$T" ]; then
    release "$st" "$sf"; exit $?
  fi
  # 낡거나 깨진 상태 파일 — 자리표시가 남아 있으면 치우고, 적용으로 흘려보낸다.
  close_placeholder "$st"
  rm -f "$sf"
  notify "낡은 정렬 상태 제거"
fi

# ---------------- 적용 ----------------
lay=$("$HERDR_BIN" pane layout --pane "$P") || exit 1
# 확대 여부는 area 폭·pane 수에 영향을 주지 않는다(2026-09-02 실측: zoom on/off 모두 94칸·2개).
# 그래서 폭 판정은 확대를 푸는 것보다 먼저 한다 — 그래야 아래 폴백이 진짜 토글이 된다.
read_layout() { set -- $(jget "$lay" 'str(d["result"]["layout"]["area"]["width"]) + " " + str(len(d["result"]["layout"]["panes"])) + " " + str(d["result"]["layout"]["zoomed"]) + " " + str([x for x in d["result"]["layout"]["panes"] if x["pane_id"]=="'"$P"'"][0]["rect"]["width"])') || return 1; W=$1; N=$2; Z=$3; PW=$4; }
read_layout || fail "레이아웃을 못 읽음"
# tmux는 pane 사이 세로 구분선이 칸을 먹어 2칸을 뺐지만, herdr는 rect.width 합계가
# area 폭과 정확히 일치한다(2026-09-02 실측: 26+42+26 = 94 = area). 그래서 보정하지 않는다.
pad_total=$(( W - TARGET ))
if [ "$pad_total" -lt $(( MIN_PAD * 2 )) ]; then
  "$HERDR_BIN" pane zoom "$P" --toggle >/dev/null
  notify "화면이 좁아 가운데 정렬 대신 기본 확대" "${W}칸 < ${TARGET}칸+여백"
  exit 0
fi
# 여기서부터 배치를 바꾼다 — 확대된 pane을 나누면 안 되므로 이제 푼다.
if [ "$Z" = "True" ]; then
  "$HERDR_BIN" pane zoom "$P" --off >/dev/null
  lay=$("$HERDR_BIN" pane layout --pane "$P") || exit 1
  read_layout || fail "레이아웃을 못 읽음(확대 해제 후)"
  # 실측상 W는 안 바뀌지만, 바뀌었다면 left/right가 옛 W로 계산되면 안 된다.
  pad_total=$(( W - TARGET ))
fi
left=$(( (pad_total + 1) / 2 )); right=$(( pad_total - left ))
# 여백 비율: 바깥 split 에서 (왼쪽 여백+본문) 몫, 안쪽 split 에서 왼쪽 여백 몫.
r_outer=$(python3 -c "print(($W - $right) / $W)") || fail
r_inner=$(python3 -c "print($left / ($W - $right))") || fail

# 레이아웃을 건드리다 실패하면 여백만 남고 상태 파일이 없어 다음 입력이 여백을 더 쌓는다.
# 그래서 상태 파일을 복구 기록으로 쓴다 — 배치를 바꾸기 전에 먼저 쓰고, 단계마다 갱신한다.
write_state() { printf '{"main":"%s","pads":[%s],"origin":%s}\n' "$P" "$1" "$origin" > "$sf"; }

if [ "$N" -gt 1 ]; then
  # ① 여백 2개짜리 새 탭을 보이지 않게 먼저 완성한다(layout.apply 1회, 여백은 셸 없이 sleep).
  resp=$(herdr_api layout.apply "{\"workspace_id\":\"$WS\",\"focus\":false,\"root\":{\"type\":\"split\",\"direction\":\"right\",\"ratio\":$r_outer,\"first\":{\"type\":\"pane\",\"label\":\"·\",\"command\":[\"sleep\",\"2147483647\"]},\"second\":{\"type\":\"pane\",\"label\":\"·\",\"command\":[\"sleep\",\"2147483647\"]}}}") \
    || { notify "가운데 정렬 실패" "새 탭 생성 실패"; exit 1; }
  ids=$(jget "$resp" 'd["result"]["layout"]["tab_id"] + " " + d["result"]["layout"]["root"]["first"]["pane_id"] + " " + d["result"]["layout"]["root"]["second"]["pane_id"]' 2>/dev/null)
  set -- ${ids:-}
  [ $# -eq 3 ] || { notify "가운데 정렬 실패" "새 탭 응답을 못 읽음"; exit 1; }
  T1=$1; L=$2; R=$3; origin_tab=$T
  sf=$(state_file "$T1"); origin=null; write_state "\"$L\",\"$R\""
  # ② 자리표시 pane Q를 P의 칸 안에 만든다. P가 떠나면 Q가 P의 칸을 그대로 물려받는다.
  #    옮긴 뒤 에이전트가 새 폭으로 다시 그리기까지 몇 초가 걸리므로, 옮기기 전에 폭을 미리 맞춘다:
  #    칸이 TARGET 이상이면 가로로 나눠 P를 정확히 TARGET 칸으로(비율은 herdr가 0.9에서 자름 — 그 안이면 정확,
  #    2026-11-10 실측 48→40), 더 좁으면 세로로 나눠(P 90%) 폭은 그대로 두고 높이만 조금 내준다.
  if [ "$PW" -ge "$TARGET" ]; then q_dir=right; q_ratio=$(python3 -c "print($TARGET / $PW)"); else q_dir=down; q_ratio=0.9; fi
  Q=$(jget "$("$HERDR_BIN" pane split "$P" --direction "$q_dir" --ratio "$q_ratio" --no-focus)" 'd["result"]["pane"]["pane_id"]') \
    || { close_pads "$(cat "$sf")" "$T1"; rm -f "$sf"; notify "가운데 정렬 실패" "자리표시 pane 생성 실패"; exit 1; }
  origin=$(printf '{"tab_id":"%s","placeholder":"%s"}' "$origin_tab" "$Q"); write_state "\"$L\",\"$R\""
  # ③ P를 왼쪽 여백 옆으로 옮기면 {L,P},R 꼴이 되어 중앙 TARGET 칸에 한 번에 앉는다(--ratio 는 대상 L의 몫).
  mv=$("$HERDR_BIN" pane move "$P" --tab "$T1" --split right --target-pane "$L" --ratio "$r_inner" --focus) \
    || { "$HERDR_BIN" pane close "$Q" >/dev/null 2>&1; close_pads "$(cat "$sf")" "$T1"; rm -f "$sf"; notify "가운데 정렬 실패" "새 탭 이동 실패"; exit 1; }
  # ④ herdr 0.9.5 버그 우회(#5000): pane move 뒤 PTY 크기가 옛 값에 머문다 → lib.sh resync_sizes (고쳐지면 제거)
  resync_sizes "$P"
  # 자리표시의 라벨은 "↩ <P의 이름>" — 무엇이 나가 있는지 원래 탭에서 보이게. 이름은 move 응답에 실려 온다.
  label=$(jget "$mv" 'd["result"]["move_result"]["pane"].get("label") or ""' 2>/dev/null)
  "$HERDR_BIN" pane rename "$Q" "↩ ${label:-pane}" >/dev/null 2>&1
  "$HERDR_BIN" pane run "$Q" "clear; exec sleep 2147483647" >/dev/null 2>&1
  exit 0
fi

# 단일 pane 탭: 제자리에서 여백을 만든다(새 탭 없음, origin 없음).
origin=null; write_state ""
# 오른쪽 여백 R: P가 (W-right)/W 몫
R=$(jget "$("$HERDR_BIN" pane split "$P" --direction right --ratio "$r_outer" --no-focus)" 'd["result"]["pane"]["pane_id"]') || fail
write_state "\"$R\""
# 왼쪽 여백 L: P를 다시 나눠 새 pane을 만든 뒤 P와 자리를 바꾼다
L=$(jget "$("$HERDR_BIN" pane split "$P" --direction right --ratio "$r_inner" --no-focus)" 'd["result"]["pane"]["pane_id"]') || fail
write_state "\"$R\",\"$L\""
"$HERDR_BIN" pane swap --source-pane "$P" --target-pane "$L" >/dev/null || fail
for pad in "$L" "$R"; do
  "$HERDR_BIN" pane rename "$pad" "·" >/dev/null 2>&1
  "$HERDR_BIN" pane run "$pad" "clear; exec sleep 2147483647" >/dev/null 2>&1
done
exit 0
