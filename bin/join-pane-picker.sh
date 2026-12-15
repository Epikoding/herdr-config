#!/bin/bash
# prefix+m — 다른 탭의 pane을 지금 pane 옆으로 가져오기 (tmux join-pane 대응, 방향은 "당겨오기"만).
# 목록: 지금 탭을 뺀 모든 pane. 같은 워크스페이스가 위(탭 번호순), 다른 워크스페이스가 아래(워크스페이스 번호순).
#       한 줄 = [탭 이름] 또는 [워크스페이스 · 탭]  상태점 에이전트 상태  pane 라벨(또는 폴더)  (다른 ws 의 마지막 pane 이면 "⚑ space 닫힘")
#       다른 워크스페이스에서 가져오면 pane ID 가 바뀌고, 그 pane 이 거기 마지막이었으면 워크스페이스 자체가 사라진다(2026-09-08 실측).
# 조작: 글자=검색, Enter=지금 pane 오른쪽에 붙이기, ctrl-d=아래에 붙이기, Esc=아무 일 없이 닫힘.
# 이동: pane move <고른 pane> --tab <지금 탭> --split right|down --target-pane <지금 pane> --no-focus
#       지금 탭·pane 은 herdr 가 팝업에 넣어 주는 HERDR_ACTIVE_TAB_ID / HERDR_ACTIVE_PANE_ID 로 안다.
#       원래 탭에 그 pane 하나뿐이었으면 herdr 가 탭을 닫는다(move_result.closed_tab_id). 커서는 지금 pane 에 남는다.
# 데이터: 열릴 때 `herdr api snapshot` 한 번 → 임시 파일.
# 서브커맨드(테스트·fzf 내부용): --list <snap> <현재 tab_id> / --move <pane_id> right|down
# 팝업 PATH는 /usr/bin:/bin 뿐이다 → fzf는 절대경로(FZF_BIN 으로 덮어쓰기 가능).
set -u
. "$(dirname "$0")/lib.sh"
FZF="${FZF_BIN:-/opt/homebrew/bin/fzf}"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"

# 목록 → "pane_id<TAB>표시줄(ANSI)"  (현재 탭 제외. 같은 ws 먼저 → 다른 ws. 각각 ws 번호·탭 번호·pane_id 순)
PY='
import json, os, sys
path, cur_tab = sys.argv[1], sys.argv[2]
snap = json.load(open(path))["result"]["snapshot"]
C = {"working": "\033[33m", "idle": "\033[32m", "done": "\033[34m", "blocked": "\033[31m"}
R, DIM, BOLD = "\033[0m", "\033[2m", "\033[1m"
KO = {"working": "작업 중", "idle": "대기", "done": "완료", "blocked": "확인 필요"}
tabs = {t["tab_id"]: t for t in snap.get("tabs", [])}
wss = {w["workspace_id"]: w for w in snap.get("workspaces", [])}
cur = tabs.get(cur_tab)
ws = cur["workspace_id"] if cur else cur_tab.split(":")[0]
def tab_name(t):
    return (t.get("label") or "").strip() or ("탭 %s" % t.get("number", "?"))
def ws_name(w, wid):
    return (w.get("label") or "").strip() or wid
per_ws = {}
for p in snap["panes"]:
    per_ws[p["workspace_id"]] = per_ws.get(p["workspace_id"], 0) + 1
rows = []
for p in snap["panes"]:
    if p["tab_id"] == cur_tab: continue
    t = tabs.get(p["tab_id"], {"number": 0, "label": p["tab_id"]})
    w = wss.get(p["workspace_id"], {"number": 0, "label": p["workspace_id"]})
    other = p["workspace_id"] != ws
    rows.append(((1 if other else 0, w.get("number", 0), t.get("number", 0), p["pane_id"]), other, w, t, p))
for _, other, w, t, p in sorted(rows, key=lambda r: r[0]):
    st = p.get("agent_status") or ""
    agent = p.get("agent") or ""
    if agent:
        who = C.get(st, DIM) + "●" + R + " " + BOLD + "%-7s" % agent[:7] + R + " " + C.get(st, DIM) + "%-6s" % KO.get(st, st or "")[:6] + R
    else:
        who = DIM + "○ %-7s %-6s" % ("shell", "") + R
    what = p.get("label") or p.get("terminal_title_stripped") or p.get("terminal_title") or ""
    if len(what.strip()) < 2:   # 제목이 "·" 한 글자뿐인 셸은 폴더가 더 쓸모 있다
        cwd = p.get("foreground_cwd") or p.get("cwd") or ""
        home = os.path.expanduser("~")
        what = ("~" + cwd[len(home):]) if cwd.startswith(home) else cwd
    wn, tn = ws_name(w, p["workspace_id"])[:12], tab_name(t)[:12]
    where = (wn if tn == wn else "%s · %s" % (wn, tn)) if other else tab_name(t)[:14]   # 이름이 같으면 한 번만
    tail = ("  " + DIM + "⚑ space 닫힘" + R) if (other and per_ws.get(p["workspace_id"], 0) == 1) else ""
    line = "%s[%s]%s  %s  %s%s" % (DIM, where, R, who, what[:40], tail)
    print("%s\t%s" % (p["pane_id"], line))
