#!/bin/sh
# Claude Code Stop hook: 이 프로젝트의 진행 상황을 Glint 앱 iCloud 컨테이너에 기록한다.
# 보조 기능이라 Claude Code를 절대 방해하지 않는다: 출력 없음, 항상 exit 0.
exec >/dev/null 2>&1
root=$(git -C "${CLAUDE_PROJECT_DIR:-$PWD}" rev-parse --show-toplevel) || exit 0
container="${GLINT_CONTAINER:-$HOME/Library/Mobile Documents/iCloud~app~glint~todo/Documents}"
[ -d "$container" ] || exit 0 # 앱 미설치 또는 iCloud 꺼짐
out="$container/Projects"
mkdir -p "$out" || exit 0
id=$(printf %s "$root" | shasum | cut -c1-12)

# 공통 awk 함수: JSON 문자열 이스케이프, 마크다운 장식 제거
lib='
function q(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/[[:cntrl:]]/, "", s); return "\"" s "\"" }
# 이 줄을 건너뛸지(코드 블록 줄이면 1). 여는 백틱 N개(>=3)와 같거나 긴 백틱만의 줄로만 닫힌다: 4개 블록 안의 ```md는 내용이다
# shortcut: 백틱 펜스만 처리하고 ~~~ 펜스는 미지원, 계획서에 ~~~ 코드 블록이 생기면 같은 규칙으로 확장
function fenceline(s,  t, n) {
  t = s; sub(/^[[:space:]]*/, "", t); n = match(t, /^`+/) ? RLENGTH : 0
  if (fn) { if (n >= fn && t ~ /^`+[[:space:]]*$/) fn = 0; return 1 }
  if (n >= 3) { fn = n; return 1 }
  return 0
}
function clean(s) { gsub(/\*\*/, "", s); sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
'

# 로드맵: 1줄 = "about":..,"phases":[..], 조각, 2줄 = 현재 단계 계획서 링크(없으면 빈 줄). 단계가 0개면 출력 없음
roadmap=
for f in "$root/ROADMAP.md" "$root/.planning/ROADMAP.md"; do
  [ -f "$f" ] && { roadmap=$f; break; }
done
r=
[ -n "$roadmap" ] && r=$(awk "$lib"'
fenceline($0) { next }
state == 0 && /^# / { state = 1; next }
state == 1 && /^[[:space:]]*$/ { if (about != "") state = 2; next }
state == 1 && (/^#/ || /^[[:space:]]*[-*] \[[ xX]\] /) { state = 2 }
state == 1 { about = (about == "" ? "" : about " ") clean($0); next }
/^[-*] \[[ xX]\] / { # 들여쓴 하위 항목은 단계가 아니다
  line = $0; isdone = (line ~ /^[-*] \[[xX]\]/)
  sub(/^[-*] \[[ xX]\] /, "", line)
  link = ""
  # shortcut: 링크 파싱은 첫 ")"에서 끝나 링크 텍스트·대상 안의 ")"는 미지원, 필요해지면 괄호 균형 파서로
  if (match(line, /\]\([^)]*\)/)) link = substr(line, RSTART + 2, RLENGTH - 3)
  sub(/#.*/, "", link)
  if (link ~ /^[a-zA-Z]+:\/\//) link = ""
  name = line; gsub(/\[[^]]*\]\([^)]*\)/, "", name)
  name = clean(name); sub(/[[:space:]]*→$/, "", name)
  if (name == "" && match(line, /\[[^]]*\]/)) name = clean(substr(line, RSTART + 1, RLENGTH - 2)) # 링크만 있는 단계는 첫 링크 텍스트
  n++; names[n] = name; dones[n] = isdone
  if (!isdone && !cur) { cur = n; curlink = link }
}
END {
  if (!n) exit
  printf "\"about\":%s,\"phases\":[", (about != "" ? q(about) : "null")
  for (i = 1; i <= n; i++) printf "%s{\"name\":%s,\"done\":%s}", (i > 1 ? "," : ""), q(names[i]), (dones[i] ? "true" : "false")
  printf "],\n%s\n", curlink
}' "$roadmap")
head=$(printf '%s\n' "$r" | sed -n 1p)
link=$(printf '%s\n' "$r" | sed -n 2p)

