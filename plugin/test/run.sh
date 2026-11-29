#!/bin/sh
# glint-sync.sh 검증: 임시 저장소와 임시 컨테이너로 실행하고 JSON을 기대값과 비교한다.
set -u
here=$(cd "$(dirname "$0")" && pwd)
script="$here/../hooks/glint-sync.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0

# 저장소 하나에 스크립트를 돌려, id·시각을 뺀 JSON을 출력한다
run() { # $1 = 작업 디렉터리
  out="$tmp/c/Documents/Projects"
  rm -rf "$out"
  GLINT_CACHE="$tmp/cache" GLINT_CONTAINER="$tmp/c/Documents" CLAUDE_PROJECT_DIR="$1" sh "$script"
  [ $? -eq 0 ] || echo "EXIT-NONZERO"
  f=$(ls "$out"/*.json 2>/dev/null | head -1)
  [ -n "$f" ] || { echo "NO-FILE"; return; }
  # plutil은 null을 거부해서(plist에 null이 없다) 못 쓴다. 테스트 전용이라 python3로 검사
  python3 -I -c 'import json, sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$f" 2>/dev/null || echo "INVALID-JSON"
  sed -E 's/"id":"[0-9a-f]{12}"/"id":ID/; s/"updatedAt":"[0-9T:Z-]{20}"/"updatedAt":T/' "$f"
}
check() { # $1 = 이름, $2 = 기대값, $3 = 실제값
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; echo "  want: $2"; echo "  got:  $3"; fail=1; fi
}
repo() { mkdir -p "$tmp/$1" && git -C "$tmp/$1" init -q && echo "$tmp/$1"; }

mkdir -p "$tmp/c/Documents"

r=$(repo plan)
mkdir -p "$r/docs/superpowers/plans"
cat > "$r/docs/superpowers/plans/p.md" <<'EOF'
# Plan
### Task 1: Setup
- [x] **Step 1: a**
### Task 2: "Quote" \ path
- [ ] **Step 1: b**
- [ ] c
EOF
check "plan" '{"schema":1,"id":ID,"name":"plan","about":null,"phases":null,"tasks":[{"name":"Task 1: Setup","done":1,"total":1},{"name":"Task 2: \"Quote\" \\ path","done":0,"total":2}],"progress":{"done":1,"total":3},"section":"Task 2: \"Quote\" \\ path","next":"Step 1: b","startedAt":null,"updatedAt":T}' "$(run "$r")"

r=$(repo none)
check "no plan" '{"schema":1,"id":ID,"name":"none","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T}' "$(run "$r")"

r=$(repo alldone)
printf -- '- [x] a\n- [X] b\n' > "$r/PLAN.md"
check "all done" '{"schema":1,"id":ID,"name":"alldone","about":null,"phases":null,"tasks":[],"progress":{"done":2,"total":2},"section":null,"next":null,"startedAt":null,"updatedAt":T}' "$(run "$r")"

r=$(repo newest)
printf -- '- [ ] old\n' > "$r/PLAN.md"; touch -t 202601010000 "$r/PLAN.md"
mkdir -p "$r/.planning/phase1"; printf -- '## Wave 1\n- [ ] new\n' > "$r/.planning/phase1/PLAN.md"
check "newest wins" '{"schema":1,"id":ID,"name":"newest","about":null,"phases":null,"tasks":[{"name":"Wave 1","done":0,"total":1}],"progress":{"done":0,"total":1},"section":"Wave 1","next":"new","startedAt":null,"updatedAt":T}' "$(run "$r")"

r=$(repo fence)
printf -- '## Real\n- [ ] real\n```md\n### Fake\n- [x] fake\n```\n' > "$r/PLAN.md"
check "code fence ignored" '{"schema":1,"id":ID,"name":"fence","about":null,"phases":null,"tasks":[{"name":"Real","done":0,"total":1}],"progress":{"done":0,"total":1},"section":"Real","next":"real","startedAt":null,"updatedAt":T}' "$(run "$r")"

r=$(repo subdir); mkdir -p "$r/src"; printf -- '- [ ] x\n' > "$r/PLAN.md"
check "subdir cwd" '{"schema":1,"id":ID,"name":"subdir","about":null,"phases":null,"tasks":[],"progress":{"done":0,"total":1},"section":null,"next":"x","startedAt":null,"updatedAt":T}' "$(run "$r/src")"

# 로드맵: 링크된 계획서가 더 최근 계획서보다 우선, 하위 항목·코드 블록 무시, 앵커 제거
r=$(repo roadmap)
mkdir -p "$r/docs/plans"
cat > "$r/ROADMAP.md" <<'EOF'
# Demo
A demo app.
Second line.

- [x] Phase A → [plan](docs/plans/a.md)
- [ ] **Phase B** → [plan](docs/plans/b.md#top)
  - [ ] sub item
```md
- [ ] fake phase
```
- [ ] Ship
EOF
cat > "$r/docs/plans/b.md" <<'EOF'
- [x] pre
## Task 1: One
- [x] a
## Notes
## Task 2: Two
- [ ] b
- [x] c
EOF
touch -t 202601010000 "$r/docs/plans/b.md"
printf -- '- [ ] stale\n' > "$r/docs/plans/a.md"
check "roadmap" '{"schema":1,"id":ID,"name":"roadmap","about":"A demo app. Second line.","phases":[{"name":"Phase A","done":true},{"name":"Phase B","done":false},{"name":"Ship","done":false}],"tasks":[{"name":"Task 1: One","done":1,"total":1},{"name":"Task 2: Two","done":1,"total":2}],"progress":{"done":3,"total":4},"section":"Task 2: Two","next":"b","startedAt":null,"updatedAt":T}' "$(run "$r")"

# .planning/ROADMAP.md(GSD) + 현재 단계에 링크 없음: 다른 계획서가 있어도 쓰지 않는다
r=$(repo roadmapnolink)
mkdir -p "$r/.planning"
printf -- '- [x] A\n- [ ] B\n' > "$r/.planning/ROADMAP.md"
printf -- '- [ ] other\n' > "$r/PLAN.md"
check "roadmap no link" '{"schema":1,"id":ID,"name":"roadmapnolink","about":null,"phases":[{"name":"A","done":true},{"name":"B","done":false}],"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T}' "$(run "$r")"

r=$(repo roadmapmissing)
printf -- '- [ ] A → [p](nope.md)\n- [ ] B [site](https://x.io/p.md)\n' > "$r/ROADMAP.md"
check "roadmap missing link target" '{"schema":1,"id":ID,"name":"roadmapmissing","about":null,"phases":[{"name":"A","done":false},{"name":"B","done":false}],"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T}' "$(run "$r")"

r=$(repo roadmapurl)
printf -- '- [ ] A [site](https://x.io/p.md)\n' > "$r/ROADMAP.md"
check "roadmap url link" '{"schema":1,"id":ID,"name":"roadmapurl","about":null,"phases":[{"name":"A","done":false}],"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T}' "$(run "$r")"

r=$(repo roadmapdone)
printf -- '- [x] A → [p](p.md)\n' > "$r/ROADMAP.md"
printf -- '- [ ] x\n' > "$r/p.md"
check "roadmap all done" '{"schema":1,"id":ID,"name":"roadmapdone","about":null,"phases":[{"name":"A","done":true}],"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T}' "$(run "$r")"

# 단계가 0개면 로드맵 없음으로 취급(기존 규칙, about도 null)
r=$(repo roadmapempty)
printf -- '# T\nAbout\n' > "$r/ROADMAP.md"
printf -- '- [ ] x\n' > "$r/PLAN.md"
check "roadmap without phases" '{"schema":1,"id":ID,"name":"roadmapempty","about":null,"phases":null,"tasks":[],"progress":{"done":0,"total":1},"section":null,"next":"x","startedAt":null,"updatedAt":T}' "$(run "$r")"

# 시작일 = 첫 커밋 시각(UTC). 뒤 커밋이 더 있어도 첫 커밋
r=$(repo started)
GIT_COMMITTER_DATE='2026-01-02T03:04:05Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m first
GIT_COMMITTER_DATE='2026-03-04T05:06:07Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m second
check "started at first commit" '{"schema":1,"id":ID,"name":"started","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":"2026-01-02T03:04:05Z","updatedAt":T}' "$(run "$r")"

# 중첩 코드 블록: 백틱 4개 안의 ```md 줄은 닫는 줄이 아니다
r=$(repo nestedfence)
cat > "$r/PLAN.md" <<'EOF'
## Real
- [ ] real
````md
```md
# Fake
- [x] fake
```
- [x] still fake
````
EOF
check "nested code fence" '{"schema":1,"id":ID,"name":"nestedfence","about":null,"phases":null,"tasks":[{"name":"Real","done":0,"total":1}],"progress":{"done":0,"total":1},"section":"Real","next":"real","startedAt":null,"updatedAt":T}' "$(run "$r")"

# 링크만 있는 단계: 링크를 지우면 이름이 비므로 첫 링크 텍스트를 쓴다
r=$(repo linkonly)
printf -- '- [ ] [Phase 1: Foo](p.md)\n' > "$r/ROADMAP.md"
printf -- '- [ ] x\n' > "$r/p.md"
check "link-only phase name" '{"schema":1,"id":ID,"name":"linkonly","about":null,"phases":[{"name":"Phase 1: Foo","done":false}],"tasks":[],"progress":{"done":0,"total":1},"section":null,"next":"x","startedAt":null,"updatedAt":T}' "$(run "$r")"

# 링크 대상에 공백과 앵커
r=$(repo spacelink)
printf -- '- [ ] A → [p](my plan.md#top)\n' > "$r/ROADMAP.md"
printf -- '## T\n- [ ] x\n' > "$r/my plan.md"
check "link target with space" '{"schema":1,"id":ID,"name":"spacelink","about":null,"phases":[{"name":"A","done":false}],"tasks":[{"name":"T","done":0,"total":1}],"progress":{"done":0,"total":1},"section":"T","next":"x","startedAt":null,"updatedAt":T}' "$(run "$r")"

# CRLF 로드맵·계획서
r=$(repo crlf)
printf '# R\r\nIntro\r\n\r\n- [ ] A → [p](p.md)\r\n' > "$r/ROADMAP.md"
printf '## T\r\n- [x] y\r\n- [ ] z\r\n' > "$r/p.md"
check "crlf" '{"schema":1,"id":ID,"name":"crlf","about":"Intro","phases":[{"name":"A","done":false}],"tasks":[{"name":"T","done":1,"total":2}],"progress":{"done":1,"total":2},"section":"T","next":"z","startedAt":null,"updatedAt":T}' "$(run "$r")"

# 시작일 캐시: 첫 커밋을 바꿔도 캐시가 있으면 처음 값, 캐시를 지우면 새 값
r=$(repo cached)
GIT_COMMITTER_DATE='2026-01-02T03:04:05Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m first
rm -rf "$tmp/cache"
c1=$(run "$r")
GIT_COMMITTER_DATE='2026-05-06T07:08:09Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --amend --allow-empty --no-edit
c2=$(run "$r")
rm -rf "$tmp/cache"
c3=$(run "$r")
check "started cache first" '{"schema":1,"id":ID,"name":"cached","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":"2026-01-02T03:04:05Z","updatedAt":T}' "$c1"
check "started cache hit" "$c1" "$c2"
check "started cache cleared" '{"schema":1,"id":ID,"name":"cached","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":"2026-05-06T07:08:09Z","updatedAt":T}' "$c3"

# 깨진 시작일 캐시는 무시하고 다시 계산 (JSON이 깨지면 앱이 카드를 버린다)
r=$(repo badcache)
GIT_COMMITTER_DATE='2026-02-03T04:05:06Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m first
rm -rf "$tmp/cache"
run "$r" > /dev/null
for f in "$tmp"/cache/*.started; do printf garbage > "$f"; done
check "corrupt started cache" '{"schema":1,"id":ID,"name":"badcache","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":"2026-02-03T04:05:06Z","updatedAt":T}' "$(run "$r")"

mkdir -p "$tmp/notgit"
check "not git" 'NO-FILE' "$(run "$tmp/notgit")"

r=$(repo nocontainer)
out=$(GLINT_CACHE="$tmp/cache" GLINT_CONTAINER="$tmp/missing" CLAUDE_PROJECT_DIR="$r" sh "$script"; echo "exit=$?")
check "no container" 'exit=0' "$out"
check "no container dir" 'absent' "$([ -e "$tmp/missing" ] && echo present || echo absent)"

# 로드맵 안내 (SessionStart): 로드맵 없는 저장소에서만 출력
hint="$here/../hooks/glint-roadmap-hint.sh"
hrun() { GLINT_CONTAINER="$2" CLAUDE_PROJECT_DIR="$1" sh "$hint"; echo "exit=$?"; }
mkdir -p "$tmp/hc"
r=$(repo hintnone)
check "hint no roadmap" 'yes' "$(hrun "$r" "$tmp/hc" | grep -q 'no ROADMAP.md' && echo yes)"
r=$(repo hintroot); touch "$r/ROADMAP.md"
check "hint root roadmap" 'exit=0' "$(hrun "$r" "$tmp/hc")"
r=$(repo hintplanning); mkdir -p "$r/.planning"; touch "$r/.planning/ROADMAP.md"
check "hint planning roadmap" 'exit=0' "$(hrun "$r" "$tmp/hc")"
check "hint not git" 'exit=0' "$(hrun "$tmp/notgit" "$tmp/hc")"
check "hint no container" 'exit=0' "$(hrun "$(repo hintnoapp)" "$tmp/missing")"

exit $fail
