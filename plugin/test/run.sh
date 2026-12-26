#!/bin/sh
# glint-sync.sh 검증: 임시 저장소와 임시 컨테이너로 실행하고 JSON을 기대값과 비교한다.
set -u
here=$(cd "$(dirname "$0")" && pwd)
script="$here/../hooks/glint-sync.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0

# 저장소 하나에 스크립트를 돌려, id·시각을 뺀 JSON을 출력한다
run() { # $1 = 작업 디렉터리, $2 = Stop hook 입력 JSON 파일(없으면 빈 입력)
  out="$tmp/c/Documents/Projects"
  rm -rf "$out"
  GLINT_CACHE="$tmp/cache" GLINT_CONTAINER="$tmp/c/Documents" CLAUDE_PROJECT_DIR="$1" sh "$script" < "${2:-/dev/null}"
  [ $? -eq 0 ] || echo "EXIT-NONZERO"
  f=$(ls "$out"/*.json 2>/dev/null | head -1)
  [ -n "$f" ] || { echo "NO-FILE"; return; }
  # plutil은 null을 거부해서(plist에 null이 없다) 못 쓴다. 테스트 전용이라 python3로 검사
  python3 -I -c 'import json, sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$f" 2>/dev/null || echo "INVALID-JSON"
  # dirty(커밋 안 한 변경)와 agent(답한 도구)는 빼고, 전용 케이스에서 파일을 직접 본다
  sed -E 's/"id":"[0-9a-f]{12}"/"id":ID/; s/"(updatedAt|askedAt)":"[0-9T:Z-]{20}"/"\1":T/g; s/"dirty":(null|\{[^}]*\}),//; s/"agent":(null|"[^"]*"),//' "$f"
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
check "plan" '{"schema":1,"id":ID,"name":"plan","about":null,"phases":null,"tasks":[{"name":"Task 1: Setup","done":1,"total":1},{"name":"Task 2: \"Quote\" \\ path","done":0,"total":2}],"progress":{"done":1,"total":3},"section":"Task 2: \"Quote\" \\ path","next":"Step 1: b","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

# 로드맵이 없으면 계획서의 **Goal:** 줄이 목표가 된다 (코드 블록 안의 것은 무시)
r=$(repo goal)
printf -- '```\n**Goal:** fake\n```\n**Goal:** Make a "card" app.\n## T\n- [ ] x\n' > "$r/PLAN.md"
check "goal from plan" '{"schema":1,"id":ID,"name":"goal","about":"Make a \"card\" app.","phases":null,"tasks":[{"name":"T","done":0,"total":1}],"progress":{"done":0,"total":1},"section":"T","next":"x","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

r=$(repo none)
check "no plan" '{"schema":1,"id":ID,"name":"none","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

r=$(repo alldone)
printf -- '- [x] a\n- [X] b\n' > "$r/PLAN.md"
check "all done" '{"schema":1,"id":ID,"name":"alldone","about":null,"phases":null,"tasks":[],"progress":{"done":2,"total":2},"section":null,"next":null,"startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

r=$(repo newest)
printf -- '- [ ] old\n' > "$r/PLAN.md"; touch -t 202601010000 "$r/PLAN.md"
mkdir -p "$r/.planning/phase1"; printf -- '## Wave 1\n- [ ] new\n' > "$r/.planning/phase1/PLAN.md"
check "newest wins" '{"schema":1,"id":ID,"name":"newest","about":null,"phases":null,"tasks":[{"name":"Wave 1","done":0,"total":1}],"progress":{"done":0,"total":1},"section":"Wave 1","next":"new","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

r=$(repo fence)
printf -- '## Real\n- [ ] real\n```md\n### Fake\n- [x] fake\n```\n' > "$r/PLAN.md"
check "code fence ignored" '{"schema":1,"id":ID,"name":"fence","about":null,"phases":null,"tasks":[{"name":"Real","done":0,"total":1}],"progress":{"done":0,"total":1},"section":"Real","next":"real","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

r=$(repo subdir); mkdir -p "$r/src"; printf -- '- [ ] x\n' > "$r/PLAN.md"
check "subdir cwd" '{"schema":1,"id":ID,"name":"subdir","about":null,"phases":null,"tasks":[],"progress":{"done":0,"total":1},"section":null,"next":"x","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r/src")"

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
check "roadmap" '{"schema":1,"id":ID,"name":"roadmap","about":"A demo app. Second line.","phases":[{"name":"Phase A","done":true},{"name":"Phase B","done":false},{"name":"Ship","done":false}],"tasks":[{"name":"Task 1: One","done":1,"total":1},{"name":"Task 2: Two","done":1,"total":2}],"progress":{"done":3,"total":4},"section":"Task 2: Two","next":"b","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

# .planning/ROADMAP.md(GSD) + 현재 단계에 링크 없음: 다른 계획서가 있어도 쓰지 않는다
r=$(repo roadmapnolink)
mkdir -p "$r/.planning"
printf -- '- [x] A\n- [ ] B\n' > "$r/.planning/ROADMAP.md"
printf -- '- [ ] other\n' > "$r/PLAN.md"
check "roadmap no link" '{"schema":1,"id":ID,"name":"roadmapnolink","about":null,"phases":[{"name":"A","done":true},{"name":"B","done":false}],"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

r=$(repo roadmapmissing)
printf -- '- [ ] A → [p](nope.md)\n- [ ] B [site](https://x.io/p.md)\n' > "$r/ROADMAP.md"
check "roadmap missing link target" '{"schema":1,"id":ID,"name":"roadmapmissing","about":null,"phases":[{"name":"A","done":false},{"name":"B","done":false}],"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

r=$(repo roadmapurl)
printf -- '- [ ] A [site](https://x.io/p.md)\n' > "$r/ROADMAP.md"
check "roadmap url link" '{"schema":1,"id":ID,"name":"roadmapurl","about":null,"phases":[{"name":"A","done":false}],"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

r=$(repo roadmapdone)
printf -- '- [x] A → [p](p.md)\n' > "$r/ROADMAP.md"
printf -- '- [ ] x\n' > "$r/p.md"
check "roadmap all done" '{"schema":1,"id":ID,"name":"roadmapdone","about":null,"phases":[{"name":"A","done":true}],"tasks":null,"progress":null,"section":null,"next":null,"startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

# 단계가 0개면 로드맵 없음으로 취급(기존 규칙, about도 null)
r=$(repo roadmapempty)
printf -- '# T\nAbout\n' > "$r/ROADMAP.md"
printf -- '- [ ] x\n' > "$r/PLAN.md"
check "roadmap without phases" '{"schema":1,"id":ID,"name":"roadmapempty","about":null,"phases":null,"tasks":[],"progress":{"done":0,"total":1},"section":null,"next":"x","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

# 시작일 = 첫 커밋 시각(UTC). 뒤 커밋이 더 있어도 첫 커밋
r=$(repo started)
GIT_COMMITTER_DATE='2026-01-02T03:04:05Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m first
GIT_COMMITTER_DATE='2026-03-04T05:06:07Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m second
check "started at first commit" '{"schema":1,"id":ID,"name":"started","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":"2026-01-02T03:04:05Z","updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":[{"at":"2026-03-04T05:06:07Z","subject":"second"},{"at":"2026-01-02T03:04:05Z","subject":"first"}]}' "$(run "$r")"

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
check "nested code fence" '{"schema":1,"id":ID,"name":"nestedfence","about":null,"phases":null,"tasks":[{"name":"Real","done":0,"total":1}],"progress":{"done":0,"total":1},"section":"Real","next":"real","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

# 링크만 있는 단계: 링크를 지우면 이름이 비므로 첫 링크 텍스트를 쓴다
r=$(repo linkonly)
printf -- '- [ ] [Phase 1: Foo](p.md)\n' > "$r/ROADMAP.md"
printf -- '- [ ] x\n' > "$r/p.md"
check "link-only phase name" '{"schema":1,"id":ID,"name":"linkonly","about":null,"phases":[{"name":"Phase 1: Foo","done":false}],"tasks":[],"progress":{"done":0,"total":1},"section":null,"next":"x","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

# 링크 대상에 공백과 앵커
r=$(repo spacelink)
printf -- '- [ ] A → [p](my plan.md#top)\n' > "$r/ROADMAP.md"
printf -- '## T\n- [ ] x\n' > "$r/my plan.md"
check "link target with space" '{"schema":1,"id":ID,"name":"spacelink","about":null,"phases":[{"name":"A","done":false}],"tasks":[{"name":"T","done":0,"total":1}],"progress":{"done":0,"total":1},"section":"T","next":"x","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

# CRLF 로드맵·계획서
r=$(repo crlf)
printf '# R\r\nIntro\r\n\r\n- [ ] A → [p](p.md)\r\n' > "$r/ROADMAP.md"
printf '## T\r\n- [x] y\r\n- [ ] z\r\n' > "$r/p.md"
check "crlf" '{"schema":1,"id":ID,"name":"crlf","about":"Intro","phases":[{"name":"A","done":false}],"tasks":[{"name":"T","done":1,"total":2}],"progress":{"done":1,"total":2},"section":"T","next":"z","startedAt":null,"updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":null}' "$(run "$r")"

# 시작일 캐시: 첫 커밋을 바꿔도 캐시가 있으면 처음 값, 캐시를 지우면 새 값
r=$(repo cached)
GIT_COMMITTER_DATE='2026-01-02T03:04:05Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m first
rm -rf "$tmp/cache"
c1=$(run "$r")
GIT_COMMITTER_DATE='2026-05-06T07:08:09Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --amend --allow-empty --no-edit
c2=$(run "$r")
rm -rf "$tmp/cache"
c3=$(run "$r")
check "started cache first" '{"schema":1,"id":ID,"name":"cached","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":"2026-01-02T03:04:05Z","updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":[{"at":"2026-01-02T03:04:05Z","subject":"first"}]}' "$c1"
check "started cache hit" "${c1%%,\"commits\"*}" "${c2%%,\"commits\"*}" # 커밋 시각은 amend로 바뀐다
check "started cache cleared" '{"schema":1,"id":ID,"name":"cached","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":"2026-05-06T07:08:09Z","updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":[{"at":"2026-05-06T07:08:09Z","subject":"first"}]}' "$c3"

# 깨진 시작일 캐시는 무시하고 다시 계산 (JSON이 깨지면 앱이 카드를 버린다)
r=$(repo badcache)
GIT_COMMITTER_DATE='2026-02-03T04:05:06Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m first
rm -rf "$tmp/cache"
run "$r" > /dev/null
for f in "$tmp"/cache/*.started; do printf garbage > "$f"; done
check "corrupt started cache" '{"schema":1,"id":ID,"name":"badcache","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":"2026-02-03T04:05:06Z","updatedAt":T,"lastAsk":null,"askedAt":null,"lastReply":null,"waiting":null,"commits":[{"at":"2026-02-03T04:05:06Z","subject":"first"}]}' "$(run "$r")"

# 자동 단서: 맡긴 일(UserPromptSubmit) + Claude의 마지막 답변 첫 줄 + 질문으로 끝났으면 그 질문 + 최근 커밋
ask="$here/../hooks/glint-ask.sh"
arun() { printf '%s' "$2" | GLINT_CACHE="$tmp/cache" GLINT_CONTAINER="$tmp/c/Documents" CLAUDE_PROJECT_DIR="$1" sh "$ask"; echo "exit=$?"; }
rm -rf "$tmp/cache"
r=$(repo cues)
GIT_COMMITTER_DATE='2026-02-03T04:05:06Z' git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'fix: "자모" 분리'
check "ask silent" 'exit=0' "$(arun "$r" '{"prompt":"한글 자모가 갈라지는 문제 고쳐줘\n두 번째 줄"}')"
arun "$r" '{"prompt":"응 진행해"}' > /dev/null    # 짧은 대답은 맡긴 일이 아니다
arun "$r" '{"prompt":"/review the last commit"}' > /dev/null # 슬래시 명령도
cat > "$tmp/stop.json" <<'EOF'
{"session_id":"s","stop_hook_active":false,"background_tasks":null,"last_assistant_message":"## 결과\n```sh\nfake line\n```\n- **빌드 5**를 [올렸습니다](https://x.io).\n\n`★ Insight ─────`\n- 설명\n`─────`\n실기기에서 확인해 주실래요?"}
EOF
want='{"schema":1,"id":ID,"name":"cues","about":null,"phases":null,"tasks":null,"progress":null,"section":null,"next":null,"startedAt":"2026-02-03T04:05:06Z","updatedAt":T,"lastAsk":"한글 자모가 갈라지는 문제 고쳐줘","askedAt":T,"lastReply":"빌드 5를 올렸습니다.","waiting":"실기기에서 확인해 주실래요?","commits":[{"at":"2026-02-03T04:05:06Z","subject":"fix: \"자모\" 분리"}]}'
check "cues" "$want" "$(run "$r" "$tmp/stop.json")"
check "cues kept without input" "$want" "$(run "$r")" # 수동 실행·빈 답변은 지난 단서를 지운다면 카드가 비어 버린다
printf '%s' '{"last_assistant_message":"```sh\nls\n```"}' > "$tmp/stopcode.json" # 글 줄 없는 답변: 결론은 두고 지난 질문만 지운다
check "code-only reply clears waiting" '"lastReply":"빌드 5를 올렸습니다.","waiting":null' "$(run "$r" "$tmp/stopcode.json" | grep -o '"lastReply":[^,]*,"waiting":[^,]*')"
printf '%s' '{"last_assistant_message":"끝났습니다."}' > "$tmp/stop2.json"
check "no question clears waiting" '"lastReply":"끝났습니다.","waiting":null' "$(run "$r" "$tmp/stop2.json" | grep -o '"lastReply":[^,]*,"waiting":[^,]*')"
# 긴 한글 답변은 글자 단위로 160자에서 잘린다 (바이트로 자르면 UTF-8이 깨져 앱이 파일을 버린다)
long=$(awk 'BEGIN { for (i = 0; i < 200; i++) printf "가" }')
printf '{"last_assistant_message":"%s"}' "$long" > "$tmp/stop3.json"
got=$(run "$r" "$tmp/stop3.json")
check "long reply valid json" 'valid' "$(case $got in (*INVALID-JSON*) echo invalid ;; (*) echo valid ;; esac)"
check "long reply 160 chars" '160' "$(echo "$got" | sed -E 's/.*"lastReply":"([^"]*)".*/\1/' | tr -d '\n' | LC_ALL=en_US.UTF-8 wc -m | tr -d ' ')"

# 커밋 안 한 변경: 개수 + 첫 파일 이름(경로 빼고, 한글 이름은 따옴표·이스케이프 없이). 깨끗하면 null
r=$(repo dirty)
git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m first
mkdir -p "$r/a"; printf x > "$r/a/한글 파일.txt"; printf y > "$r/b.txt"; touch -t 202601010000 "$r/b.txt"
run "$r" > /dev/null
check "dirty newest file" '"dirty":{"count":2,"file":"한글 파일.txt"}' "$(grep -o '"dirty":[^}]*}' "$tmp/c/Documents/Projects/"*.json)" # 새 폴더 안도 파일 단위
git -C "$r" add -A
run "$r" > /dev/null
check "dirty staged unicode" '"dirty":{"count":2,"file":"한글 파일.txt"}' "$(grep -o '"dirty":[^}]*}' "$tmp/c/Documents/Projects/"*.json)"
git -C "$r" -c user.name=t -c user.email=t@t commit -q -m files
run "$r" > /dev/null
check "clean" '"dirty":null' "$(grep -o '"dirty":null' "$tmp/c/Documents/Projects/"*.json)"

# 다 체크된 계획서 뒤로 커밋이 더 있으면 진행률 근거에서 뺀다('다 끝남'으로 아카이브되지 않게). 마지막 커밋에 계획서가 있으면 그대로
r=$(repo staleplan)
printf -- '**Goal:** Old goal\n- [x] a\n' > "$r/PLAN.md"
git -C "$r" add -A; git -C "$r" -c user.name=t -c user.email=t@t commit -q -m plan
check "finished plan in last commit" '"about":"Old goal","phases":null,"tasks":[],"progress":{"done":1,"total":1}' "$(run "$r" | grep -o '"about".*"progress":{[^}]*}')"
git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m polish
check "finished plan passed by commits" '"about":null,"phases":null,"tasks":null,"progress":null' "$(run "$r" | grep -o '"about".*"progress":null')"
# 덜 체크된 계획서는 커밋이 15개 쌓이기 전까지 근거로 쓴다
r=$(repo oldplan)
printf -- '- [x] a\n- [ ] b\n' > "$r/PLAN.md"
git -C "$r" add -A; git -C "$r" -c user.name=t -c user.email=t@t commit -q -m plan
i=0; while [ $i -lt 14 ]; do git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "w$i"; i=$((i + 1)); done
check "unfinished plan 14 behind" '"progress":{"done":1,"total":2}' "$(run "$r" | grep -o '"progress":{[^}]*}')"
git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m w14
check "unfinished plan 15 behind" '"progress":null' "$(run "$r" | grep -o '"progress":null')"

# 답변의 결론 줄 = 첫 줄. 실제 답변 16개 모두 첫 줄이 결론, 마지막 줄은 "확인하지 않은 것"·"주의할 점" 같은 단서였다(2026-12-12)
printf '%s' '{"last_assistant_message":"빌드 5를 올렸고 심사에 제출했습니다.\n\n- 문구는 3개 언어로 넣었습니다.\n\n확인하지 않은 것: 실기기 설치."}' > "$tmp/stop4.json"
check "reply conclusion line" '"lastReply":"빌드 5를 올렸고 심사에 제출했습니다.","waiting":null' "$(run "$(repo concl)" "$tmp/stop4.json" | grep -o '"lastReply":[^,]*,"waiting":[^,]*')"
# 질문 한 줄뿐인 답변: 결론은 비우고 질문만
printf '%s' '{"last_assistant_message":"어느 쪽으로 할까요?"}' > "$tmp/stop5.json"
check "question-only reply" '"lastReply":null,"waiting":"어느 쪽으로 할까요?"' "$(run "$(repo qonly)" "$tmp/stop5.json" | grep -o '"lastReply":[^,]*,"waiting":[^,]*')"
# 번호 고르기("1", "2번")와 한도 리셋 뒤 자동으로 들어오는 프롬프트는 맡긴 일이 아니다
r=$(repo pick)
arun "$r" '{"prompt":"메뉴 막대 아이콘 바꿔줘"}' > /dev/null
arun "$r" '{"prompt":"1"}' > /dev/null
arun "$r" '{"prompt":"2번"}' > /dev/null
arun "$r" '{"prompt":"Your claude.ai usage limit has reset. Continue the task you were working on when the limit was reached; do not repeat work that is already complete."}' > /dev/null
check "picks and auto prompts skipped" '"lastAsk":"메뉴 막대 아이콘 바꿔줘"' "$(run "$r" | grep -o '"lastAsk":"[^"]*"')"
# 로드맵 단계에 링크된 계획서도 덜 체크된 채 15커밋 지나면 진행률 근거에서 뺀다("Step 1: project.yml 작성"이 출시 뒤에도 다음 할 일로 남던 문제)
r=$(repo roadmapoldplan)
printf -- '- [x] A\n- [ ] B → [p](p.md)\n' > "$r/ROADMAP.md"
printf -- '## T\n- [ ] Step 1: setup\n' > "$r/p.md"
git -C "$r" add -A; git -C "$r" -c user.name=t -c user.email=t@t commit -q -m plan
i=0; while [ $i -lt 14 ]; do git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "w$i"; i=$((i + 1)); done
check "roadmap plan 14 behind" '"progress":{"done":0,"total":1}' "$(run "$r" | grep -o '"progress":{[^}]*}')"
git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m w14
check "roadmap plan 15 behind" '"tasks":null,"progress":null,"section":null,"next":null' "$(run "$r" | grep -o '"tasks":null,"progress":null,"section":null,"next":null')"
# 짧아도 진짜 요청은 남긴다 (대답 목록에 없는 것)
r=$(repo shortask)
arun "$r" '{"prompt":"결제 시트 추가"}' > /dev/null
arun "$r" '{"prompt":"좋아, 진행해!"}' > /dev/null
check "short real ask kept" '"lastAsk":"결제 시트 추가"' "$(run "$r" | grep -o '"lastAsk":"[^"]*"')"

# 다른 터미널 앱이 만든 카드는 macOS가 교체를 막는다(EPERM, uchg로 흉내): 옆 파일에 쓰고 다음부터 그 파일을 갱신한다
r=$(repo denied)
run "$r" > /dev/null
card=$(ls "$tmp/c/Documents/Projects/"*.json)
chflags uchg "$card"
hrepeat() { GLINT_CACHE="$tmp/cache" GLINT_CONTAINER="$tmp/c/Documents" CLAUDE_PROJECT_DIR="$r" sh "$script" < /dev/null; }
hrepeat; printf -- '- [ ] x\n' > "$r/PLAN.md"; hrepeat
check "denied card falls back" '"next":"x"' "$(grep -o '"next":"x"' "${card%.json}-2.json")"
check "denied card leaves no extra files" '2' "$(ls -A "$tmp/c/Documents/Projects" | wc -l | tr -d ' ')"
chflags nouchg "$card"

mkdir -p "$tmp/notgit"
check "not git" 'NO-FILE' "$(run "$tmp/notgit")"
check "ask not git" 'exit=0' "$(arun "$tmp/notgit" '{"prompt":"아무 프로젝트 밖의 긴 요청입니다"}')"

r=$(repo nocontainer)
out=$(GLINT_CACHE="$tmp/cache" GLINT_CONTAINER="$tmp/missing" CLAUDE_PROJECT_DIR="$r" sh "$script"; echo "exit=$?")
check "no container" 'exit=0' "$out"
check "no container dir" 'absent' "$([ -e "$tmp/missing" ] && echo present || echo absent)"

# 로드맵 안내 (SessionStart): 로드맵 없는 저장소에서만 출력
hint="$here/../hooks/glint-roadmap-hint.sh"
hrun() { GLINT_CACHE="$tmp/hcache" GLINT_CONTAINER="$2" CLAUDE_PROJECT_DIR="$1" sh "$hint"; echo "exit=$?"; }
hsum() { awk '/tick its checkbox/{t++} /no ROADMAP.md/{o++} /^exit=/{e=$0} END{print "tick:" t+0 " offer:" o+0 " " e}'; }
mkdir -p "$tmp/hc"
r=$(repo hintnone)
check "hint is not json-like for codex" 'g' "$(hrun "$(repo hintcodex)" "$tmp/hc" | cut -c1 | head -1)"
check "hint no roadmap" 'tick:1 offer:1 exit=0' "$(hrun "$r" "$tmp/hc" | hsum)"
check "hint offers roadmap once" 'tick:1 offer:0 exit=0' "$(hrun "$r" "$tmp/hc" | hsum)" # 체크 안내는 매번
# 안내가 나갔어도 Claude가 실제로 제안하지 않을 수 있다: 계획서가 낡아 진행률이 사라지면 한 번만 더 제안한다
commits() { i=0; while [ $i -lt "$2" ]; do git -C "$1" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "w$i"; i=$((i + 1)); done; }
hsync() { GLINT_CACHE="$tmp/hcache" GLINT_CONTAINER="$tmp/hc" CLAUDE_PROJECT_DIR="$1" sh "$script" < /dev/null; }
r=$(repo hintagain)
printf -- '- [x] a\n- [ ] b\n' > "$r/PLAN.md"
git -C "$r" add -A; git -C "$r" -c user.name=t -c user.email=t@t commit -q -m plan
hrun "$r" "$tmp/hc" > /dev/null
commits "$r" 14; hsync "$r"
check "hint no reoffer 14 behind" 'tick:1 offer:0 exit=0' "$(hrun "$r" "$tmp/hc" | hsum)"
commits "$r" 1; hsync "$r"
check "hint reoffers when progress is gone" 'tick:1 offer:1 exit=0' "$(hrun "$r" "$tmp/hc" | hsum)"
check "hint reoffers only once" 'tick:1 offer:0 exit=0' "$(hrun "$r" "$tmp/hc" | hsum)"
# 다시 제안하기 전에 계획서를 갱신해 진행률이 돌아왔으면 조용히 있는다
r=$(repo hintback)
printf -- '- [x] a\n- [ ] b\n' > "$r/PLAN.md"
git -C "$r" add -A; git -C "$r" -c user.name=t -c user.email=t@t commit -q -m plan
hrun "$r" "$tmp/hc" > /dev/null
commits "$r" 15; hsync "$r"
printf -- '- [ ] c\n' >> "$r/PLAN.md"
git -C "$r" -c user.name=t -c user.email=t@t commit -q -am plan2; hsync "$r"
check "hint no reoffer after plan update" 'tick:1 offer:0 exit=0' "$(hrun "$r" "$tmp/hc" | hsum)"
# 로드맵이 있으면 체크 안내만 나가고 로드맵 제안은 없다
r=$(repo hintroot); touch "$r/ROADMAP.md"
check "hint root roadmap" 'tick:1 offer:0 exit=0' "$(hrun "$r" "$tmp/hc" | hsum)"
r=$(repo hintplanning); mkdir -p "$r/.planning"; touch "$r/.planning/ROADMAP.md"
check "hint planning roadmap" 'tick:1 offer:0 exit=0' "$(hrun "$r" "$tmp/hc" | hsum)"
# 낡은 로드맵: 마지막 수정 뒤 15커밋 이상, 또는 체크된 단계 앞에 안 체크된 단계가 있으면 Claude에게 대조해서 체크하라고 알린다
hstale() { hrun "$1" "$tmp/hc" | grep -c 'looks out of date'; }
r=$(repo hintfresh)
printf -- '- [x] A\n- [ ] B\n' > "$r/ROADMAP.md"
git -C "$r" add -A; git -C "$r" -c user.name=t -c user.email=t@t commit -q -m roadmap
i=0; while [ $i -lt 14 ]; do git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "w$i"; i=$((i + 1)); done
check "hint fresh roadmap 14 behind" '0' "$(hstale "$r")"
git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m w14
check "hint stale roadmap 15 behind" '1' "$(hstale "$r")"
printf -- '- [x] A\n- [x] B\n- [ ] C\n' > "$r/ROADMAP.md" # 이번 세션에 고쳤으면(커밋 전) 낡지 않았다
check "hint roadmap edited" '0' "$(hstale "$r")"
r=$(repo hintorder)
printf -- '- [x] A\n- [ ] B\n- [x] Launch\n' > "$r/ROADMAP.md"
git -C "$r" add -A; git -C "$r" -c user.name=t -c user.email=t@t commit -q -m roadmap
check "hint unchecked before checked" '1' "$(hstale "$r")"
r=$(repo hintalldone)
printf -- '- [x] A\n' > "$r/ROADMAP.md"
git -C "$r" add -A; git -C "$r" -c user.name=t -c user.email=t@t commit -q -m roadmap
i=0; while [ $i -lt 15 ]; do git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "w$i"; i=$((i + 1)); done
check "hint all done roadmap" '0' "$(hstale "$r")"
check "hint not git" 'exit=0' "$(hrun "$tmp/notgit" "$tmp/hc")"
check "hint no container" 'exit=0' "$(hrun "$(repo hintnoapp)" "$tmp/missing")"

# 도구별 이름: Codex 입력에는 turn_id가 있다. 글 줄 없는 답변은 결론과 함께 그 도구 이름도 지킨다
card() { grep -o '"lastReply":.*"agent":[^,]*' "$tmp/c/Documents/Projects/"*.json; }
r=$(repo agents)
run "$r" "$tmp/stop2.json" > /dev/null
check "agent claude" '"lastReply":"끝났습니다.","waiting":null,"agent":"Claude"' "$(card)"
printf '%s' '{"turn_id":"t","transcript_path":null,"last_assistant_message":"Fixed it."}' > "$tmp/codex.json"
run "$r" "$tmp/codex.json" > /dev/null
check "agent codex" '"lastReply":"Fixed it.","waiting":null,"agent":"Codex"' "$(card)"
run "$r" "$tmp/stopcode.json" > /dev/null
check "agent kept with reply" '"lastReply":"Fixed it.","waiting":null,"agent":"Codex"' "$(card)"

# Antigravity 어댑터: 요청은 턴의 첫 호출에서, 답변은 대화 기록에서. 출력은 언제나 JSON 하나
agy="$here/../hooks/glint-agy.sh"
grun() { # $1 = start|ask|stop, $2 = 저장소, $3 = conversationId, $4 = invocationNum
  printf '{"conversationId":"%s","rootConversationId":"root","cwd":"%s","invocationNum":%s,"lastUserInput":"\\"agy\\"로 고쳐줘\\n둘째 줄","transcriptPath":"%s","error":""}' "$3" "$2" "$4" "$tmp/agy.jsonl" |
    env -u CLAUDECODE ${5:+"$5"} GLINT_CACHE="$tmp/cache" GLINT_CONTAINER="$tmp/c/Documents" sh "$agy" "$1"
}
cat > "$tmp/agy.jsonl" <<'EOF'
{"type":"USER_INPUT","content":"old"}
{"type":"PLANNER_RESPONSE","content":"Old answer."}
{"type":"USER_INPUT","content":"new"}
{"type":"PLANNER_RESPONSE","tool_calls":[{"name":"run_command","args":{"CommandLine":"echo \"content\": x"}}]}
{"type":"GENERIC","content":"tool output"}
{"type":"PLANNER_RESPONSE","content":"**고쳤습니다.**\n이어서 할까요?"}
EOF
r=$(repo agy)
rm -f "$tmp/c/Documents/Projects/"*
check "agy ask output" '{}' "$(grun ask "$r" root 0)"
grun stop "$r" root 0 > "$tmp/agyout"
check "agy stop output" '{}' "$(cat "$tmp/agyout")"
check "agy card" '"lastReply":"고쳤습니다.","waiting":"이어서 할까요?","agent":"Antigravity"' "$(card)"
check "agy ask" '"lastAsk":"\"agy\"로 고쳐줘"' "$(grep -o '"lastAsk":.*,"askedAt"' "$tmp/c/Documents/Projects/"*.json | sed 's/,"askedAt"//')"
# 답변 없이 끝난 턴(취소 등)에 지난 턴의 답변을 새 답변으로 쓰지 않는다
printf '%s\n' '{"type":"PLANNER_RESPONSE","content":"Old answer."}' '{"type":"USER_INPUT","content":"new"}' > "$tmp/agy.jsonl"
grun stop "$r" root 0 > /dev/null
check "agy canceled turn" '"lastReply":"고쳤습니다.","waiting":"이어서 할까요?","agent":"Antigravity"' "$(card)"
skipped() { rm -f "$tmp/cache/"*.ask "$tmp/c/Documents/Projects/"*; "$@"; ls "$tmp/cache/"*.ask "$tmp/c/Documents/Projects/"* 2>/dev/null; }
check "agy later calls skipped" '{}' "$(skipped grun ask "$r" root 1)"
check "agy subagent skipped" '{}' "$(skipped grun stop "$r" child 0)"
check "agy run by claude skipped" '{}' "$(skipped grun stop "$r" root 0 CLAUDECODE=1)"
check "agy not git" '{}' "$(skipped grun stop "$tmp/notgit" root 0)"
check "agy hint is valid json" 'ok' "$(grun start "$r" root 0 | python3 -I -c 'import json, sys; m = json.load(sys.stdin)["injectSteps"][0]["systemMessage"]["systemMessage"]; print("ok" if "tick its checkbox" in m and "\n# <Project name>\n" in m else m)')"

exit $fail
