# herdr-config

[herdr](https://github.com/herdrdev/herdr)는 AI 에이전트를 여러 창에서 실행하는 터미널 도구입니다. 이 저장소에는 제가 매일 사용하는 herdr 설정과, 단축키에 연결한 스크립트가 있습니다.

herdr 본체는 수정하지 않았습니다. 공식 설정 파일과 명령, 소켓 API만 사용합니다.

## 추가한 단축키

prefix는 `Ctrl + Space`입니다.

| 키 | 하는 일 | 스크립트 |
|---|---|---|
| `prefix + z` | 지금 창을 화면 가운데에 140칸 폭으로 놓습니다. 다시 누르면 원래 자리와 크기로 돌아갑니다. | `center-zoom.sh` |
| `prefix + alt + z` | 가운데에 놓은 창을 그 탭에 고정합니다. | `center-zoom.sh --pin` |
| `prefix + shift + m` | 탭 안의 창 배치를 목록에서 고릅니다. 고르기 전에 결과를 미리 보여 줍니다. | `place-pane.sh` |
| `prefix + m` | 다른 탭이나 워크스페이스의 창을 지금 창 옆으로 가져옵니다. | `join-pane-picker.sh` |
| `prefix + w` | 워크스페이스 목록을 에이전트 상태와 함께 보여 주고, 고른 곳으로 이동합니다. | `workspace-picker.sh` |
| `prefix + /` | 전체 단축키를 검색할 수 있는 목록으로 보여 줍니다. | `keys-cheatsheet.sh` |
| `prefix + y` | 지금 창의 좌표를 클립보드에 복사합니다. | `copy-pane-id.sh` |
| `prefix + v` | 복사한 파일 경로를 옆 창의 파일 탐색기로 엽니다. | `open-clipboard-path.sh` |
| `prefix + tab` | 옆에 파일 탐색기 창을 엽니다. | `yazi-split.sh` |
| `prefix + e` | 탭 안의 창 크기를 균등하게 맞춥니다. | `even-layout.sh` |
| `prefix + x` | 확인을 받은 뒤에 창을 닫습니다. | `kill-pane-confirm.sh` |
| `prefix + :` | herdr 명령을 입력하는 창을 엽니다. | `command-prompt.sh` |
| `prefix + !` | 지금 창을 새 탭으로 옮깁니다. | 설정 한 줄 |

`flip-split.sh`는 창 두 개의 분할 방향(좌우, 위아래)을 바꾸는 스크립트입니다. 지금은 키를 연결하지 않고 `place-pane.sh`가 같은 기능을 맡습니다.

## 설치

macOS와 herdr 0.9.5에서 사용합니다. `fzf`, `yazi`, `python3`(단축키 목록은 3.11 이상)이 필요합니다.

```sh
git clone https://github.com/Epikoding/herdr-config.git
cp -R herdr-config/bin ~/.config/herdr/
cp herdr-config/config.toml ~/.config/herdr/config.toml   # 이미 설정이 있으면 [[keys.command]] 부분만 옮깁니다
herdr server reload-config
```

`fzf`는 `/opt/homebrew/bin/fzf`를 사용합니다. 다른 곳에 설치했으면 `FZF_BIN`으로 지정합니다.

## 이렇게 만든 이유

### 가운데 정렬은 원래 자리에 빈 창을 남깁니다

herdr의 확대 기능은 창을 화면 전체 폭으로 키웁니다. 넓은 모니터에서는 한 줄이 너무 길어져서, 폭을 제한하고 가운데에 놓는 기능을 만들었습니다.

창이 여러 개인 탭에서는 새 탭으로 옮겨서 정렬하고, 풀면 원래 탭으로 돌려보냅니다. 처음에는 옆에 있던 창 하나와 비율만 기억했는데, 옆이 2×2 배치이면 그 안의 한 칸으로 잘못 들어갔습니다. 그래서 원래 자리에 빈 창을 남겨 두고, 돌아올 때 그 옆에 붙인 다음 빈 창을 닫습니다. herdr는 창을 닫으면 옆 창이 그 자리를 그대로 물려받기 때문에, 배치가 복잡해도 원래 자리와 비율로 돌아옵니다.

전체 배치를 저장했다가 다시 적용하는 방법은 사용하지 않았습니다. `layout.apply`는 창을 모두 새로 만들어서 실행 중이던 에이전트가 종료됩니다.

### 창 크기를 바꾸는 횟수를 줄였습니다

창 크기가 바뀔 때마다 에이전트가 화면을 다시 그리고, 이 횟수가 많을수록 느리게 느껴집니다. 여백이 있는 새 탭을 먼저 만들고 창을 한 번만 옮기는 순서로 바꿔서, 정렬할 때 5번이던 크기 변경이 2번으로 줄었습니다.

### herdr의 버그를 우회합니다

herdr 0.9.5에서는 `pane move`로 창을 옮기면 자리는 새로 잡히는데, 안에서 실행 중인 프로그램에는 이전 크기가 전달됩니다([#5000](https://github.com/herdrdev/herdr/issues/5000)). 그래서 글이 이전 폭으로 계속 그려집니다.

`bin/lib.sh`의 `resync_sizes`가 창을 옮긴 뒤에 분할 비율을 같은 값으로 한 번 더 설정해서 크기를 다시 맞춥니다. herdr에서 이 문제가 고쳐지면 다음 순서로 제거합니다.

1. 릴리스 노트에서 #5000이 해결됐는지 확인합니다.
2. `resync_sizes` 호출을 주석 처리하고 `tests/test-lib.sh`가 통과하는지 확인합니다.
3. `lib.sh`의 함수와, 그 함수를 호출하는 `center-zoom.sh`, `join-pane-picker.sh`, `place-pane.sh`의 줄을 지웁니다.

## 테스트

테스트는 `migtest`라는 별도 세션에서만 실행합니다. 사용 중인 세션에는 영향을 주지 않습니다.

```sh
cp -R herdr-config/tests ~/.config/herdr/
(cd ~ && nohup herdr --session migtest server >/dev/null 2>&1 &)
for t in ~/.config/herdr/tests/test-*.sh; do sh "$t" || break; done
```

창 안의 프로그램에 전달되는 크기까지 검사하려면, 다른 터미널에서 `herdr --session migtest`로 접속한 상태에서 실행합니다.