if [ -n "$head" ]; then
  # 진행률 소스 = 현재 단계에 링크된 계획서 (경로는 로드맵 파일 폴더 기준)
  plan=/dev/null
  [ -n "$link" ] && [ -f "$(dirname "$roadmap")/$link" ] && plan="$(dirname "$roadmap")/$link"
else
  head='"about":null,"phases":null,'
  # 체크박스가 있는 계획서 중 가장 최근에 수정된 1개
  plan=$(cd "$root" && { [ -f PLAN.md ] && echo PLAN.md; find .planning docs -name '*.md' 2>/dev/null | grep -E '^\.planning/|^docs/(.*/)?plans/[^/]+\.md$'; } |
    while IFS= read -r f; do
      grep -qE '^[[:space:]]*[-*] \[[ xX]\] ' "$f" && printf '%s %s\n' "$(stat -f %m "$f")" "$f"
    done | sort -rn | head -1 | cut -d' ' -f2-)
  if [ -n "$plan" ]; then plan="$root/$plan"; else plan=/dev/null; fi
fi

# 시작일 = 첫 커밋 시각 (뿌리 커밋이 여럿이면 가장 이른 것). 커밋이 없으면 null
# 시작일은 바뀌지 않고 전체 히스토리 순회는 큰 저장소에서 느려 로컬 캐시한다 (얕은 클론은 경계 커밋이 나옴: 허용). iCloud 폴더는 읽을 수 없어 쓰지 않는다
cache="${GLINT_CACHE:-$HOME/Library/Caches/glint-tracker}/$id.started"
started=$(cat "$cache" 2>/dev/null)
case $started in \"[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z\") ;; *) started= ;; esac # 깨진 캐시는 JSON을 깨므로 미스 처리
if [ -z "$started" ]; then
  first=$(git -C "$root" log --max-parents=0 --format=%ct HEAD | sort -n | head -1)
  if [ -n "$first" ]; then
    started="\"$(date -u -r "$first" +%Y-%m-%dT%H:%M:%SZ)\""
    { mkdir -p "$(dirname "$cache")" && printf %s "$started" > "$cache"; } # 실패해도 무해
  else started=null; fi
fi

tmp="$out/.$id.tmp"
ID="$id" NAME="$(basename "$root")" NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)" HEAD="$head" STARTED="$started" awk "$lib"'
fenceline($0) { next } # 코드 블록 안의 예시 체크박스·제목은 세지 않는다
/^##?#?#? / { h = $0; sub(/^#+ /, "", h); cur = clean(h); ti = 0; if (!found) heading = cur }
/^[[:space:]]*[-*] \[[ xX]\] / {
  total++
  d = ($0 ~ /^[[:space:]]*[-*] \[[xX]\]/)
  if (d) done++
  else if (!found) { found = 1; t = $0; sub(/^[[:space:]]*[-*] \[ \] /, "", t); nxt = clean(t); sec = heading }
  if (cur != "") { # 첫 제목 위의 체크박스는 progress에만 들어간다
    if (!ti) { tn++; ti = tn; tname[tn] = cur }
    ttot[ti]++; if (d) tdone[ti]++
  }
}
END {
  printf "{\"schema\":1,\"id\":%s,\"name\":%s,%s", q(ENVIRON["ID"]), q(ENVIRON["NAME"]), ENVIRON["HEAD"]
  if (total) {
    printf "\"tasks\":["
    for (i = 1; i <= tn; i++) printf "%s{\"name\":%s,\"done\":%d,\"total\":%d}", (i > 1 ? "," : ""), q(tname[i]), tdone[i], ttot[i]
    printf "],\"progress\":{\"done\":%d,\"total\":%d},", done, total
  } else printf "\"tasks\":null,\"progress\":null,"
  printf "\"section\":%s,", (found && sec != "") ? q(sec) : "null"
  printf "\"next\":%s,", found ? q(nxt) : "null"
  printf "\"startedAt\":%s,", ENVIRON["STARTED"]
  printf "\"updatedAt\":%s}\n", q(ENVIRON["NOW"])
}' "$plan" > "$tmp" && mv -f "$tmp" "$out/$id.json" # 한 번에 교체: 반쯤 쓴 파일이 동기화되지 않게
exit 0
