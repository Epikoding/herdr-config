#!/bin/sh
# 현재 pane 의 분할 방향 뒤집기 (위아래 ↔ 좌우). 키는 이제 place-pane.sh(prefix+shift+m) 목록의 첫 줄이 맡고, 이 파일은 그 뒤집기 자리로 위임하는 껍질이다.
# herdr 에는 분할 방향을 바꾸는 명령이 없고 같은 탭 안 `pane move` 는 no-op 이라(2026-09-18 실측),
# 새 탭으로 뺐다가 원래 이웃 옆에 반대 방향으로 다시 붙인다. 비율·앞뒤 순서는 유지, 커서는 현재 pane 에 남는다.
# 이웃 찾기는 center-zoom.sh 와 같은 layout.export 판독(부모 split 의 반대편 첫 leaf).
# 서브커맨드(테스트용): --origin <pane_id> → 부모 split 정보 JSON 또는 null
set -u
. "$(dirname "$0")/lib.sh"

origin_of() {  # origin_of <pane_id> → {"tab_id","sibling","direction","ratio","main_first"} 또는 null
  _exp=$(herdr_api layout.export "{\"pane_id\":\"$1\"}") || return 1
  printf '%s' "$_exp" | python3 -c '
import sys, json
P = sys.argv[1]
lay = json.load(sys.stdin)["result"]["layout"]
def leaf(n):
    while n["type"] == "split": n = n["first"]
    return n.get("pane_id")
def find(n):
    if n["type"] != "split": return None
    for side, other in (("first", "second"), ("second", "first")):
        c = n[side]
        if c["type"] == "pane" and c.get("pane_id") == P:
            return {"tab_id": lay["tab_id"], "sibling": leaf(n[other]), "direction": n["direction"],
                    "ratio": n["ratio"], "main_first": side == "first"}
    return find(n["first"]) or find(n["second"])
r = find(lay["root"]); print(json.dumps(r) if r else "null")
' "$1"
}

if [ "${1:-}" = "--origin" ]; then origin_of "$2"; exit; fi

P="${HERDR_ACTIVE_PANE_ID:-}"
[ -n "$P" ] || { notify "분할 뒤집기" "대상 pane 없음"; exit 1; }
# 실제 이동은 place-pane.sh 의 "뒤집기" 자리와 같다 — 한 곳에서만 구현한다(2026-09-18).
exec "$(dirname "$0")/place-pane.sh" --apply-flip "$P"
