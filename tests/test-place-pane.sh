#!/bin/sh
# prefix+shift+m place-pane.sh 테스트 — migtest 세션 전용. 핵심: 목록의 모든 줄에서 예측 나무 == 실제 결과, pane 보존.
. "$HOME/.config/herdr/tests/harness.sh"
S="$HOME/.config/herdr/bin/place-pane.sh"
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
shape_now() { _e=$(mktemp -t pp-shape); "$S" --export "$1" > "$_e"; "$S" --shape "$_e"; rm -f "$_e"; }
tree_shape() { python3 -c '
import sys,json
def shape(n): return n["pane_id"] if n["type"]=="pane" else [n["direction"], shape(n["first"]), shape(n["second"])]
print(json.dumps(shape(json.load(sys.stdin))))'; }
focused() { "$HERDR_BIN" pane layout --pane "$1" | python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["layout"]["focused_pane_id"])'; }
tabs() { "$HERDR_BIN" tab list --workspace "$1" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)["result"]["tabs"]))'; }
terms() { "$HERDR_BIN" pane list --workspace "$1" | python3 -c 'import sys,json; print(sorted((p["pane_id"],p["terminal_id"]) for p in json.load(sys.stdin)["result"]["panes"]))'; }
labels_of() { "$S" --list "$1" "$2" "$3" | strip | grep -v '★' | cut -f2; }

p=$(mk_ws ppA); ws=$(ws_of "$p"); trap 'teardown "$ws"' EXIT
e=$(mktemp -t pp-e); c=$(mktemp -t pp-c)
# A) 단일 pane → 목록 없음
"$S" --export "$p" > "$e"
assert_eq "$("$S" --list "$e" "$p" "$c" | wc -l | tr -d ' ')" 0 "single: 목록 없음"

# B) 2 pane(p | q): 프리셋(나란히=지금이라 제외, 쌓기, 왼쪽 크게, 위 크게) + 전체(down 1개, 프리셋과 겹치면 제외)
q=$(jget "$("$HERDR_BIN" pane split "$p" --direction right --no-focus)" 'd["result"]["pane"]["pane_id"]')
"$HERDR_BIN" pane rename "$q" "큐" >/dev/null
"$S" --export "$p" > "$e"; list=$("$S" --list "$e" "$p" "$c" | strip)
printf '%s\n' "$list" | grep -q '가로로 나란히'; assert_eq "$?" 0 "2pane: 프리셋은 지금 배치와 같아도 실림(균등 복원용)"
assert_eq "$(printf '%s\n' "$list" | grep -c '^[0-9]')" 4 "2pane: 프리셋 4 + 전체 0(쌓기와 겹침) = 4줄"
printf '%s\n' "$list" | grep -q '세로로 쌓기'; assert_eq "$?" 0 "2pane: 세로로 쌓기"
printf '%s\n' "$list" | grep -q '왼쪽 크게 (★'; assert_eq "$?" 0 "2pane: 왼쪽 크게"
printf '%s\n' "$list" | grep -q '위 크게 (★'; assert_eq "$?" 0 "2pane: 위 크게"
pv=$("$S" --preview "$c" "$p" 0)
assert_eq "$(printf '%s\n' "$pv" | wc -l | tr -d ' ')" 12 "preview: 12줄"
printf '%s\n' "$pv" | grep -q '★'; assert_eq "$?" 0 "preview: ★"
printf '%s\n' "$pv" | grep -q '큐'; assert_eq "$?" 0 "preview: 이웃 이름"

