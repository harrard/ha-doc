#!/usr/bin/env bash
# cluster-health.sh — k3s + 호스트 상태 점검 → 마크다운 리포트 출력
# 점검과 판정은 전부 이 스크립트가 하므로 LLM이 필요 없다.
#
# 사용법
#   cluster-health.sh             전체 리포트 (마크다운)
#   cluster-health.sh --issues    이상 항목만 한 줄씩 출력 (없으면 출력 없음)
#
# 필요: kubectl, jq, curl   (sudo apt install -y jq)

set -u
export PATH=/usr/local/bin:/usr/bin:/bin:$PATH
export LC_ALL=C.UTF-8
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml   # k3s 기본 경로면 /etc/rancher/k3s/k3s.yaml

# ---------- 임계값 (여기만 고치면 됨) ----------
CPU_WARN="${CPU_WARN:-85}"                 # 노드 CPU %  (환경 변수로 덮어쓸 수 있음)
MEM_WARN="${MEM_WARN:-85}"                 # 노드 메모리 %
DISK_WARN="${DISK_WARN:-85}"               # 디스크 % (호스트 점검은 host-health.sh 가 같은 값을 사용)
RESTART_WARN="${RESTART_WARN:-3}"          # 이 횟수 이상 재시작했고
RESTART_WINDOW_H="${RESTART_WINDOW_H:-6}"  # 마지막 재시작이 이 시간(h) 이내면 이상으로 판단
LLAMA_URL="${LLAMA_URL-http://127.0.0.1:8787}"    # llama.cpp 서버 (/health 확인). 안 쓰면 LLAMA_URL="" 로 비움
# -----------------------------------------------

MODE="${1:-report}"
NOW=$(date +%s)
issues=()
add() { issues+=("$1"); }

