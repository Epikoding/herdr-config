#!/bin/bash
# prefix+shift+m — 탭 배치 고르기 (프리셋 + 전체 나열, 결과 미리보기). 어느 pane 에서 눌러도 같은 목록.
# pane 순서는 지금 배치의 읽기 순서(나무 in-order: first=왼쪽/위)로 고정하고, 나누는 모양·방향만 고른다.
#   프리셋: 가로로 나란히 / 세로로 쌓기 / 왼쪽 크게(★ 지금 pane) / 위 크게(★) / 바둑판 — 균등, "크게"는 6:4.
#   전체 나열: N 개 leaf 의 모든 이진 나무 × 방향(2·8·40·224, N≤5), 반반 비율. 프리셋·지금 배치와 같은 모양은 뺀다.
#   프리셋은 지금 배치와 모양이 같아도 싣는다 — 비율을 균등(또는 6:4)으로 되돌리는 용도.
# 적용: herdr `layout.apply` 는 기존 pane 을 전부 새로 만들어 버려(터미널 소실, 2026-09-18 실측) 쓰지 않는다.
#   대신 기준 pane(목표의 왼쪽 위) 하나만 남기고 나머지를 새 탭으로 내보낸 뒤, 목표 나무를 따라
#   `pane move --tab <탭> --split <dir> --target-pane <first 의 대표 leaf> --ratio r` 로 하나씩 끼운다.
#   끼운 pane 은 항상 second(오른쪽/아래)로 들어가므로 순서대로 끼우면 swap 이 필요 없다. 같은 탭 안 move 는 no-op.
# 서브커맨드(테스트·fzf 내부용):
#   --export <P> > file                 layout.export JSON
#   --list <export> <P> <cands.json>    후보를 cands.json 에 쓰고 "idx\t표시" 를 출력 (단일 pane 이면 빈 출력)
#   --preview <cands.json> <P> <idx>    글자 그림
#   --tree <cands.json> <idx>           후보 나무 JSON
#   --shape <export>                    지금 나무의 모양(JSON)
#   --apply <P> <cands.json> <idx>      후보 적용
#   --apply-flip <P>                    P 의 부모 split 방향만 뒤집은 나무 적용 (flip-split.sh 용)
set -u
. "$(dirname "$0")/lib.sh"
FZF="${FZF_BIN:-/opt/homebrew/bin/fzf}"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
PW="${PLACE_PREVIEW_W:-44}"; PH="${PLACE_PREVIEW_H:-12}"
MAX_ENUM="${PLACE_MAX_ENUM:-5}"

PY='
import json, sys, math, unicodedata
mode = sys.argv[1]

def load(path): return json.load(open(path))["result"]["layout"]
def leaves(n, out=None):
    out = [] if out is None else out
    if n["type"] == "pane": out.append(n)
    else: leaves(n["first"], out); leaves(n["second"], out)
    return out
def shape(n):
    if n["type"] == "pane": return n["pane_id"]
    return [n["direction"], shape(n["first"]), shape(n["second"])]
def pane(l): return {"type": "pane", "pane_id": l["pane_id"], "label": l.get("label"), "cwd": l.get("cwd")}
def split(d, r, a, b): return {"type": "split", "direction": d, "ratio": r, "first": a, "second": b}
def chain(d, items):            # 균등 사슬: 앞에서부터 1/k
    if len(items) == 1: return items[0]
    return split(d, 1.0 / len(items), items[0], chain(d, items[1:]))
def name(l): return (l.get("label") or (l.get("cwd") or "").rsplit("/", 1)[-1] or l["pane_id"])
def dw(s): return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in s)
def cut(s, w):
    out = ""
    for c in s:
        if dw(out + c) > w: break
        out += c
    return out
def short(l): return cut(name(l).split(" · ")[0], 6)
def notation(n, P, top=True):
    if n["type"] == "pane": return ("★" if n["pane_id"] == P else short(n))
    s = "%s %s %s" % (notation(n["first"], P, False), "|" if n["direction"] == "right" else "/", notation(n["second"], P, False))
    return s if top else "(" + s + ")"