# C) 3 pane, 4 pane: 목록의 모든 줄 적용 → 예측 == 실제, 터미널 보존, 탭 1, 커서 p
r=$(jget "$("$HERDR_BIN" pane split "$q" --direction down --no-focus)" 'd["result"]["pane"]["pane_id"]')
"$HERDR_BIN" pane rename "$r" "알" >/dev/null
run_all() {  # run_all <표시이름> <최소 줄 수>
  t0=$(terms "$ws"); "$S" --export "$p" > "$e"; "$S" --list "$e" "$p" "$c" > /dev/null
  total=$(python3 -c 'import sys,json; print(len(json.load(open(sys.argv[1]))))' "$c")
  [ "$total" -ge "$2" ] && echo "ok   $1: 후보 $total 개 (≥$2)" || { echo "FAIL $1: 후보 $total 개"; exit 1; }
  i=0; fails=0
  while [ $i -lt "$total" ]; do
    "$S" --export "$p" > "$e"; "$S" --list "$e" "$p" "$c" > /dev/null   # 매번 새로: 지금 배치가 바뀌면 후보도 바뀐다
    n=$(python3 -c 'import sys,json; print(len(json.load(open(sys.argv[1]))))' "$c"); [ $i -lt "$n" ] || break
    want=$("$S" --tree "$c" $i | tree_shape); label=$(python3 -c 'import sys,json; print(json.load(open(sys.argv[1]))[int(sys.argv[2])]["label"])' "$c" $i)
    "$S" --apply "$p" "$c" $i; rc=$?; got=$(shape_now "$p")
    if [ "$rc" != 0 ] || [ "$want" != "$got" ]; then echo "FAIL $1[$i] $label rc=$rc want=$want got=$got"; exit 1; fi
    [ "$(tabs "$ws")" = 1 ] || { echo "FAIL $1[$i] 임시 탭 남음"; exit 1; }
    [ "$(focused "$p")" = "$p" ] || { echo "FAIL $1[$i] 커서가 p 아님"; exit 1; }
    i=$((i + 1))
  done
  echo "ok   $1: $i 개 전부 예측 == 실제, 탭 1, 커서 p"
  assert_eq "$(terms "$ws")" "$t0" "$1: 터미널 ID 보존(pane 재생성 없음)"
}
run_all "3pane" 8    # 프리셋 5 + 나열 8 − 겹침(프리셋 모양 4~5, 지금 배치 1)
s=$(jget "$("$HERDR_BIN" pane split "$r" --direction right --no-focus)" 'd["result"]["pane"]["pane_id"]')
"$HERDR_BIN" pane rename "$s" "에스" >/dev/null
run_all "4pane" 38   # 프리셋 5 + 나열 40 − 겹침 5 − 지금 배치 1 = 39 (지금 배치가 프리셋 모양이면 40)

# D) 어느 pane 에서 열어도 목록이 같다(★ 줄 제외)
"$S" --export "$p" > "$e"; lp=$(labels_of "$e" "$p" "$c"); lq=$(labels_of "$e" "$q" "$c")
assert_eq "$lq" "$lp" "uniform: p 와 q 에서 연 목록 동일"
# E) 큰 pane 비율: 왼쪽 크게 적용 → 첫 split 비율 0.6
"$S" --export "$p" > "$e"; "$S" --list "$e" "$p" "$c" > /dev/null
bi=$(python3 -c 'import sys,json; print(next(i for i,c in enumerate(json.load(open(sys.argv[1]))) if c["label"].startswith("왼쪽 크게")))' "$c")
"$S" --apply "$p" "$c" "$bi"; assert_eq "$?" 0 "big: 적용 exit 0"
pty_check "big: p pty" "$p"   # herdr #5000 우회 검증
assert_eq "$("$HERDR_BIN" pane layout --pane "$p" | python3 -c 'import sys,json; l=json.load(sys.stdin)["result"]["layout"]; print(max(s["ratio"] for s in l["splits"]))')" 0.6 "big: 비율 0.6"
# F) --apply-flip (flip-split.sh 경로): p 의 부모 방향만 바뀐다
before=$(shape_now "$p"); "$S" --apply-flip "$p"; assert_eq "$?" 0 "flip: exit 0"
after=$(shape_now "$p"); [ "$before" != "$after" ] && echo "ok   flip: 모양 바뀜" || { echo "FAIL flip: 모양 그대로"; exit 1; }
# G) 본 경로(가짜 fzf): Esc → 무변화, 구분선 선택 → 무변화, 정상 선택 → 예측
fake=$(mktemp -t pp-fzf); chmod +x "$fake"
cat > "$fake" <<'EOT'
#!/bin/sh
in=$(cat); [ -n "${FAKE_PICK:-}" ] || exit 130
printf '%s\n' "$in" | grep "^$FAKE_PICK	" | head -1
EOT
before=$(shape_now "$p")
HERDR_ACTIVE_PANE_ID="$p" FAKE_PICK="" FZF_BIN="$fake" "$S"; assert_eq "$?" 0 "main: Esc → exit 0"
assert_eq "$(shape_now "$p")" "$before" "main: Esc 후 불변"
HERDR_ACTIVE_PANE_ID="$p" FAKE_PICK="-" FZF_BIN="$fake" "$S"; assert_eq "$?" 0 "main: 구분선 → exit 0"
assert_eq "$(shape_now "$p")" "$before" "main: 구분선 후 불변"
"$S" --export "$p" > "$e"; "$S" --list "$e" "$p" "$c" > /dev/null; want=$("$S" --tree "$c" 1 | tree_shape)
HERDR_ACTIVE_PANE_ID="$p" FAKE_PICK="1" FZF_BIN="$fake" "$S"; assert_eq "$?" 0 "main: 선택 → exit 0"
assert_eq "$(shape_now "$p")" "$want" "main: 선택 결과 == 예측"
rm -f "$e" "$c" "$fake"
echo "ALL OK"
