#!/bin/sh
# Claude Code·Codex Stop hook(Antigravity는 glint-agy.sh가 부른다): 이 프로젝트의 진행 상황을 Glint 앱 iCloud 컨테이너에 기록한다.
# 보조 기능이라 코딩 도구를 절대 방해하지 않는다: 출력 없음, 항상 exit 0.
exec >/dev/null 2>&1
root=$(git -C "${CLAUDE_PROJECT_DIR:-$PWD}" rev-parse --show-toplevel) || exit 0
container="${GLINT_CONTAINER:-$HOME/Library/Mobile Documents/iCloud~app~glint~todo/Documents}"
[ -d "$container" ] || exit 0 # 앱 미설치 또는 iCloud 꺼짐
out="$container/Projects"
mkdir -p "$out" || exit 0
id=$(printf %s "$root" | shasum | cut -c1-12)
cdir="${GLINT_CACHE:-$HOME/Library/Caches/glint-tracker}" # 로컬 캐시: iCloud 폴더는 읽을 수 없다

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

stale= # 낡아서 진행률 근거에서 뺀 계획서가 있으면 1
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
  # 체크박스가 있는 계획서 중 가장 최근에 수정된 1개
  plan=$(cd "$root" && { [ -f PLAN.md ] && echo PLAN.md; find .planning docs -name '*.md' 2>/dev/null | grep -E '^\.planning/|^docs/(.*/)?plans/[^/]+\.md$'; } |
    while IFS= read -r f; do
      grep -qE '^[[:space:]]*[-*] \[[ xX]\] ' "$f" && printf '%s %s\n' "$(stat -f %m "$f")" "$f"
    done | sort -rn | head -1 | cut -d' ' -f2-)
  if [ -n "$plan" ]; then plan="$root/$plan"; else plan=/dev/null; fi
  # 다 체크된 뒤 커밋이 더 있으면 일이 계획서를 지나갔다(거짓 '다 끝남' 방지). 로드맵이 있으면 단계 체크가 끝을 정하므로 여기서만
  if [ "$plan" != /dev/null ] && ! grep -qE '^[[:space:]]*[-*] \[ \] ' "$plan"; then
    pc=$(git -C "$root" log -1 --format=%H -- "$plan")
    [ -n "$pc" ] && [ "$(git -C "$root" rev-list --count "$pc..HEAD")" -gt 0 ] && plan=/dev/null stale=1
  fi
  # 로드맵이 없으면 목표 = 계획서의 "**Goal:**" 줄 (superpowers 계획서 양식). 없으면 null
  goal=$(awk "$lib"'fenceline($0) { next } /^\*\*Goal:\*\*/ { sub(/^\*\*Goal:\*\*/, ""); s = clean($0); if (s != "") print q(s); exit }' "$plan")
  head="\"about\":${goal:-null},\"phases\":null,"
fi
# 덜 체크된 채 커밋이 많이 쌓인 계획서는 아무도 체크하지 않는 것이다(출시 뒤에도 "Step 1"이 다음 할 일로 남는다): 진행률 근거에서 뺀다
# shortcut: '많이' = 15커밋 고정값, 오판 사례가 나오면 계획서 수정 시각과 커밋 시각 비교로
if [ "$plan" != /dev/null ]; then
  pc=$(git -C "$root" log -1 --format=%H -- "$plan")
  [ -n "$pc" ] && [ "$(git -C "$root" rev-list --count "$pc..HEAD")" -ge 15 ] && plan=/dev/null stale=1
fi

