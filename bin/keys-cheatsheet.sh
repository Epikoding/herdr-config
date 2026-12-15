#!/bin/sh
# prefix+/ — 전체 단축키 치트시트 팝업. 내장 prefix+? 는 76×22 고정(herdr 0.8.2 소스)이라 보완한다.
# config.toml 의 [keys]·[[keys.command]] 를 herdr 기본값(`herdr --default-config`) 위에 덮어 출력한다.
# CHEAT_MODE=list(기본, 2026-09-08~): 한 줄에 키 하나, fzf 로 타이핑 즉시 검색(prefix+w 와 같은 조작). 절 이름은 줄 끝 흐린 태그.
#   미배정 키("-")는 목록에서 뺀다(덮임 표시는 남긴다). Enter/Esc 닫기. stdout 이 tty 가 아니면 목록만 출력(테스트용).
# CHEAT_MODE=cols: 예전 다단 배치를 less 로. CHEAT_COLS 로 단 수(기본 3). 절은 쪼개지 않고 통째로 단에 배치.
# 팝업 크기는 config 의 width/height — 목록 줄 수는 stderr 의 __SIZE__ 로 확인한다.
set -u
export LANG="${LANG:-en_US.UTF-8}"; export LESSCHARSET=utf-8   # 팝업은 /bin/sh -c 로 떠서 LANG이 없을 수 있다 → less 한글 깨짐 방지
HERDR_BIN="${HERDR_BIN_PATH:-$(command -v herdr 2>/dev/null || printf %s /opt/homebrew/bin/herdr)}"
CFG="${HERDR_CONFIG_PATH:-$HOME/.config/herdr/config.toml}"
FZF="${FZF_BIN:-/opt/homebrew/bin/fzf}"
MODE="${CHEAT_MODE:-list}"
# 팝업 PATH는 /usr/bin:/bin 뿐이라 python3 가 시스템 3.9(tomllib 없음)로 잡힌다 → tomllib 있는 파이썬을 직접 고른다
PY=""
for c in /opt/homebrew/bin/python3 /Library/Frameworks/Python.framework/Versions/3.14/bin/python3 /usr/local/bin/python3 python3; do
  if "$c" -c "import tomllib" >/dev/null 2>&1; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "tomllib 있는 python3(3.11+)을 못 찾음"; exit 1; }
