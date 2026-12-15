#!/bin/bash
# prefix+w — 미리보기 워크스페이스 선택창 (내장 picker는 prefix+s 에 그대로 둔다).
# 왼쪽: 번호·상태 점·이름·pane 수. 오른쪽: 커서 워크스페이스의 폴더·브랜치·탭/pane 수·에이전트별 상태와 제목.
# 조작: 글자=이름 검색, 1-9=그 번호로 즉시 이동, Enter=커서 항목으로 이동, Esc=아무 일 없이 닫힘. 커서는 현재 워크스페이스에서 시작.
# 데이터: 열릴 때 `herdr api snapshot` 한 번 → 임시 파일. 미리보기는 그 파일만 읽는다(커서 이동마다 API 안 부름).
# 서브커맨드(테스트·fzf 내부용): --list <snap> / --preview <ws_id> <snap> / --select <ws_id>
# 팝업 PATH는 /usr/bin:/bin 뿐이다 → fzf는 절대경로(FZF_BIN 으로 덮어쓰기 가능).
set -u
. "$(dirname "$0")/lib.sh"
FZF="${FZF_BIN:-/opt/homebrew/bin/fzf}"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"

# 워크스페이스 목록 → "ws_id<TAB>번호<TAB>표시줄(ANSI)"  /  미리보기 → 여러 줄(ANSI)
PY='
import json, os, subprocess, sys
mode, path = sys.argv[1], sys.argv[2]
snap = json.load(open(path))["result"]["snapshot"]
C = {"working": "\033[33m", "idle": "\033[32m", "done": "\033[34m", "blocked": "\033[31m"}
R, DIM, BOLD, BLUE = "\033[0m", "\033[2m", "\033[1m", "\033[34m"
KO = {"working": "작업 중", "idle": "대기", "done": "완료", "blocked": "확인 필요"}
def dot(st):
    return (C.get(st, DIM) + ("●" if st in C else "○") + R)
def status_ko(st):
    return C.get(st, DIM) + KO.get(st, st or "없음") + R
if mode == "list":
    focused = snap.get("focused_workspace_id")
    for w in sorted(snap["workspaces"], key=lambda w: w["number"]):
        cur = w["workspace_id"] == focused
        name = w["label"]
        line = "%s%2d %s %s%-22s%s %s%d pane%s" % (
            DIM if cur else "", w["number"], dot(w.get("agent_status")),
            "" if cur else BOLD, name[:22], R, DIM, w["pane_count"], R)
        if cur: line += DIM + "  ◀ 여기" + R
        print("%s\t%d\t%s" % (w["workspace_id"], w["number"], line))
elif mode == "preview":
    wid = sys.argv[3]
    ws = next((w for w in snap["workspaces"] if w["workspace_id"] == wid), None)
    if ws is None:
        print("(워크스페이스 없음: %s)" % wid); sys.exit(0)
    panes = [p for p in snap["panes"] if p["workspace_id"] == wid]
    tabs = [t for t in snap["tabs"] if t["workspace_id"] == wid]
    active = [p for p in panes if p["tab_id"] == ws.get("active_tab_id")]
    cwd = ""
    for p in [p for p in active if p.get("focused")] + active + panes:
        cwd = p.get("foreground_cwd") or p.get("cwd") or ""
        if cwd: break
    branch = ""
    if cwd and os.path.isdir(cwd):
        try:
            branch = subprocess.run(["/usr/bin/git", "-C", cwd, "rev-parse", "--abbrev-ref", "HEAD"],
                                    capture_output=True, text=True, timeout=1).stdout.strip()
        except Exception:
            branch = ""
    home = os.path.expanduser("~")
    shown = ("~" + cwd[len(home):]) if cwd.startswith(home) else cwd
    print(BOLD + BLUE + ws["label"] + R + "  " + DIM + shown + R)
    meta = []
    if branch: meta.append("branch " + BOLD + branch + R)
    meta.append("탭 %d" % len(tabs)); meta.append("pane %d" % len(panes))
    print(DIM + " · ".join(meta) + R)
    print()
    agents = [p for p in panes if p.get("agent")]
    shells = [p for p in panes if not p.get("agent")]
    if not agents:
        print(DIM + "에이전트 없음" + R)
    for p in agents:
        st = p.get("agent_status")
        title = p.get("terminal_title_stripped") or p.get("terminal_title") or p.get("label") or ""
        print("%s %s  %s" % (dot(st), status_ko(st), title[:60]))
        print("   " + DIM + p.get("agent", "") + "  " + p.get("pane_id", "") + R)
    for p in shells:
        title = p.get("label") or p.get("terminal_title_stripped") or p.get("terminal_title") or "shell"
        print(DIM + "$ " + title[:60] + "  " + p.get("pane_id", "") + R)
