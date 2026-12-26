#!/bin/sh
# Antigravity(agy) hook 어댑터: agy의 입출력 형식을 바꿔 같은 스크립트를 부른다. $1 = start | ask | stop
# agy는 stdout을 JSON으로만 읽으므로 어떤 경우에도 JSON 하나를 출력하고 exit 0.
out='{}'
trap 'printf "%s\n" "$out"; exit 0' EXIT
exec 2>/dev/null
# Claude Code가 도구로 띄운 agy(교차 검토 등)는 사용자가 맡긴 일이 아니다: 카드의 요청·답변을 덮지 않게 건너뛴다
[ -z "${CLAUDECODE:-}" ] || exit 0
here=$(cd "$(dirname "$0")" && pwd) || exit 0
in=$(cat)
get() { printf %s "$in" | plutil -extract "$1" raw -o - -; }
# 하위 에이전트의 대화도 건너뛴다
top=$(get rootConversationId) && [ "$top" != "$(get conversationId)" ] && exit 0
# hook은 플러그인 폴더에서 실행되므로 저장소 위치는 입력에서 읽는다
CLAUDE_PROJECT_DIR=$(get cwd) || exit 0
export CLAUDE_PROJECT_DIR

case $1 in
start)
  hint=$(sh "$here/glint-roadmap-hint.sh" | awk '{ gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, "\\t"); printf "%s%s", (NR > 1 ? "\\n" : ""), $0 }')
  [ -n "$hint" ] && out="{\"injectSteps\":[{\"systemMessage\":{\"systemMessage\":\"$hint\"}}]}"
  ;;
ask)
  # PreInvocation은 모델을 부를 때마다 온다: 턴의 첫 호출만 맡긴 시각이다
  [ "$(get invocationNum)" = 0 ] || exit 0
  printf %s "$in" | sed 's/"lastUserInput":/"prompt":/' | sh "$here/glint-ask.sh"
  ;;
stop)
  # agy의 Stop 입력에는 답변이 없다: 대화 기록에서 이번 턴(마지막 사용자 입력 뒤)의 마지막 답변 줄을 찾는다
  line=$(awk '/"type":"USER_INPUT"/ { l = "" } /"type":"PLANNER_RESPONSE"/ && /"content":/ { l = $0 } END { print l }' "$(get transcriptPath)")
  GLINT_AGENT=Antigravity GLINT_REPLY=$(printf %s "$line" | plutil -extract content raw -o - -) sh "$here/glint-sync.sh" < /dev/null
  ;;
esac
exit 0
