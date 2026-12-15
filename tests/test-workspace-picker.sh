#!/bin/sh
. "$HOME/.config/herdr/tests/harness.sh"
S="$HOME/.config/herdr/bin/workspace-picker.sh"
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
ws_focused() { "$HERDR_BIN" workspace list | python3 -c 'import sys,json; print(next(w["workspace_id"] for w in json.load(sys.stdin)["result"]["workspaces"] if w["focused"]))'; }
ws_number() { "$HERDR_BIN" workspace list | python3 -c 'import sys,json; print(next(w["number"] for w in json.load(sys.stdin)["result"]["workspaces"] if w["workspace_id"]==sys.argv[1]))' "$1"; }
p1=$(mk_ws wpA); wsA=$(ws_of "$p1")
p2=$(mk_ws wpB); wsB=$(ws_of "$p2")          # 마지막 생성 = 현재 포커스
"$HERDR_BIN" pane split "$p2" --direction right --no-focus >/dev/null
snap=$(mktemp -t wp-test); "$HERDR_BIN" api snapshot > "$snap"
# 1) --list: 두 워크스페이스 이름·번호·pane 수, 현재 위치 표시, 정렬은 번호순
list=$("$S" --list "$snap" | strip); assert_eq "$?" 0 "--list exit 0"
printf '%s\n' "$list" | grep -q "^$wsA	$(ws_number "$wsA")	.*t-wpA.*1 pane"; assert_eq "$?" 0 "list: A 행(id·번호·이름·pane 수)"
printf '%s\n' "$list" | grep -q "^$wsB	.*t-wpB.*2 pane.*◀ 여기"; assert_eq "$?" 0 "list: B 행이 현재 위치(◀ 여기)"
first=$(printf '%s\n' "$list" | head -1 | cut -f2); last=$(printf '%s\n' "$list" | tail -1 | cut -f2)
[ "$first" -le "$last" ] && echo "ok   list: 번호 오름차순" || { echo "FAIL list order $first > $last"; exit 1; }
# 2) --preview: 이름·폴더·탭/pane 수·셸 pane 줄. 에이전트 없는 워크스페이스는 "에이전트 없음"
pv=$("$S" --preview "$wsB" "$snap" | strip); assert_eq "$?" 0 "--preview exit 0"
printf '%s\n' "$pv" | head -1 | grep -q 't-wpB.*~$'; assert_eq "$?" 0 "preview: 제목 줄(이름 + ~ 폴더)"
printf '%s\n' "$pv" | grep -q '탭 1 · pane 2'; assert_eq "$?" 0 "preview: 탭·pane 수"
printf '%s\n' "$pv" | grep -q '에이전트 없음'; assert_eq "$?" 0 "preview: 에이전트 없음 표시"
printf '%s\n' "$pv" | grep -c '^\$ ' | grep -qx 2; assert_eq "$?" 0 "preview: 셸 pane 2줄"
"$S" --preview "w0:nope" "$snap" | grep -q '워크스페이스 없음'; assert_eq "$?" 0 "preview: 없는 id 안내"
# 3) --select: 포커스 실제 변경. 없는 id 는 exit 1 + 포커스 불변
"$S" --select "$wsA"; assert_eq "$?" 0 "--select exit 0"
assert_eq "$(ws_focused)" "$wsA" "select: 포커스가 A 로"
"$S" --select "w0:nope" 2>/dev/null; assert_eq "$?" 1 "select: 없는 id → exit 1"
assert_eq "$(ws_focused)" "$wsA" "select: 실패 시 포커스 불변"
# 4) 본 경로(가짜 fzf): 선택 줄을 돌려주면 그 워크스페이스로 이동, 빈 출력(Esc)이면 아무 일 없음
fake=$(mktemp -t wp-fzf); chmod +x "$fake"
cat > "$fake" <<'EOF'
#!/bin/sh
# 가짜 fzf: stdin 목록에서 FAKE_PICK 워크스페이스 행을 돌려준다. FAKE_PICK 비면 Esc 처럼 무출력.
in=$(cat); [ -n "${FAKE_PICK:-}" ] || exit 130
printf '%s\n' "$in" | grep "^$FAKE_PICK	"
EOF
FAKE_PICK="$wsB" FZF_BIN="$fake" "$S"; assert_eq "$?" 0 "main: 선택 → exit 0"
assert_eq "$(ws_focused)" "$wsB" "main: 선택한 B 로 이동"
FAKE_PICK="" FZF_BIN="$fake" "$S"; assert_eq "$?" 0 "main: Esc → exit 0"
assert_eq "$(ws_focused)" "$wsB" "main: Esc 후 포커스 불변"
# 5) 숫자 즉시 이동 케이스 문자열: 번호→id 매핑이 become 으로 만들어진다
nb=$(ws_number "$wsB")
"$S" --list "$snap" | awk -F'\t' '$2>=1 && $2<=9 {printf "%s) printf \"become(printf %%s %s)\";; ", $2, $1}' | grep -q "$nb) printf \"become(printf %s $wsB)\""; assert_eq "$?" 0 "digit map: $nb → $wsB"
# 6) 커서 시작 위치 = 현재 워크스페이스. A(가운데)에 있을 때 ↓+Enter 는 그 다음(B)으로 가야 한다.
#    (맨 위에서 시작했다면 ↓+Enter 는 A 자신이라 포커스가 안 바뀐다 — 그게 회귀 신호)
"$S" --select "$wsA" >/dev/null; assert_eq "$(ws_focused)" "$wsA" "start: A 로 이동해 둠"
python3 - "$S" <<'PYEOF'
import os, pty, sys, time, select, fcntl, termios, struct
pid, fd = pty.fork()
if pid == 0:
    os.environ["PATH"] = "/usr/bin:/bin"; os.environ["TERM"] = "xterm-256color"
    os.execv("/bin/bash", ["/bin/bash", sys.argv[1]])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 18, 110, 0, 0))
def drain(t):
    end = time.time() + t
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.1)
        if r:
            try: os.read(fd, 65536)
            except OSError: return
drain(2.5); os.write(fd, b"\x1b[B\r"); drain(2.0)
try: os.kill(pid, 9)
except Exception: pass
PYEOF
assert_eq "$(ws_focused)" "$wsB" "start: 현재(A)에서 ↓+Enter → 다음(B)"
rm -f "$snap" "$fake"
teardown "$wsA"; teardown "$wsB"; echo "ALL OK"
