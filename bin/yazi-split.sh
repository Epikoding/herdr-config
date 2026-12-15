#!/bin/sh
# prefix+tab — 현재 pane 오른쪽 50%에 yazi (tmux `bind Tab split-window -h -l 50% yazi` 대응)
set -u
. "$(dirname "$0")/lib.sh"
P="${HERDR_ACTIVE_PANE_ID:-}"; CWD="${HERDR_ACTIVE_PANE_CWD:-$HOME}"
CMD="${YAZI_SPLIT_CMD:-exec yazi}"
[ -n "$P" ] || { notify "yazi" "대상 pane 없음"; exit 1; }
r=$("$HERDR_BIN" pane split "$P" --direction right --ratio 0.5 --cwd "$CWD" --focus) || { notify "yazi" "분할 실패"; exit 1; }
new=$(jget "$r" 'd["result"]["pane"]["pane_id"]') || exit 1
"$HERDR_BIN" pane run "$new" "$CMD" >/dev/null || exit 1
exit 0