'

fetch_snapshot() {  # → 임시 파일 경로. 실패면 1
  _f=$(mktemp -t herdr-jp) || return 1
  if "$HERDR_BIN" api snapshot > "$_f" 2>/dev/null && python3 -c 'import json,sys; json.load(open(sys.argv[1]))["result"]["snapshot"]["panes"]' "$_f" 2>/dev/null; then
    printf '%s\n' "$_f"; return 0
  fi
  rm -f "$_f"; return 1
}

case "${1:-}" in
  --list) python3 -c "$PY" "$2" "$3"; exit ;;
  --move)
    pid=${2:-}; dir=${3:-right}; [ -n "$pid" ] || exit 0
    cur_tab=${HERDR_ACTIVE_TAB_ID:-}; cur_pane=${HERDR_ACTIVE_PANE_ID:-}
    [ -n "$cur_tab" ] && [ -n "$cur_pane" ] || { printf ' 지금 탭·pane 을 알 수 없습니다 (HERDR_ACTIVE_TAB_ID / HERDR_ACTIVE_PANE_ID 없음).\n' >&2; exit 1; }
    "$HERDR_BIN" pane zoom "$cur_pane" --off >/dev/null 2>&1   # 확대 상태면 분할이 안 보인다 → 먼저 푼다(prefix+! 과 같은 처리)
    if ! out=$("$HERDR_BIN" pane move "$pid" --tab "$cur_tab" --split "$dir" --target-pane "$cur_pane" --no-focus 2>&1); then
      printf ' 가져오기 실패: %s\n' "$out" >&2; exit 1
    fi
    resync_sizes "$cur_pane"   # herdr #5000 우회: 옮겨진 pane·같은 탭 pane 의 PTY 크기 재적용 (고쳐지면 제거)
    exit 0 ;;
esac

cur_tab=${HERDR_ACTIVE_TAB_ID:-}
[ -n "$cur_tab" ] || { printf ' 지금 탭을 알 수 없습니다 (HERDR_ACTIVE_TAB_ID 없음).\n'; IFS= read -r -p ' Enter로 닫기...' _; exit 1; }
SNAP=$(fetch_snapshot) || { printf ' herdr 스냅샷을 못 읽었습니다.\n'; IFS= read -r -p ' Enter로 닫기...' _; exit 1; }
trap 'rm -f "$SNAP"' EXIT
LIST=$("$SELF" --list "$SNAP" "$cur_tab")
[ -n "$LIST" ] || { printf ' 다른 탭에 pane 이 없습니다 (다른 space 포함).\n'; IFS= read -r -p ' Enter로 닫기...' _; exit 0; }

# --expect: 출력 첫 줄이 눌린 키(Enter 면 빈 줄), 둘째 줄이 선택 행.
out=$(printf '%s\n' "$LIST" | "$FZF" \
  --ansi --no-sort --delimiter=$'\t' --with-nth=2.. --nth=2 \
  --layout=reverse --info=hidden --no-multi --cycle \
  --border=rounded --border-label=' pane 가져오기 ' --border-label-pos=2 \
  --prompt='> ' --pointer='▶' \
  --header='Enter 오른쪽에 붙이기 · ctrl-d 아래에 붙이기 · Esc 닫기' --header-first \
  --color='bg+:#3b5bb5,fg+:#ffffff,hl:#f9e2af,hl+:#f9e2af,pointer:#f9e2af,header:#6c7086,border:#585b70,label:#89b4fa,prompt:#89b4fa' \
  --expect=ctrl-d \
  --bind 'esc:abort,ctrl-c:abort')
[ -n "$out" ] || exit 0
key=$(printf '%s\n' "$out" | sed -n 1p); sel=$(printf '%s\n' "$out" | sed -n 2p)
[ -n "$sel" ] || exit 0
pid=${sel%%$'\t'*}
dir=right; [ "$key" = "ctrl-d" ] && dir=down
if ! "$SELF" --move "$pid" "$dir" 2>&1; then IFS= read -r -p ' Enter로 닫기...' _; exit 1; fi
exit 0