# 시작일 = 첫 커밋 시각 (뿌리 커밋이 여럿이면 가장 이른 것). 커밋이 없으면 null
# 시작일은 바뀌지 않고 전체 히스토리 순회는 큰 저장소에서 느려 로컬 캐시한다 (얕은 클론은 경계 커밋이 나옴: 허용). iCloud 폴더는 읽을 수 없어 쓰지 않는다
cache="$cdir/$id.started"
started=$(cat "$cache" 2>/dev/null)
case $started in \"[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z\") ;; *) started= ;; esac # 깨진 캐시는 JSON을 깨므로 미스 처리
if [ -z "$started" ]; then
  first=$(git -C "$root" log --max-parents=0 --format=%ct HEAD | sort -n | head -1)
  if [ -n "$first" ]; then
    started="\"$(date -u -r "$first" +%Y-%m-%dT%H:%M:%SZ)\""
    { mkdir -p "$(dirname "$cache")" && printf %s "$started" > "$cache"; } # 실패해도 무해
  else started=null; fi
fi

# 계획서를 안 고쳐도 카드가 실제 작업을 따라가게 하는 자동 단서: Claude의 마지막 답변의 결론 줄 + 질문으로 끝났으면 그 질문
# 1줄 = 결론(첫 글 줄: 실제 답변은 결론부터 쓰고 마지막 줄은 "확인하지 않은 것" 같은 단서다), 2줄 = 질문. 질문은 다음 답변이 덮어쓰므로 남아 있으면 아직 답하지 않은 것이다
# stdin = Stop hook 입력 JSON. 수동 실행(터미널)이나 답변이 비면 지난 값을 유지한다. 자르기는 cut -c(글자 단위): awk는 바이트라 한글이 깨진다
mkdir -p "$cdir"
# glint-roadmap-hint.sh가 이 표시를 보고 로드맵을 다시 제안한다
if [ -n "$stale" ]; then : > "$cdir/$id.stale"; else rm -f "$cdir/$id.stale"; fi
if [ ! -t 0 ]; then
  in=$(cat)
  msg=${GLINT_REPLY-$(printf %s "$in" | plutil -extract last_assistant_message raw -o - -)}
  # 카드의 답변 앞에 붙일 도구 이름. turn_id는 Codex의 입력에만 있다
  agent=${GLINT_AGENT:-Claude}
  printf %s "$in" | plutil -extract turn_id raw -o - - && agent=Codex
  reply=$(printf '%s\n' "$msg" | AGENT="$agent" awk "$lib"'
  fenceline($0) { next }
  index($0, "★") { box = 1; next } # 설명 상자(★ 제목 줄 ~ 테두리 줄)는 본문이 아니다
  box && index($0, "─") { box = 0; next }
  box { next }
  /^[[:space:]]*(#|\||(-{3,}|\*{3,}|_{3,})[[:space:]]*$)/ { next } # 제목·표·구분선
  index($0, "─") { next } # 그 밖의 상자 그리기 줄
  {
    s = $0; sub(/^[[:space:]]*>[[:space:]]*/, "", s); sub(/^[[:space:]]*([-*+]|[0-9]+\.)[[:space:]]+/, "", s)
    gsub(/`/, "", s); gsub(/\]\([^)]*\)/, "", s); gsub(/\[/, "", s); s = clean(s)
    if (s != "") { if (first == "") first = s; n++; last = s }
  }
  END {
    if (last == "") exit
    if (last ~ /[?？]$/) { print (n > 1 ? first : ""); print last } else { print first; print "" }
    print ENVIRON["AGENT"] # 3줄 = 답한 도구
  }' | LC_ALL=en_US.UTF-8 cut -c1-160)
  if [ -n "$reply" ]; then printf '%s\n' "$reply" > "$cdir/$id.reply"
  # 새 답변이 왔지만 글 줄이 없으면(코드·표뿐) 지난 질문은 이미 지나갔다: 결론만 남기고 질문을 지운다
  elif [ -n "$msg" ] && [ -f "$cdir/$id.reply" ]; then printf '%s\n\n%s\n' "$(sed -n 1p "$cdir/$id.reply")" "$(sed -n 3p "$cdir/$id.reply")" > "$cdir/$id.reply"; fi
fi

# 최근 커밋 3개: "시각<TAB>제목" 줄들
commits=$(git -C "$root" log -3 --format='%ct %s' | while read -r t s; do
  printf '%s\t%s\n' "$(date -u -r "$t" +%Y-%m-%dT%H:%M:%SZ)" "$s"
done | LC_ALL=en_US.UTF-8 cut -c1-140)

# 커밋 안 한 변경: 개수와 가장 최근에 고친 파일 이름. 계획서가 없어도 "이걸 마무리하면 된다"는 다음 할 일이 된다
# -uall: 새 폴더도 파일 단위로 (폴더 이름은 단서가 안 된다). 지워진 파일은 수정 시각이 없어 대표에서 빠진다
changes=$(git -C "$root" -c core.quotePath=false status --porcelain -uall)
dirtyn=$(printf '%s' "$changes" | grep -c .)
f=$(printf '%s\n' "$changes" | cut -c4- | sed 's/.* -> //; s/^"//; s/"$//' | while IFS= read -r p; do
  [ -f "$root/$p" ] && printf '%s %s\n' "$(stat -f %m "$root/$p")" "$p"
done | sort -rn | head -1 | cut -d' ' -f2-)
[ -n "$f" ] || f=$(printf '%s\n' "$changes" | sed -n 1p | cut -c4-) # 지운 파일뿐이면 첫 줄
dirtyf=$(printf '%s' "${f##*/}" | LC_ALL=en_US.UTF-8 cut -c1-80)

tmp="$out/.$id.$$.tmp" # 다른 앱이 남긴 임시 파일은 덮어쓸 수 없어 매번 새 이름
ASK="$(sed -n 1p "$cdir/$id.ask")" ASKED="$(sed -n 2p "$cdir/$id.ask")" DIRTYN="$dirtyn" DIRTYF="$dirtyf" REPLY="$(sed -n 1p "$cdir/$id.reply")" WAITING="$(sed -n 2p "$cdir/$id.reply")" AGENT="$(sed -n 3p "$cdir/$id.reply")" COMMITS="$commits" \
ID="$id" NAME="$(basename "$root")" NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)" HEAD="$head" STARTED="$started" awk "$lib"'
function qn(s) { return s == "" ? "null" : q(s) }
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
  printf "\"updatedAt\":%s,", q(ENVIRON["NOW"])
  printf "\"lastAsk\":%s,\"askedAt\":%s,", qn(ENVIRON["ASK"]), (ENVIRON["ASKED"] ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9:]+Z$/ ? q(ENVIRON["ASKED"]) : "null")
  printf "\"lastReply\":%s,\"waiting\":%s,", qn(ENVIRON["REPLY"]), qn(ENVIRON["WAITING"])
  printf "\"agent\":%s,", qn(ENVIRON["AGENT"])
  if (ENVIRON["DIRTYN"] + 0 > 0 && ENVIRON["DIRTYF"] != "") printf "\"dirty\":{\"count\":%d,\"file\":%s},", ENVIRON["DIRTYN"], q(ENVIRON["DIRTYF"])
  else printf "\"dirty\":null,"
  n = split(ENVIRON["COMMITS"], cl, "\n")
  if (!n) printf "\"commits\":null}\n"
  else {
    printf "\"commits\":["
    for (i = 1; i <= n; i++) { t = index(cl[i], "\t"); printf "%s{\"at\":%s,\"subject\":%s}", (i > 1 ? "," : ""), q(substr(cl[i], 1, t - 1)), q(substr(cl[i], t + 1)) }
    printf "]}\n"
  }
}' "$plan" > "$tmp" || { rm -f "$tmp"; exit 0; }
# 한 번에 교체: 반쯤 쓴 파일이 동기화되지 않게
# macOS는 다른 터미널 앱(iTerm, Herdr 등)이 만든 파일의 교체를 막는다: 막히면 옆 파일에 쓰고, 앱이 같은 id 중 최신만 보여 준다
# shortcut: 터미널 앱 5개까지, 더 쓰는 사람이 나오면 늘린다
for n in '' -2 -3 -4 -5; do mv -f "$tmp" "$out/$id$n.json" && exit 0; done
rm -f "$tmp"
exit 0
