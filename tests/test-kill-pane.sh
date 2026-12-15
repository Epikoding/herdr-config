#!/bin/sh
. "$HOME/.config/herdr/tests/harness.sh"
S="$HOME/.config/herdr/bin/kill-pane-confirm.sh"
p=$(mk_ws kp); ws=$(ws_of "$p")
q=$(jget "$("$HERDR_BIN" pane split "$p" --direction right --no-focus)" 'd["result"]["pane"]["pane_id"]')
assert_eq "$(pane_count "$ws")" 2 "2 panes"
printf 'n' | HERDR_ACTIVE_PANE_ID="$q" "$S" >/dev/null; assert_eq "$?" 0 "n → exit 0"
assert_eq "$(pane_count "$ws")" 2 "n keeps pane"
printf '\n' | HERDR_ACTIVE_PANE_ID="$q" "$S" >/dev/null; assert_eq "$(pane_count "$ws")" 2 "Enter keeps pane"
# Ctrl-C는 pty에서만 재현된다(파이프는 SIGINT를 못 만든다). 2초 안에 exit 0이어야 하고 pane은 살아 있어야 한다.
r=$(python3 - "$S" "$q" <<'PY'
import os, pty, sys, time, select, signal
pid, fd = pty.fork()
if pid == 0:
    os.execve(sys.argv[1], [sys.argv[1]], dict(os.environ, HERDR_ACTIVE_PANE_ID=sys.argv[2]))
time.sleep(0.5); os.write(fd, b'\x03')
t0 = time.time(); st = None
while time.time() - t0 < 2:
    if select.select([fd], [], [], 0.05)[0]:
        try: os.read(fd, 1024)
        except OSError: pass
    w, s = os.waitpid(pid, os.WNOHANG)
    if w: st = s; break
if st is None:
    os.kill(pid, signal.SIGKILL); os.waitpid(pid, 0); print("HANG")
else:
    print("EXIT0" if os.WIFEXITED(st) and os.WEXITSTATUS(st) == 0 else "BAD")
PY
)
assert_eq "$r" "EXIT0" "Ctrl-C → exit 0"
assert_eq "$(pane_count "$ws")" 2 "Ctrl-C keeps pane"
printf 'y' | HERDR_ACTIVE_PANE_ID="$q" "$S" >/dev/null; assert_eq "$?" 0 "y → exit 0"
assert_eq "$(pane_count "$ws")" 1 "y closes pane"
assert_eq "$(jget "$("$HERDR_BIN" pane list --workspace "$ws")" 'd["result"]["panes"][0]["pane_id"]')" "$p" "survivor is root pane"
teardown "$ws"; echo "ALL OK"