render() {
  "$HERDR_BIN" --default-config | CHEAT_CFG="$CFG" CHEAT_COLS="${CHEAT_COLS:-3}" CHEAT_MODE="$MODE" "$PY" -c '
import os, re, sys, tomllib, unicodedata
defaults = {}
in_keys = False
for line in sys.stdin:
    if line.startswith("["):
        in_keys = line.strip() == "[keys]"; continue
    if not in_keys: continue
    m = re.match(r"^# ([a-z_0-9]+) = (\"[^\"]*\"|\[[^\]]*\])", line)
    if m:
        try: defaults[m.group(1)] = tomllib.loads("v = " + m.group(2))["v"]
        except Exception: pass
cfg = tomllib.load(open(os.environ["CHEAT_CFG"], "rb"))
keys = dict(defaults); keys.setdefault("copy_mode", "prefix+[")
# pane 교환은 herdr 0.8.2 내장 기본키(prefix+shift+h/j/k/l)인데 --default-config 에는 안 실린다 → 직접 채운다
for n, k in {"swap_pane_left": "prefix+shift+h", "swap_pane_down": "prefix+shift+j",
             "swap_pane_up": "prefix+shift+k", "swap_pane_right": "prefix+shift+l"}.items():
    keys.setdefault(n, k)
keys.update({k: v for k, v in cfg.get("keys", {}).items() if k != "command"})
# 사용자가 다른 기능에 같은 키를 배정했으면 내장 교환 키는 그 기능에 덮인다 → 표에 덮인 사실을 적는다
taken = {}
for k, v in cfg.get("keys", {}).items():
    if k == "command" or k.startswith("swap_pane_"): continue
    for x in (v if isinstance(v, list) else [v]):
        if x: taken.setdefault(x, k)
for n in ("swap_pane_left", "swap_pane_down", "swap_pane_up", "swap_pane_right"):
    if keys.get(n) in taken and n not in cfg.get("keys", {}):
        keys[n] = "- 덮임(%s)" % taken[keys[n]]
custom = cfg.get("keys", {}).get("command", [])
PUNCT = {"percent": "%", "double_quote": chr(34), "comma": ",", "ampersand": "&", "colon": ":", "minus": "-", "plus": "+", "backtick": "`", "slash": "/"}
def pretty(k):
    if not k: return k
    parts = k.split("+"); return "+".join(PUNCT.get(x, x) for x in parts)
def fmt(v):
    if isinstance(v, list): v = [pretty(x) for x in v if x]; return " / ".join(v) if v else "-"
    return pretty(v) if v else "-"
LABEL = {
 "prefix":"prefix 키","help":"내장 도움말(76×22)","settings":"설정 화면","detach":"클라이언트 분리","reload_config":"설정 리로드",
 "open_notification_target":"알림 대상 열기","workspace_picker":"워크스페이스·탭·pane 선택","goto":"이동(goto)",
 "new_workspace":"새 워크스페이스","new_worktree":"새 워크트리","open_worktree":"워크트리 열기","remove_worktree":"워크트리 삭제",
 "rename_workspace":"워크스페이스 이름","close_workspace":"워크스페이스 닫기","previous_workspace":"이전 워크스페이스","next_workspace":"다음 워크스페이스",
 "previous_agent":"이전 에이전트","next_agent":"다음 에이전트","focus_agent":"에이전트 n번 포커스","remote_image_paste":"원격 이미지 붙여넣기",
 "new_tab":"새 탭","rename_tab":"탭 이름","previous_tab":"이전 탭","next_tab":"다음 탭","move_tab_previous":"탭 앞으로","move_tab_next":"탭 뒤로",
 "switch_tab":"탭 n번","switch_workspace":"워크스페이스 n번","close_tab":"탭 닫기",
 "rename_pane":"pane 이름(라벨)","edit_scrollback":"스크롤백을 $EDITOR로","focus_pane_left":"pane 왼쪽","focus_pane_down":"pane 아래",
 "focus_pane_up":"pane 위","focus_pane_right":"pane 오른쪽","cycle_pane_next":"다음 pane 순환","cycle_pane_previous":"이전 pane 순환",
 "last_pane":"직전 pane","split_vertical":"세로 분할(좌우)","split_horizontal":"가로 분할(상하)","close_pane":"pane 닫기(확인 없음)",
 "zoom":"확대","resize_mode":"크기 조절 모드","resize_pane_left":"왼쪽으로 줄이기","resize_pane_down":"아래로 늘리기","resize_pane_up":"위로 늘리기",
 "resize_pane_right":"오른쪽으로 늘리기","swap_pane_left":"pane 왼쪽과 교환","swap_pane_down":"pane 아래와 교환","swap_pane_up":"pane 위와 교환",
 "swap_pane_right":"pane 오른쪽과 교환","toggle_sidebar":"사이드바 토글","copy_mode":"복사 모드",
 "navigate_workspace_up":"워크스페이스 위","navigate_workspace_down":"워크스페이스 아래",
 "navigate_pane_left":"pane 왼쪽","navigate_pane_down":"pane 아래","navigate_pane_up":"pane 위","navigate_pane_right":"pane 오른쪽",
}
GROUPS = [
 ("기본", ["prefix","help","detach","reload_config","settings","toggle_sidebar","copy_mode","open_notification_target"]),
 ("pane", ["split_vertical","split_horizontal","close_pane","zoom","rename_pane","focus_pane_left","focus_pane_down","focus_pane_up","focus_pane_right",
           "last_pane","cycle_pane_next","cycle_pane_previous","resize_mode","resize_pane_left","resize_pane_down","resize_pane_up","resize_pane_right",
           "swap_pane_left","swap_pane_down","swap_pane_up","swap_pane_right","edit_scrollback"]),
 ("탭", ["new_tab","rename_tab","close_tab","previous_tab","next_tab","switch_tab","move_tab_previous","move_tab_next"]),
 ("워크스페이스", ["workspace_picker","goto","new_workspace","rename_workspace","close_workspace","switch_workspace","previous_workspace","next_workspace",
               "new_worktree","open_worktree","remove_worktree","previous_agent","next_agent","focus_agent","remote_image_paste"]),
 ("선택 모드 (내장 선택창 prefix+s 안)", ["navigate_workspace_up","navigate_workspace_down","navigate_pane_left","navigate_pane_down","navigate_pane_up","navigate_pane_right"]),
]
def dw(s): return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in s)
def pad(s, w): return s + " " * max(0, w - dw(s))
KEYW = 24
def row(k, label): return " " + pad(k, KEYW) + label
sections = []; entries = []   # entries: (절, 키표기, 설명) — list 모드용
def add(title, k, label):
    entries.append((title, k, label)); return row(k, label)