def presets(ls, P):
    N = len(ls); out = []
    ps = [pane(l) for l in ls]
    out.append(("가로로 나란히", chain("right", ps)))
    out.append(("세로로 쌓기", chain("down", ps)))
    if N >= 2:
        me = next(x for x in ps if x["pane_id"] == P); rest = [x for x in ps if x["pane_id"] != P]
        out.append(("왼쪽 크게 (★ 지금 pane)", split("right", 0.6, me, chain("down", rest))))
        out.append(("위 크게 (★ 지금 pane)", split("down", 0.6, me, chain("right", rest))))
    if N >= 3:
        cols = math.ceil(math.sqrt(N)); rows = [ps[i:i + cols] for i in range(0, N, cols)]
        out.append(("바둑판", chain("down", [chain("right", r) for r in rows])))
    return out

def enumerate_trees(ps):        # 순서 고정, 모든 이진 나무 × 방향, 비율 0.5
    if len(ps) == 1: yield ps[0]; return
    for k in range(1, len(ps)):
        for a in enumerate_trees(ps[:k]):
            for b in enumerate_trees(ps[k:]):
                for d in ("right", "down"):
                    yield split(d, 0.5, a, b)

def render(tree, P, W, H):
    grid = [[" "] * W for _ in range(H)]
    def put(x, y, ch):
        if 0 <= x < W and 0 <= y < H: grid[y][x] = ch
    def box(x, y, w, h, label, star):
        if w < 2 or h < 2: return
        for i in range(x, x + w): put(i, y, "─"); put(i, y + h - 1, "─")
        for j in range(y, y + h): put(x, j, "│"); put(x + w - 1, j, "│")
        put(x, y, "┌"); put(x + w - 1, y, "┐"); put(x, y + h - 1, "└"); put(x + w - 1, y + h - 1, "┘")
        text = cut(("★ " if star else "") + label, max(0, w - 4)); cx = x + 2
        for c in text:
            put(cx, y + 1, c)
            if dw(c) == 2: put(cx + 1, y + 1, ""); cx += 2
            else: cx += 1
    def walk(n, x, y, w, h):
        if n["type"] == "pane": box(x, y, w, h, name(n), n["pane_id"] == P); return
        r = n["ratio"]
        if n["direction"] == "right":
            a = max(2, min(w - 2, round(w * r))); walk(n["first"], x, y, a, h); walk(n["second"], x + a, y, w - a, h)
        else:
            a = max(2, min(h - 2, round(h * r))); walk(n["first"], x, y, w, a); walk(n["second"], x, y + a, w, h - a)
    walk(tree, 0, 0, W, H)
    return "\n".join("".join(c for c in row if c != "") for row in grid)

if mode == "list":
    lay, P, out_path, max_enum = load(sys.argv[2]), sys.argv[3], sys.argv[4], int(sys.argv[5])
    ls = leaves(lay["root"]); cur = shape(lay["root"])
    cands = []
    if len(ls) >= 2:
        seen = []; full = []            # 프리셋은 지금 배치와 모양이 같아도 싣는다(비율을 균등/6:4 로 되돌리는 용도).
        for label, t in presets(ls, P):  # 프리셋끼리는 비율까지 같을 때만 중복(2 pane: 나란히 vs 왼쪽 크게는 다른 항목)
            if t in full: continue
            full.append(t); seen.append(shape(t)); cands.append({"label": label, "tree": t, "preset": True})
        seen.append(cur)
        if len(ls) <= max_enum:
            for t in enumerate_trees([pane(l) for l in ls]):
                if shape(t) in seen: continue
                seen.append(shape(t)); cands.append({"label": notation(t, P), "tree": t, "preset": False})
    json.dump(cands, open(out_path, "w"), ensure_ascii=False)
    for i, c in enumerate(cands):
        if i > 0 and cands[i - 1]["preset"] and not c["preset"]:
            print("-\t\033[2m── 그 밖의 모든 배치 (pane 순서 고정, 반반) ──\033[0m")
        print("%d\t%s" % (i, c["label"]))
