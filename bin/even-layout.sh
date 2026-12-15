#!/bin/sh
# prefix+e — 현재 탭의 모든 split 비율을 잎(pane) 수 비례로 (tmux select-layout -E 대응)
set -u
. "$(dirname "$0")/lib.sh"
P="${HERDR_ACTIVE_PANE_ID:-}"
[ -n "$P" ] || { notify "균등 정렬" "대상 pane 없음"; exit 1; }
exp=$(herdr_api layout.export "{\"pane_id\":\"$P\"}") || { notify "균등 정렬 실패" "layout.export"; exit 1; }
# python 종료코드를 따로 판정한다 — 파이프로 바로 흘리면 파싱 실패가 exit 0으로 가려진다.
params_list=$(printf '%s' "$exp" | python3 -c '
import sys, json
P = sys.argv[1]
root = json.load(sys.stdin)["result"]["layout"]["root"]
def leaves(n): return 1 if n["type"] == "pane" else leaves(n["first"]) + leaves(n["second"])
def walk(n, path):
    if n["type"] != "split": return
    a, b = leaves(n["first"]), leaves(n["second"])
    print(json.dumps({"pane_id": P, "path": path, "ratio": a / (a + b)}))
    walk(n["first"], path + [False]); walk(n["second"], path + [True])
walk(root, [])
' "$P") || { notify "균등 정렬 실패" "layout 해석"; exit 1; }
printf '%s\n' "$params_list" | while IFS= read -r params; do
  [ -n "$params" ] || continue          # split 없는 단일 pane 탭 → 조용히 통과
  herdr_api layout.set_split_ratio "$params" >/dev/null || { notify "균등 정렬 실패" "set_split_ratio"; exit 1; }
done
exit $?
