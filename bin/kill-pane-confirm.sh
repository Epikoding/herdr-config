#!/bin/bash
# prefix+x — pane 종료 확인 팝업 (tmux kill-pane.sh 대응). y/Y만 종료, 나머지 키·Enter·Ctrl-C는 취소.
# popup에는 HERDR_PANE_ID가 없다 → HERDR_ACTIVE_PANE_ID를 쓴다.
trap 'exit 0' INT
. "$(dirname "$0")/lib.sh"
P="${HERDR_ACTIVE_PANE_ID:-}"
[ -n "$P" ] || { printf ' 대상 pane 없음\n'; exit 0; }
# 이름표는 안 붙인다 — 긴 이름표가 팝업 폭(64칸)을 넘겨 줄이 접혔다. 좌표만 찍으면 항상 한 줄(약 40칸) (2026-09-06)
# 팝업 본문은 herdr 최소 높이 때문에 2줄 고정(popup_size.rs .max(4)) → 둘째 줄에 안내를 흐리게 채우고 커서는 첫 줄 끝으로 되돌린다(ESC 7 저장 / ESC 8 복원).
printf ' pane %s 을(를) 종료할까요? (y/N): \0337\n\033[2m y 종료 · 그 외 취소\033[0m\0338' "$P"
if [ -t 0 ]; then
  # tty: bash는 블로킹 read가 도는 동안 INT 트랩 실행을 미룬다 → Ctrl-C가 영영 안 먹는다(팝업은 모달이라 갇힌다).
  # 1초 타임아웃으로 read를 끊어 주면 그 틈에 트랩이 돌아 exit 0. (/bin/bash 3.2는 소수 타임아웃을 거부하므로 정수여야 한다)
  while ! IFS= read -r -t 1 -n 1 ans 2>/dev/null; do :; done
else
  # 파이프·리다이렉트: EOF와 타임아웃의 반환값이 bash 3.2에서 똑같이 1이라 위 루프는 EOF에서 무한 회전한다. 여기선 블로킹 read가 안전하다.
  IFS= read -r -n 1 ans
fi
echo
case "$ans" in
  y|Y) "$HERDR_BIN" pane close "$P" >/dev/null 2>&1 || notify "pane 종료 실패" "$P" ;;
esac
exit 0