print_issues_and_exit() {
  [ ${#issues[@]} -gt 0 ] && printf '%s\n' "${issues[@]}"
  exit 0
}

# ---------- 데이터 수집 ----------
nodes_json=$(kubectl get nodes -o json 2>/dev/null)
pods_json=$(kubectl get pods -A -o json 2>/dev/null)

if [ -z "$nodes_json" ] || [ -z "$pods_json" ]; then
  add "kubectl 응답 없음 (k3s 서비스와 KUBECONFIG 확인 필요)"
  [ "$MODE" = "--issues" ] && print_issues_and_exit
  echo "## ⚠️ k3s 클러스터 점검 실패"
  echo "kubectl 응답이 없습니다. \`systemctl status k3s\` 와 KUBECONFIG 경로를 확인하세요."
  exit 0
fi

# jq 공용 함수: 초 → "6d20h" / "5h12m" / "8m"
JQ_AGE='def fmt($s): if $s >= 86400 then "\(($s/86400)|floor)d\((($s%86400)/3600)|floor)h"
                     elif $s >= 3600 then "\(($s/3600)|floor)h\((($s%3600)/60)|floor)m"
                     else "\(($s/60)|floor)m" end;'

# ---------- 노드 ----------
declare -A TOP_CPU TOP_MEM TOP_CPUP TOP_MEMP
while read -r n c cp m mp; do
  [ -z "${n:-}" ] && continue
  TOP_CPU[$n]="$c ($cp)"; TOP_MEM[$n]="$m ($mp)"
  TOP_CPUP[$n]="${cp%\%}"; TOP_MEMP[$n]="${mp%\%}"
done < <(kubectl top nodes --no-headers 2>/dev/null)

node_md=""
nodes_total=0
while IFS=$'\t' read -r name ready roles age ver os; do
  [ -z "$name" ] && continue
  nodes_total=$((nodes_total+1))
  if [ "$ready" = "True" ]; then icon="✅ Ready"; else icon="❌ NotReady"; add "노드 $name: NotReady"; fi
  cpu="${TOP_CPU[$name]:-확인 불가}"; mem="${TOP_MEM[$name]:-확인 불가}"
  cpup="${TOP_CPUP[$name]:-0}"; memp="${TOP_MEMP[$name]:-0}"
  [ "$cpup" -ge "$CPU_WARN" ] 2>/dev/null && add "노드 $name CPU ${CPU_WARN}% 이상"
  [ "$memp" -ge "$MEM_WARN" ] 2>/dev/null && add "노드 $name 메모리 ${MEM_WARN}% 이상"
  node_md+="- **노드**: \`$name\` $icon"$'\n'
  node_md+="  - 역할: ${roles:-worker}"$'\n'
  node_md+="  - 운영시간: $age"$'\n'
  node_md+="  - 버전: $ver"$'\n'
  node_md+="  - OS: $os"$'\n'
  node_md+="  - CPU: $cpu"$'\n'
  node_md+="  - 메모리: $mem"$'\n'
done < <(jq -r --argjson now "$NOW" "$JQ_AGE"'
  .items[] | [
    .metadata.name,
    ((.status.conditions // [] | map(select(.type=="Ready")) | .[0].status) // "Unknown"),
    ((.metadata.labels // {} | keys | map(select(startswith("node-role.kubernetes.io/")) | sub("node-role.kubernetes.io/";"")) | join(","))),
    fmt($now - (.metadata.creationTimestamp | fromdateiso8601)),
    .status.nodeInfo.kubeletVersion,
    .status.nodeInfo.osImage
  ] | @tsv' <<<"$nodes_json")

# ---------- 파드 ----------
# 파드 이름에서 해시를 떼어 "구성 요소 이름"으로 만든다.
JQ_POD='
  def base:
    (.metadata.ownerReferences[0].kind // "") as $k
    | .metadata.name
    | if   $k == "ReplicaSet"  then sub("-[0-9a-z]{8,10}-[0-9a-z]{5}$"; "")
      elif $k == "DaemonSet"   then sub("-[0-9a-z]{5}$"; "")
      elif $k == "StatefulSet" then sub("-[0-9]+$"; "")
      elif $k == "Job"         then sub("-[0-9a-z]{5}$"; "") | sub("-[0-9]{6,10}$"; "")
      else . end;
  def cs: (.status.containerStatuses // []);
  def okpod: (.status.phase == "Running") and (cs | length > 0) and (cs | all(.ready));
  def reason:
    ( (cs | map(.state.waiting.reason // empty) | .[0])
      // (cs | map(select(.ready|not) | .state.terminated.reason // empty) | .[0])
      // .status.phase );
  def started: (.status.startTime // .metadata.creationTimestamp) | fromdateiso8601;
'

# 이상 파드 (Succeeded=Completed Job 은 제외)
while IFS=$'\t' read -r line; do
  [ -n "$line" ] && add "$line"
done < <(jq -r --argjson now "$NOW" --argjson rw "$RESTART_WINDOW_H" --argjson rn "$RESTART_WARN" "$JQ_AGE$JQ_POD"'
  .items[] | select(.status.phase != "Succeeded") |
  (cs | map(.restartCount) | add // 0) as $rc |
  ((cs | map(.lastState.terminated.finishedAt // empty) | max) // null) as $last |
  if (okpod | not) then
    "파드 \(.metadata.namespace)/\(base): \(reason)" + (if $rc > 0 then " (재시작 \($rc)회)" else "" end)
  elif ($rc >= $rn and $last != null and ($now - ($last | fromdateiso8601)) < ($rw * 3600)) then
    "파드 \(.metadata.namespace)/\(base): 최근 재시작 \($rc)회 (\(fmt($now - ($last | fromdateiso8601))) 전)"
  else empty end' <<<"$pods_json" | head -10)

read -r pods_running pods_bad < <(jq -r "$JQ_POD"'
  [.items[] | select(.status.phase != "Succeeded")] as $p
  | "\([$p[] | select(okpod)] | length) \([$p[] | select(okpod | not)] | length)"' <<<"$pods_json")

# 네임스페이스별 표
pod_table=$(jq -r --argjson now "$NOW" "$JQ_AGE$JQ_POD"'
  [.items[] | select(.status.phase != "Succeeded")
    | {ns: .metadata.namespace, name: base, ok: okpod, age: ($now - started)}]
  | group_by(.ns) | .[]
  | (map(.name) | unique) as $names
  | (map(select(.ok | not)) | length) as $bad
  | (map(.age) | min) as $mn | (map(.age) | max) as $mx
  | "| **\(.[0].ns)** | "
    + (if ($names | length) > 4 then ($names[0:3] | join(", ")) + " 외 \($names | length - 3)개" else ($names | join(", ")) end)
    + " | " + (if $bad == 0 then "✅ Running" else "⚠️ \($bad)/\(length) 비정상" end)
    + " | " + (if fmt($mn) == fmt($mx) then fmt($mn) else "\(fmt($mn)) ~ \(fmt($mx))" end) + " |"' <<<"$pods_json")

# ---------- ArgoCD ----------
argo_total=0; argo_md=""
argo_rows=$(kubectl -n argocd get applications.argoproj.io -o json 2>/dev/null | jq -r '
  .items[] | [.metadata.name, (.status.sync.status // "Unknown"), (.status.health.status // "Unknown")] | @tsv')
while IFS=$'\t' read -r an sync health; do
  [ -z "${an:-}" ] && continue
  argo_total=$((argo_total+1))
  if [ "$sync" != "Synced" ] || [ "$health" != "Healthy" ]; then
    add "ArgoCD $an: $sync / $health"
    argo_md+="- ⚠️ \`$an\`: $sync / $health"$'\n'
  fi
done <<<"$argo_rows"

# ---------- 호스트 ----------
cores=$(nproc)
load=$(cut -d' ' -f1 /proc/loadavg)
hmem=$(free | awk '/Mem:/ {printf "%d", (1-$7/$2)*100}')
hdisk=$(df --output=pcent / | tail -1 | tr -dc '0-9')
# 호스트 이상 판정(CPU/load, 메모리, 스왑, 디스크, inode, 온도, 서비스, llama.cpp)은 host-health.sh 가 담당
HOST_SCRIPT="$(dirname "$(readlink -f "$0")")/host-health.sh"
if [ -x "$HOST_SCRIPT" ]; then
  while IFS= read -r l; do [ -n "$l" ] && add "$l"; done < <(LLAMA_URL="$LLAMA_URL" "$HOST_SCRIPT" --issues)
fi

llm_line=""
if [ -n "$LLAMA_URL" ]; then
  if curl -fsS -m 3 "$LLAMA_URL/health" >/dev/null 2>&1; then llm_line="✅ 응답 정상"
  else llm_line="❌ 응답 없음"; fi
fi

# ---------- 출력 ----------
[ "$MODE" = "--issues" ] && print_issues_and_exit

if [ ${#issues[@]} -eq 0 ]; then
  echo "## ✅ k3s 클러스터 상태 점검 결과"
  echo "**전체 상태: 정상** 🎉"
else
  echo "## ⚠️ k3s 클러스터 상태 점검 결과"
  echo "**전체 상태: 주의 (${#issues[@]}건)**"
fi
echo "점검 시각: $(date '+%Y-%m-%d %H:%M')"
echo

if [ ${#issues[@]} -gt 0 ]; then
  echo "### 🚨 이상 항목"
  printf -- '- %s\n' "${issues[@]}"
  echo
fi

echo "### 📊 노드 상태"
printf '%s' "$node_md"
echo

echo "### 📦 Running Pod (${pods_running}개)"
if [ "${pods_bad:-0}" -eq 0 ]; then echo "모든 Pod이 정상적으로 Running 중입니다!"
else echo "⚠️ 비정상 Pod ${pods_bad}개 (위 이상 항목 참고)"; fi
echo
echo "**주요 서비스별 Pod**"
echo
echo "| Namespace | Pod | 상태 | 운영시간 |"
echo "|---|---|---|---|"
echo "$pod_table"
echo

echo "### 🔄 ArgoCD"
if [ -z "$argo_md" ]; then echo "앱 ${argo_total}개 모두 Synced / Healthy ✅"; else printf '%s' "$argo_md"; fi
echo

echo "### 🖥️ 호스트"
echo "- load: ${load} / 코어 ${cores}개"
echo "- 메모리: ${hmem}% | 디스크(/): ${hdisk}%"
[ -n "$llm_line" ] && echo "- 로컬 LLM(llama.cpp): ${llm_line}"
exit 0
