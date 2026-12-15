#!/bin/sh
# copy-pane-id.sh — OSC 52 바이트·문자열·실제 pane tty 해석을 검증한다 (migtest 세션).
. "$HOME/.config/herdr/tests/harness.sh"
S="$HOME/.config/herdr/bin/copy-pane-id.sh"
tmp=$(mktemp)

# 1) 대상 pane 없음 → exit 1
HERDR_ACTIVE_PANE_ID= HERDR_PANE_ID= sh "$S" >/dev/null 2>&1; assert_eq "$?" 1 "pane 없으면 exit 1"

# 2) 파일 대상: OSC 52 정확한 바이트 + stdout 문자열
out=$(HERDR_ACTIVE_PANE_ID=w7:p3 COPY_TARGET_TTY="$tmp" sh "$S"); assert_eq "$?" 0 "파일 대상 exit 0"
assert_eq "$out" "herdr 대상: w7:p3" "stdout 문자열"
exp=$(printf '\033]52;c;%s\a' "$(printf 'herdr 대상: w7:p3' | base64 | tr -d '\n')" | od -An -c | tr -d ' \n')
got=$(od -An -c < "$tmp" | tr -d ' \n')
assert_eq "$got" "$exp" "OSC 52 바이트 일치"
dec=$(sed -e 's/^.*]52;c;//' -e 's/\x07$//' "$tmp" | tr -d '\007' | base64 -d)
assert_eq "$dec" "herdr 대상: w7:p3" "base64 복호 = 원문"

# 3) 실제 pane: shell_pid → tty 가 잡히고 그 tty 에 써진다 (migtest 에 임시 workspace)
p=$(mk_ws copy); ws=$(ws_of "$p")
spid=$(jget "$("$HERDR_BIN" pane process-info --pane "$p")" 'd["result"]["process_info"]["shell_pid"]')
t=$(ps -o tty= -p "$spid" | tr -d ' '); [ -n "$t" ] && [ "$t" != "??" ]; assert_eq "$?" 0 "pane shell tty 존재 ($t)"
out=$(HERDR_ACTIVE_PANE_ID="$p" sh "$S"); assert_eq "$?" 0 "실제 pane tty 로 exit 0"
assert_eq "$out" "herdr 대상: $p" "실제 pane 문자열"
teardown "$ws"; rm -f "$tmp"; echo "ALL OK"
