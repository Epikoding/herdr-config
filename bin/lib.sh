#!/bin/sh
# lib.sh — herdr 커스텀 명령 공용 헬퍼 (POSIX sh)
# 사용: . "$(dirname "$0")/lib.sh"
# herdr 주입 변수: HERDR_BIN_PATH HERDR_SOCKET_PATH HERDR_ACTIVE_{WORKSPACE,TAB,PANE}_ID HERDR_ACTIVE_PANE_CWD
HERDR_BIN="${HERDR_BIN_PATH:-$(command -v herdr 2>/dev/null || printf %s /opt/homebrew/bin/herdr)}"
if [ -n "${HERDR_SOCKET_PATH:-}" ]; then HERDR_SOCK="$HERDR_SOCKET_PATH"
elif [ -n "${HERDR_SESSION:-}" ]; then HERDR_SOCK="$HOME/.config/herdr/sessions/$HERDR_SESSION/herdr.sock"
else HERDR_SOCK="$HOME/.config/herdr/herdr.sock"; fi
export HERDR_SOCKET_PATH="$HERDR_SOCK"   # 이후 $HERDR_BIN 호출이 같은 세션을 보도록 고정
export LANG="${LANG:-en_US.UTF-8}"        # launchd(brew services)가 띄운 서버는 LANG이 없다 → pbcopy 한글 깨짐 방지

# herdr_api <method> [params-json]  → 응답 JSON 한 줄. 최상위 error면 return 1.
# 빈 응답(소켓 없음·nc 타임아웃)도 실패로 본다 — 안 그러면 호출부의 JSON 파싱이 뒤늦게 터진다.
herdr_api() {
  _m=$1; _p=${2:-'{}'}
  _r=$(printf '{"id":"cli:%s:%s","method":"%s","params":%s}\n' "$$" "$(date +%s)" "$_m" "$_p" | nc -U "$HERDR_SOCK" -w 3)
  printf '%s\n' "$_r"
  [ -n "$_r" ] || return 1
  case "$_r" in *'"error":{"code"'*) return 1 ;; esac
  return 0
}

# jget <json> <python식>  — d = 파싱된 JSON. 값을 한 줄로 출력(bool은 True/False).
jget() { printf '%s' "$1" | python3 -c 'import sys,json; d=json.load(sys.stdin); print('"$2"')'; }

# resync_sizes <pane_id> — herdr 0.9.5 버그 우회(herdrdev/herdr#5000): `pane move` 로 pane 을 옮기면 칸(rect)은
#   새로 잡히지만 PTY 크기는 옛 값에 머문다(옮겨진 pane 과 같은 탭에 남은 pane 모두). 크기를 바꿀 수 있는 요청을
#   하나 보내면 워크스페이스의 모든 탭·pane 이 다시 맞춰진다(2026-11-10 실측). 분할이 있으면 루트 분할 비율을
#   같은 값으로 다시 설정(화면 변화 없음), 혼자인 탭이면 zoom 켰다 끄기. 어느 pane 을 줘도 전체가 맞춰진다.
#   ⚠ herdr 가 #5000 을 고치면(릴리스 노트에 pane move 크기 수정이 실리면) 이 함수와 호출부
#   (center-zoom.sh·join-pane-picker.sh·place-pane.sh)를 지운다 — 업그레이드 절차의 점검 항목.
resync_sizes() {
  _exp=$(herdr_api layout.export "{\"pane_id\":\"$1\"}") || return 1
  set -- "$1" $(jget "$_exp" 'd["result"]["layout"]["tab_id"] + " " + d["result"]["layout"]["root"]["type"] + " " + str(d["result"]["layout"]["root"].get("ratio", 0))' 2>/dev/null)
  if [ "${3:-}" = "split" ]; then
    herdr_api layout.set_split_ratio "{\"tab_id\":\"$2\",\"path\":[],\"ratio\":$4}" >/dev/null 2>&1
  else
    "$HERDR_BIN" pane zoom "$1" --on >/dev/null 2>&1; "$HERDR_BIN" pane zoom "$1" --off >/dev/null 2>&1
  fi
  return 0
}

# notify <title> [body]
notify() {
  if [ -n "${2:-}" ]; then "$HERDR_BIN" notification show "$1" --body "$2" >/dev/null 2>&1
  else "$HERDR_BIN" notification show "$1" >/dev/null 2>&1; fi
}