for title, names in GROUPS:
    lines = ["■ " + title] + [add(title, fmt(keys[n]), LABEL.get(n, n)) for n in names if n in keys]
    sections.append(lines)
lines = ["■ 사용자 명령"]
for c in custom:
    d = c.get("description") or "custom command"
    lines.append(add("사용자 명령", fmt(c.get("key", "")), d))
sections.append(lines)
CT = "복사 모드 (prefix+[)"
sections.append(["■ " + CT] + [add(CT, k, l) for k, l in (
    ("hjkl  wbe WBE  { }", "이동"), ("v / Space", "선택 시작"), ("y / Enter", "복사"),
    ("q / Esc", "나가기"), ("/  ?   n  N", "검색·다음/이전"), ("^u ^d ^b ^f PgUp PgDn", "페이지"))])
if os.environ.get("CHEAT_MODE", "list") == "list":
    DIM, R = "\033[2m", "\033[0m"
    rows = [(t, k, l) for t, k, l in entries if k != "-"]   # 미배정은 뺀다. "- 덮임(…)" 은 남긴다
    LW = max(dw(l) for _, _, l in rows)
    out = [" " + pad(k, KEYW) + pad(l, LW) + "  " + DIM + "[" + t + "]" + R for t, k, l in rows]
    print("\n".join(out))
    print("__SIZE__ %d x %d" % (max(dw(l) for l in out) - len(DIM) - len(R), len(out)), file=sys.stderr)
    sys.exit(0)
# --- 단 배치: 높이 큰 절부터, 가장 낮은 단에 넣는다(절은 쪼개지 않음)
ncol = max(1, int(os.environ.get("CHEAT_COLS", "3")))
cols = [[] for _ in range(ncol)]
for sec in sorted(sections, key=len, reverse=True):
    i = min(range(ncol), key=lambda j: len(cols[j]))
    if cols[i]: cols[i].append("")
    cols[i].extend(sec)
widths = [max((dw(l) for l in c), default=0) for c in cols]
height = max(len(c) for c in cols)
GAP = "      "
out = []
for r in range(height):
    parts = [pad(cols[j][r] if r < len(cols[j]) else "", widths[j]) for j in range(ncol)]
    out.append(GAP.join(parts).rstrip())
out.append("")
out.append(" q 닫기 · 내장 도움말 prefix+? 는 / 로 필터")
print("\n".join(out))
print("__SIZE__ %d x %d" % (max(dw(l) for l in out), len(out)), file=sys.stderr)
'
}
if [ ! -t 1 ]; then render; exit; fi
if [ "$MODE" = "list" ]; then
  render 2>/dev/null | "$FZF" \
    --ansi --no-sort --exact --layout=reverse --info=hidden --no-multi --cycle \
    --border=rounded --border-label=' herdr 단축키 ' --border-label-pos=2 \
    --prompt='> ' --pointer='▶' \
    --header='글자 입력=검색(키·설명·절 이름) · Enter/Esc 닫기' --header-first \
    --color='bg+:#3b5bb5,fg+:#ffffff,hl:#f9e2af,hl+:#f9e2af,pointer:#f9e2af,header:#6c7086,border:#585b70,label:#89b4fa,prompt:#89b4fa' \
    --bind 'enter:abort,esc:abort,ctrl-c:abort' >/dev/null
  exit 0
fi
render 2>/dev/null | less -R -~ -P ' herdr 단축키 (q 닫기, / 검색)'
