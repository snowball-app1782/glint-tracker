#!/bin/sh
# Claude Code SessionStart hook: Claude에게 계획서 체크박스를 체크하라고 알리고, 로드맵이 없으면 만들자고 제안하라고 알린다 (stdout = 세션 컨텍스트).
# 보조 기능이라 Claude Code를 절대 방해하지 않는다: 항상 exit 0.
root=$(git -C "${CLAUDE_PROJECT_DIR:-$PWD}" rev-parse --show-toplevel 2>/dev/null) || exit 0
[ -d "${GLINT_CONTAINER:-$HOME/Library/Mobile Documents/iCloud~app~glint~todo/Documents}" ] || exit 0 # 앱 없으면 쓸모없는 안내
# 실행 스킬(subagent-driven-development 등)은 진행을 TodoWrite로만 관리해 계획서 체크박스가 0%에 머문다
cat <<'EOF'
[glint-tracker] The Glint app reads this project's progress from the checkboxes in its plan files (PLAN.md, .planning/, docs/**/plans/) and ROADMAP.md. Whenever a step or task of such a plan is finished, tick its checkbox (- [ ] → - [x]) in the plan file as part of that same change, even when the work was tracked with todos or done by subagents. When a roadmap phase is finished, tick it in ROADMAP.md.
EOF
[ -f "$root/ROADMAP.md" ] || [ -f "$root/.planning/ROADMAP.md" ] && exit 0
# 로드맵 제안은 저장소마다 한 번만: 매 세션 묻는 건 사용자에게 관리 부담이다 (로드맵 없이도 카드는 자동 단서로 채워진다)
mark="${GLINT_CACHE:-$HOME/Library/Caches/glint-tracker}/$(printf %s "$root" | shasum | cut -c1-12).offered"
[ -e "$mark" ] && exit 0
mkdir -p "$(dirname "$mark")" 2>/dev/null && : > "$mark"
cat <<'EOF'
[glint-tracker] This repository has no ROADMAP.md, so the Glint app can show only plan checkboxes for it, not the project's goal and phases.
At a natural moment early in this session (not in the middle of the user's task), offer once to draft one. If the user agrees, read the README and existing plans (PLAN.md, .planning/, docs/**/plans/), then write ROADMAP.md at the repository root in this format, in the user's language:

# <Project name>
<One paragraph: what this project is and what it is for.>

- [x] <Finished phase> → [plan](docs/plans/phase1.md)
- [ ] <Current phase> → [plan](path/to/its/plan.md)
- [ ] <Final goal, e.g. "Launch">

Top-level checkboxes are phases and the last one is the goal. The first unchecked phase is the current one; link its plan (path relative to ROADMAP.md) when one exists. Show the draft to the user before committing. If the user declines, do not bring it up again.
EOF
exit 0
