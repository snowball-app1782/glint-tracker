#!/bin/sh
# Claude Code SessionStart hook: 로드맵이 없는 프로젝트면 Claude에게 만들자고 제안하라고 알린다 (stdout = 세션 컨텍스트).
# 보조 기능이라 Claude Code를 절대 방해하지 않는다: 항상 exit 0.
root=$(git -C "${CLAUDE_PROJECT_DIR:-$PWD}" rev-parse --show-toplevel 2>/dev/null) || exit 0
[ -d "${GLINT_CONTAINER:-$HOME/Library/Mobile Documents/iCloud~app~glint~todo/Documents}" ] || exit 0 # 앱 없으면 쓸모없는 안내
[ -f "$root/ROADMAP.md" ] || [ -f "$root/.planning/ROADMAP.md" ] && exit 0
# shortcut: 거절해도 다음 세션에 다시 안내된다, 불만이 나오면 프로젝트별 끄기 표식 추가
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