elif mode == "preview":
    cands, P, idx = json.load(open(sys.argv[2])), sys.argv[3], sys.argv[4]
    W, H = int(sys.argv[5]), int(sys.argv[6])
    if not idx.isdigit(): print("(구분선)"); sys.exit(0)
    print(render(cands[int(idx)]["tree"], P, W, H))
elif mode == "tree":
    cands, idx = json.load(open(sys.argv[2])), sys.argv[3]
    print(json.dumps(cands[int(idx)]["tree"], ensure_ascii=False))
elif mode == "shape":
    print(json.dumps(shape(load(sys.argv[2])["root"])))
elif mode == "flip-tree":       # P 의 부모 split 방향만 뒤집기
    lay, P = load(sys.argv[2]), sys.argv[3]
    def flip(n):
        if n["type"] == "pane": return n
        m = dict(n); m["first"], m["second"] = flip(n["first"]), flip(n["second"])
        if any(c["type"] == "pane" and c["pane_id"] == P for c in (n["first"], n["second"])):
            m["direction"] = "right" if n["direction"] == "down" else "down"
        return m
    print(json.dumps(flip(lay["root"]), ensure_ascii=False) if lay["root"]["type"] == "split" else "null")
elif mode == "steps":           # 목표 나무 → 적용 단계. 첫 줄 기준 pane, 이후 "target\tdir\tratio\tpane"
    tree = json.loads(sys.argv[2])
    def rep(n):
        while n["type"] == "split": n = n["first"]
        return n["pane_id"]
    print(rep(tree)); print(json.dumps([l["pane_id"] for l in leaves(tree)]))
    def expand(n):
        if n["type"] != "split": return
        print("%s\t%s\t%s\t%s" % (rep(n["first"]), n["direction"], n["ratio"], rep(n["second"])))
        expand(n["first"]); expand(n["second"])
    expand(tree)
'

export_layout() { herdr_api layout.export "{\"pane_id\":\"$1\"}"; }

# apply_tree <P> <tree-json> — 기준 pane 만 남기고 내보낸 뒤 순서대로 끼운다. 끝에 모양 검증.
apply_tree() {
  P=$1; tree=$2
  steps=$(python3 -c "$PY" steps "$tree") || return 1
  rep=$(printf '%s\n' "$steps" | sed -n 1p); all=$(printf '%s\n' "$steps" | sed -n 2p)
  T=$(jget "$("$HERDR_BIN" pane get "$rep")" 'd["result"]["pane"]["tab_id"]') || return 1
  "$HERDR_BIN" pane zoom "$P" --off >/dev/null 2>&1
  moved=""
  for id in $(printf '%s' "$all" | python3 -c 'import sys,json; print(" ".join(json.load(sys.stdin)))'); do
    [ "$id" = "$rep" ] && continue
    "$HERDR_BIN" pane move "$id" --new-tab --no-focus >/dev/null || { notify "배치 적용 실패 (내보내기)" "임시 탭에 남은 pane: $moved — prefix+m 으로 되가져오기"; return 1; }
    moved="$moved $id"
  done
  printf '%s\n' "$steps" | sed -n '3,$p' | while IFS="$(printf '\t')" read -r target dir ratio id; do
    [ -n "$id" ] || continue
    f=--no-focus; [ "$id" = "$P" ] && f=--focus
    "$HERDR_BIN" pane move "$id" --tab "$T" --split "$dir" --target-pane "$target" --ratio "$ratio" $f >/dev/null || { echo "FAIL $id"; exit 1; }
  done | grep -q FAIL && { notify "배치 적용 실패 (끼우기)" "남은 pane 은 임시 탭에 — prefix+m 으로 되가져오기"; return 1; }
  resync_sizes "$P"   # herdr #5000 우회: pane move 뒤 PTY 크기가 옛 값에 머문다 (고쳐지면 제거)
  if [ "$P" = "$rep" ]; then "$HERDR_BIN" tab focus "$T" >/dev/null 2>&1; fi
  want=$(printf '%s' "$tree" | python3 -c '
import sys, json
def shape(n): return n["pane_id"] if n["type"]=="pane" else [n["direction"], shape(n["first"]), shape(n["second"])]
print(json.dumps(shape(json.load(sys.stdin))))')
  e=$(mktemp -t herdr-pp) || return 1; export_layout "$P" > "$e"; got=$(python3 -c "$PY" shape "$e"); rm -f "$e"
  [ "$want" = "$got" ] || { notify "배치 결과가 예측과 다름" "$got"; return 1; }
  return 0
}

case "${1:-}" in
  --export)  export_layout "$2"; exit ;;
  --list)    python3 -c "$PY" list "$2" "$3" "$4" "$MAX_ENUM"; exit ;;
  --preview) python3 -c "$PY" preview "$2" "$3" "$4" "$PW" "$PH"; exit ;;
  --tree)    python3 -c "$PY" tree "$2" "$3"; exit ;;
  --shape)   python3 -c "$PY" shape "$2"; exit ;;
  --apply)   tree=$("$SELF" --tree "$3" "$4") || exit 1; apply_tree "$2" "$tree"; exit ;;
  --apply-flip)
    P=$2; e=$(mktemp -t herdr-pp) || exit 1
    export_layout "$P" > "$e" || { rm -f "$e"; notify "분할 뒤집기 실패" "레이아웃을 못 읽음"; exit 1; }
    tree=$(python3 -c "$PY" flip-tree "$e" "$P"); rm -f "$e"
    [ -n "$tree" ] && [ "$tree" != "null" ] || { notify "분할 뒤집기" "이 pane 은 분할되어 있지 않음"; exit 1; }
    apply_tree "$P" "$tree"; exit ;;
