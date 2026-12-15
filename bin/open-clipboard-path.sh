#!/bin/sh
# prefix+v — 클립보드(또는 인자)의 경로를 오른쪽 50% pane에 yazi로 연다. 파일이면 그 파일에 커서, 디렉토리면 그 안으로.
# 채팅 답변에서 경로를 드래그·복사한 뒤 한 키로 보는 용도(Finder + Cmd+Shift+G 대체).
# 허용 형태: 절대경로 · ~/… · file://… · `path:42` · `path:10-20` · 앞뒤 따옴표/백틱 · 여러 줄이면 첫 줄만.
# 사용: open-clipboard-path.sh [경로]   — 인자가 없으면 pbpaste. 인자는 테스트·에이전트 호출용.
set -u
. "$(dirname "$0")/lib.sh"
P="${HERDR_ACTIVE_PANE_ID:-${HERDR_PANE_ID:-}}"
[ -n "$P" ] || { notify "경로 열기" "대상 pane 없음"; exit 1; }

raw="${1:-$(pbpaste 2>/dev/null)}"
t=$(printf '%s' "$raw" | head -n1 | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/^[`"'"'"']//' -e 's/[`"'"'"']$//')
case "$t" in file://*) t=${t#file://} ;; esac
case "$t" in "~"|"~/"*) t="$HOME${t#\~}" ;; esac
[ -n "$t" ] || { notify "경로 열기" "클립보드가 비어 있음"; exit 1; }
case "$t" in /*) ;; *) t="${HERDR_ACTIVE_PANE_CWD:-$PWD}/$t" ;; esac   # 상대경로는 활성 pane cwd 기준
if [ ! -e "$t" ]; then                                                # 없으면 :줄 / :a-b 접미사를 떼고 재시도
  s=$(printf '%s' "$t" | sed -E 's/:[0-9]+(-[0-9]+)?$//')
  [ -e "$s" ] && t="$s"
fi
[ -e "$t" ] || { notify "경로 열기" "없는 경로: $t"; exit 1; }

if [ -d "$t" ]; then cwd="$t"; else cwd=$(dirname "$t"); fi
r=$("$HERDR_BIN" pane split "$P" --direction right --ratio 0.5 --cwd "$cwd" --focus) || { notify "경로 열기" "분할 실패"; exit 1; }
new=$(jget "$r" 'd["result"]["pane"]["pane_id"]') || exit 1
q=$(printf '%s' "$t" | sed "s/'/'\\\\''/g")                            # 작은따옴표 escape 후 셸 인자로
"$HERDR_BIN" pane run "$new" "exec yazi '$q'" >/dev/null || exit 1
printf '%s\n' "$new"                                                   # 새 pane id (테스트·에이전트용)
exit 0
