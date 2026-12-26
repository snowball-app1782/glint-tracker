#!/bin/sh
# Claude Code·Codex UserPromptSubmit hook(Antigravity는 glint-agy.sh가 부른다): 사용자가 마지막으로 맡긴 일을 로컬 캐시에 남긴다. glint-sync.sh가 다음 기록 때 카드에 싣는다.
# 이 hook의 stdout은 모델의 컨텍스트가 되므로 아무것도 출력하지 않는다. 항상 exit 0.
exec >/dev/null 2>&1
root=$(git -C "${CLAUDE_PROJECT_DIR:-$PWD}" rev-parse --show-toplevel) || exit 0
[ -d "${GLINT_CONTAINER:-$HOME/Library/Mobile Documents/iCloud~app~glint~todo/Documents}" ] || exit 0
id=$(printf %s "$root" | shasum | cut -c1-12)
# 첫 줄만, 160자까지 (cut -c는 글자 단위라 한글이 안 깨진다)
p=$(plutil -extract prompt raw -o - - | awk 'NF { sub(/^[[:space:]]+/, ""); sub(/[[:space:]]+$/, ""); print; exit }' | LC_ALL=en_US.UTF-8 cut -c1-160)
case $p in '' | /* | '<'* | 'Your claude.ai usage limit has reset'*) exit 0 ;; esac # 슬래시 명령·시스템 태그·한도 리셋 뒤 자동 프롬프트는 맡긴 일이 아니다
# "응"·"진행해" 같은 대답은 일을 맡긴 게 아니라 이전 값을 지킨다("결제 시트 추가"처럼 짧은 진짜 요청은 남긴다)
# shortcut: 대답 목록은 흔한 것만, 새어 나오는 대답이 보이면 목록에 더한다
w=$(printf %s "$p" | tr 'A-Z' 'a-z' | tr -d ' .,!~?')
case $w in
  [0-9]|[0-9][0-9]|[0-9]번|[0-9][0-9]번) exit 0 ;; # 번호 고르기("1", "2번", "1,2")는 대답이다
  응|ㅇㅇ|ㅇ|네|넵|예|좋아|좋아요|좋습니다|오케이|ㅇㅋ|진행|진행해|진행해줘|진행해주세요|계속|계속해|계속해줘|그래|그렇게해|그렇게해줘|ㄱㄱ|고|고고|해줘|해|응진행해|좋아진행해|고마워|감사|감사합니다|ok|okay|yes|yep|y|sure|go|continue|proceed|thanks|lgtm) exit 0 ;;
esac
dir="${GLINT_CACHE:-$HOME/Library/Caches/glint-tracker}"
# 2줄 = 맡긴 시각: 앱이 그 뒤로 커밋이 있었는지(= 아직 그 일을 하는 중인지) 판단한다
mkdir -p "$dir" && printf '%s\n%s\n' "$p" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$dir/$id.ask"
exit 0
