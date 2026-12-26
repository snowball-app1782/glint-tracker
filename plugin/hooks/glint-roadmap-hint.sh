#!/bin/sh
# Claude Code·Codex SessionStart hook(Antigravity는 glint-agy.sh가 부른다): 모델에게 계획서 체크박스를 체크하라고 알리고, 로드맵이 없으면 만들자고 제안하라고 알린다 (stdout = 세션 컨텍스트).
# 출력을 [ 나 { 로 시작하지 않는다: Codex가 JSON으로 읽으려다 버린다.
# 보조 기능이라 코딩 도구를 절대 방해하지 않는다: 항상 exit 0.
root=$(git -C "${CLAUDE_PROJECT_DIR:-$PWD}" rev-parse --show-toplevel 2>/dev/null) || exit 0
[ -d "${GLINT_CONTAINER:-$HOME/Library/Mobile Documents/iCloud~app~glint~todo/Documents}" ] || exit 0 # 앱 없으면 쓸모없는 안내
# 실행 스킬(subagent-driven-development 등)은 진행을 TodoWrite로만 관리해 계획서 체크박스가 0%에 머문다
cat <<'EOF'
glint-tracker: The Glint app reads this project's progress from the checkboxes in its plan files (PLAN.md, .planning/, docs/**/plans/) and ROADMAP.md. Whenever a step or task of such a plan is finished, tick its checkbox (- [ ] → - [x]) in the plan file as part of that same change, even when the work was tracked with todos or done by subagents. When a roadmap phase is finished, tick it in ROADMAP.md.
EOF
rm=; for f in "$root/ROADMAP.md" "$root/.planning/ROADMAP.md"; do [ -f "$f" ] && { rm=$f; break; }; done
if [ -n "$rm" ]; then
  # "끝나면 체크하라"는 안내만으로는 체크가 자주 빠진다(출시를 마친 뒤에도 '출시' 단계가 열려 있었다). 낡아 보이면 세션 첫머리에 대조하게 한다
  # 낡음 = 첫 열린 단계 뒤에 체크된 단계가 있다, 또는 커밋된 로드맵이 그 뒤 15커밋 동안 안 바뀌었다(이번 세션에 고친 중이면 제외)
  open=$(awk '/^[-*] \[ \] /{ if (!o) { o = $0; sub(/^[-*] \[ \] /, "", o); sub(/[[:space:]]*(→.*|\[.*)$/, "", o) } next }
    /^[-*] \[[xX]\] / && o != "" { late = 1 } END { if (o != "") print (late ? "!" : "") o }' "$rm")
  if [ -n "$open" ]; then
    why=
    case $open in '!'*) open=${open#!}; why="the phase \"$open\" is unchecked although a later phase is checked" ;; esac
    if [ -z "$why" ] && git -C "$root" diff --quiet HEAD -- "$rm" 2>/dev/null; then
      pc=$(git -C "$root" log -1 --format=%H -- "$rm")
      n=0; [ -n "$pc" ] && n=$(git -C "$root" rev-list --count "$pc..HEAD")
      [ "$n" -ge 15 ] && why="it has not changed in the last $n commits and its current phase is \"$open\""
    fi
    [ -n "$why" ] && printf '%s\n' "glint-tracker: ${rm#"$root"/} looks out of date: $why. Early in this session, before starting the user's task, compare its phases with the recent git log and tick (- [ ] → - [x]) the phases that are clearly finished. If it is unclear whether a phase is finished, ask the user in one line instead of guessing."
  fi
  exit 0
fi
# 로드맵 제안은 저장소마다 한 번만: 매 세션 묻는 건 사용자에게 관리 부담이다 (로드맵 없이도 카드는 자동 단서로 채워진다)
mark="${GLINT_CACHE:-$HOME/Library/Caches/glint-tracker}/$(printf %s "$root" | shasum | cut -c1-12).offered"
if [ -e "$mark" ]; then
  # 안내가 나갔어도 Claude가 실제로 제안했는지는 알 수 없다. 계획서가 낡아 진행률이 사라졌으면(glint-sync.sh가 표시) 한 번만 더 알린다
  [ -e "${mark%.offered}.stale" ] || exit 0
  mark="$mark-again"
  [ -e "$mark" ] && exit 0
  echo "glint-tracker: Glint currently shows no progress percentage for this project: its plan files are out of date (commits have moved on without them). Mention this reason when you make the offer below."
fi
mkdir -p "$(dirname "$mark")" 2>/dev/null && : > "$mark"
cat <<'EOF'
glint-tracker: This repository has no ROADMAP.md, so the Glint app can show only plan checkboxes for it, not the project's goal and phases.
At a natural moment early in this session (not in the middle of the user's task), offer once to draft one. If the user agrees, read the README and existing plans (PLAN.md, .planning/, docs/**/plans/), then write ROADMAP.md at the repository root in this format, in the user's language:

# <Project name>
<One paragraph: what this project is and what it is for.>

- [x] <Finished phase> → [plan](docs/plans/phase1.md)
- [ ] <Current phase> → [plan](path/to/its/plan.md)
- [ ] <Final goal, e.g. "Launch">

Top-level checkboxes are phases and the last one is the goal. The first unchecked phase is the current one; link its plan (path relative to ROADMAP.md) when one exists. Show the draft to the user before committing. If the user declines, do not bring it up again.
EOF
exit 0
