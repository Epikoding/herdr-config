#!/bin/sh
# prefix+y — 활성 pane 의 herdr 좌표("herdr 대상: w1:p2D")를 사용자 PC 클립보드에 복사한다.
#
# 왜 pbcopy 가 아니라 OSC 52 인가: herdr 서버를 SSH 셸에서 띄우면 서버(와 그 pane 들)의 pbcopy 는
# 접속한 PC 의 클립보드에 닿지 않는다(SSH 세션은 별도 pasteboard). tmux 가 됐던 이유는 OSC 52 였다.
# 그래서 활성 pane 의 tty 에 OSC 52 를 써서 herdr → 클라이언트 → (SSH) → 바깥 터미널로 전달한다.
# herdr 는 pane 의 OSC 52 를 호스트 터미널로 넘긴다(2026-09-02 실증). pbcopy 는 로컬 접속용 보조.
#
# 사용: copy-pane-id.sh            — 대상은 $HERDR_ACTIVE_PANE_ID (herdr 가 주입)
#       COPY_TARGET_TTY=<파일> …    — 테스트용: tty 대신 이 경로에 OSC 52 를 쓴다
# stdout 으로 복사한 문자열을 출력한다(테스트·에이전트용).
set -u
. "$(dirname "$0")/lib.sh"
P="${HERDR_ACTIVE_PANE_ID:-${HERDR_PANE_ID:-}}"
[ -n "$P" ] || { notify "pane 좌표 복사" "대상 pane 없음"; exit 1; }
text="herdr 대상: $P"

tty="${COPY_TARGET_TTY:-}"
if [ -z "$tty" ]; then
  info=$("$HERDR_BIN" pane process-info --pane "$P" 2>/dev/null) || { notify "pane 좌표 복사 실패" "process-info"; exit 1; }
  spid=$(jget "$info" 'd["result"]["process_info"]["shell_pid"]') || exit 1
  t=$(ps -o tty= -p "$spid" 2>/dev/null | tr -d ' ')
  [ -n "$t" ] && [ "$t" != "??" ] || { notify "pane 좌표 복사 실패" "tty 없음 (shell_pid $spid)"; exit 1; }
  tty="/dev/$t"
fi

b64=$(printf '%s' "$text" | base64 | tr -d '\n')
printf '\033]52;c;%s\a' "$b64" > "$tty" || { notify "pane 좌표 복사 실패" "tty 쓰기: $tty"; exit 1; }
printf '%s' "$text" | pbcopy 2>/dev/null                    # 로컬(맥미니 직접) 접속일 때의 보조 경로
notify "복사됨" "$text"
printf '%s\n' "$text"
exit 0