'

fetch_snapshot() {  # → 임시 파일 경로. 실패면 1
  _f=$(mktemp -t herdr-wp) || return 1
  if "$HERDR_BIN" api snapshot > "$_f" 2>/dev/null && python3 -c 'import json,sys; json.load(open(sys.argv[1]))["result"]["snapshot"]["workspaces"]' "$_f" 2>/dev/null; then
    printf '%s\n' "$_f"; return 0
  fi
  rm -f "$_f"; return 1
}

case "${1:-}" in
  --list)    python3 -c "$PY" list "$2"; exit ;;
  --preview) python3 -c "$PY" preview "$3" "$2"; exit ;;
  --select)
    wid=${2:-}; [ -n "$wid" ] || exit 0
    "$HERDR_BIN" workspace focus "$wid" >/dev/null 2>&1 || { printf ' 이동 실패: %s\n' "$wid" >&2; exit 1; }
    exit 0 ;;
esac

SNAP=$(fetch_snapshot) || { printf ' herdr 스냅샷을 못 읽었습니다.\n'; IFS= read -r -p ' Enter로 닫기...' _; exit 1; }
trap 'rm -f "$SNAP"' EXIT
LIST=$("$SELF" --list "$SNAP")
# 커서는 현재 워크스페이스 행에서 시작한다(목록은 번호순, 위에서부터 1). start 이벤트는 목록이 비어 있을 때 떠서 pos()가 안 먹는다 → load 이벤트에 건다.
FOCUSED=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["result"]["snapshot"].get("focused_workspace_id") or "")' "$SNAP")
START_POS=$(printf '%s\n' "$LIST" | awk -F'\t' -v id="$FOCUSED" '$1==id {print NR; exit}'); START_POS=${START_POS:-1}

# 숫자 키 즉시 이동: 검색어가 한 자리 숫자로 바뀌는 순간 그 번호의 ws_id 를 출력하며 fzf 를 끝낸다(become).
# fzf 는 맨 문자 키를 bind 못 하므로 change 이벤트 + transform 으로 검색어를 본다.
DIGIT_CASE=$(printf '%s\n' "$LIST" | awk -F'\t' '$2>=1 && $2<=9 {printf "%s) printf \"become(printf %%s %s)\";; ", $2, $1}')
sel=$(printf '%s\n' "$LIST" | "$FZF" \
  --ansi --no-sort --delimiter=$'\t' --with-nth=3.. --nth=3 \
  --layout=reverse --info=hidden --no-multi --cycle \
  --border=rounded --border-label=' 워크스페이스 ' --border-label-pos=2 \
  --prompt='> ' --pointer='▶' \
  --header='Enter 이동 · 1-9 즉시 · Esc 닫기' --header-first \
  --preview="\"$SELF\" --preview {1} \"$SNAP\"" \
  --preview-window='right,58%,border-left,wrap' --preview-label=' 미리보기 ' \
  --color='bg+:#3b5bb5,fg+:#ffffff,hl:#f9e2af,hl+:#f9e2af,pointer:#f9e2af,header:#6c7086,border:#585b70,label:#89b4fa,prompt:#89b4fa' \
  --bind "load:pos($START_POS)" \
  --bind "change:transform:case {q} in $DIGIT_CASE *) ;; esac" \
  --bind 'esc:abort,ctrl-c:abort')
[ -n "$sel" ] || exit 0
wid=${sel%%$'\t'*}
"$SELF" --select "$wid"