esac

# ---------------- 팝업 본체 ----------------
P="${HERDR_ACTIVE_PANE_ID:-}"
[ -n "$P" ] || { printf ' 지금 pane 을 알 수 없습니다 (HERDR_ACTIVE_PANE_ID 없음).\n'; IFS= read -r -p ' Enter로 닫기...' _; exit 1; }
EXP=$(mktemp -t herdr-pp) || exit 1; CANDS=$(mktemp -t herdr-pp-cands) || exit 1
trap 'rm -f "$EXP" "$CANDS"' EXIT
export_layout "$P" > "$EXP" || { printf ' 레이아웃을 못 읽었습니다.\n'; IFS= read -r -p ' Enter로 닫기...' _; exit 1; }
LIST=$("$SELF" --list "$EXP" "$P" "$CANDS")
[ -n "$LIST" ] || { printf ' 이 탭에는 pane 이 하나뿐입니다.\n'; IFS= read -r -p ' Enter로 닫기...' _; exit 0; }
sel=$(printf '%s\n' "$LIST" | "$FZF" \
  --ansi --no-sort --delimiter=$'\t' --with-nth=2.. --nth=2 \
  --layout=reverse --info=hidden --no-multi --cycle \
  --border=rounded --border-label=' 탭 배치 고르기 ' --border-label-pos=2 \
  --prompt='> ' --pointer='▶' \
  --header='↑↓/클릭 배치 선택 · 오른쪽이 결과 · Enter 적용 · Esc 취소' --header-first \
  --preview="\"$SELF\" --preview \"$CANDS\" \"$P\" {1}" \
  --preview-window="right,$((PW + 4)),border-left,wrap" --preview-label=' 이렇게 됩니다 ' \
  --color='bg+:#3b5bb5,fg+:#ffffff,hl:#f9e2af,hl+:#f9e2af,pointer:#f9e2af,header:#6c7086,border:#585b70,label:#89b4fa,prompt:#89b4fa' \
  --bind 'esc:abort,ctrl-c:abort')
[ -n "$sel" ] || exit 0
idx=$(printf '%s\n' "$sel" | head -1 | cut -f1)
case "$idx" in ''|*[!0-9]*) exit 0 ;; esac    # 구분선 선택은 무시
if ! "$SELF" --apply "$P" "$CANDS" "$idx" 2>&1; then IFS= read -r -p ' Enter로 닫기...' _; exit 1; fi
exit 0
