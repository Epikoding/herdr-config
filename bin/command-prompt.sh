#!/bin/bash
# prefix+: — herdr 명령 팝업 (tmux command-prompt.sh 대응).
# 한 줄을 읽어 `herdr <입력>`으로 실행한다. 취소: Ctrl-C, 빈 입력, EOF.
# 입력은 셸이 아니라 shlex로 argv 배열로 쪼개 넘긴다 — `;` `$(...)` 같은 셸
# 메타문자는 herdr의 인자일 뿐 실행되지 않는다(tmux 원본이 자체 파서를 쓴 것과 같은 취지).
trap 'exit 0' INT
. "$(dirname "$0")/lib.sh"
hist="$HOME/.config/herdr/state/command-prompt-history"
mkdir -p "$(dirname "$hist")"; touch "$hist"; chmod 600 "$hist"
HISTFILE=$hist; HISTSIZE=500; HISTFILESIZE=500; HISTCONTROL=ignoredups:erasedups
history -r "$HISTFILE" 2>/dev/null || true
if [ -t 0 ]; then READ_OPTS=(-e); else READ_OPTS=(-r); fi
SPLIT_PY='
import shlex, sys
try:
    toks = shlex.split(sys.stdin.read())
except ValueError as e:
    sys.stderr.write("입력을 해석할 수 없습니다 (%s)" % e)
    sys.exit(1)
sys.stdout.write("".join(t + "\0" for t in toks))
'
while true; do
  cmd=
  IFS= read "${READ_OPTS[@]}" -p " herdr 명령 (Ctrl-C 취소): " cmd || exit 0
  [[ -z ${cmd//[[:space:]]/} ]] && exit 0
  cmd=${cmd#herdr }
  history -s "$cmd"; history -w "$HISTFILE"
  errf=$(mktemp -t herdr-cp) || exit 1
  args=()
  while IFS= read -r -d '' a; do args+=("$a"); done < <(printf '%s' "$cmd" | python3 -c "$SPLIT_PY" 2>"$errf")
  perr=$(cat "$errf"); rm -f "$errf"
  # `herdr ` 처럼 접두만 남으면 토큰이 0개가 된다. 인자 없이 herdr를 부르면 모달 팝업 안에서
  # 중첩 attach를 시도하므로, 파싱이 성공했는데 토큰이 0개면 조용히 빠져나간다(errf는 위에서 이미 정리).
  [ -z "$perr" ] && [ ${#args[@]} -eq 0 ] && exit 0
  if [ -z "$perr" ] && out=$("$HERDR_BIN" "${args[@]}" 2>&1); then
    if [[ -n $out ]]; then
      printf '%s\n' "$out" | head -c 4000; echo
      # 블로킹 read 하나로 기다린다. 폴링(`read -t 1`)은 bash 3.2가 타임아웃과 EOF를 같은 1로
      # 돌려주는 탓에 Ctrl-C 도착 시각에 따라 무한 회전했다(2026-09-02 pty 실측). EOF면 `|| exit 0`.
      IFS= read -r -p " Enter로 닫기..." _ || exit 0
    fi
    exit 0
  fi
  [[ -n $perr ]] && out=$perr
  printf '\n 오류: %s\n' "$out"
  IFS= read -r -p " Enter로 다시 입력 (Ctrl-C 취소)..." _ || exit 0
done
