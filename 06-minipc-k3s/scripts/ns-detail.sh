#!/usr/bin/env bash
# ns-detail.sh — 특정 네임스페이스 상세 점검 (마크다운 출력, 읽기 전용)
# 사용법: ns-detail.sh <namespace> [로그줄수=15]
#   예) ns-detail.sh gitea      ns-detail.sh argocd
# 필요: kubectl, jq

set -u
export PATH=/usr/local/bin:/usr/bin:/bin:$PATH
export LC_ALL=C.UTF-8
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"

ns="${1:-}"
tail_n="${2:-15}"
[ -z "$ns" ] && { echo "사용법: ns-detail.sh <namespace> [로그줄수]"; exit 0; }
NOW=$(date +%s)

if ! kubectl get ns "$ns" >/dev/null 2>&1; then
  echo "## ⚠️ \`$ns\` 네임스페이스를 찾을 수 없습니다"
  exit 0
fi

JQ_AGE='def fmt($s): if $s >= 86400 then "\(($s/86400)|floor)d\((($s%86400)/3600)|floor)h"
                     elif $s >= 3600 then "\(($s/3600)|floor)h\((($s%3600)/60)|floor)m"
                     else "\(($s/60)|floor)m" end;'

pods_json=$(kubectl -n "$ns" get pods -o json 2>/dev/null)

# 이상 파드 수
bad=$(jq '[.items[] | select(.status.phase != "Succeeded")
           | select((.status.phase != "Running") or ((.status.containerStatuses // []) | any(.ready | not)))] | length' <<<"$pods_json")

# ArgoCD 네임스페이스면 Application(Sync/Health)도 함께 점검
apps_json='{"items":[]}'; abad=0
if [ "$ns" = "argocd" ]; then
  tmp=$(kubectl -n argocd get applications.argoproj.io -o json 2>/dev/null)
  [ -n "$tmp" ] && apps_json="$tmp"
  abad=$(jq '[.items[] | select((.status.sync.status // "Unknown") != "Synced" or (.status.health.status // "Unknown") != "Healthy")] | length' <<<"$apps_json")
fi
bad=$(( ${bad:-0} + abad ))

if [ "${bad:-0}" -eq 0 ]; then
  echo "### ✅ \`$ns\` 점검 결과: 정상"
else
  echo "### ⚠️ \`$ns\` 점검 결과: 이상 ${bad}건"
fi
echo

# ---------- Pod ----------
echo "#### 📦 Pod"
echo "| Pod | Ready | 상태 | 재시작 | 운영시간 |"
echo "|---|---|---|---|---|"
jq -r --argjson now "$NOW" "$JQ_AGE"'
  .items[] | (.status.containerStatuses // []) as $cs |
  [ .metadata.name,
    "\([$cs[] | select(.ready)] | length)/\($cs | length)",
    (($cs | map(.state.waiting.reason // empty) | .[0]) // .status.phase),
    ($cs | map(.restartCount) | add // 0),
    fmt($now - ((.status.startTime // .metadata.creationTimestamp) | fromdateiso8601)) ]
  | "| " + (map(tostring) | join(" | ")) + " |"' <<<"$pods_json"
echo

# ---------- PVC ----------
pvc=$(kubectl -n "$ns" get pvc -o json 2>/dev/null | jq -r '
  .items[] | "| \(.metadata.name) | \(.status.phase) | \(.status.capacity.storage // "-") |"')
if [ -n "$pvc" ]; then
  echo "#### 💾 PVC"
  echo "| 이름 | 상태 | 용량 |"
  echo "|---|---|---|"
  echo "$pvc"
  echo
fi

# ---------- ArgoCD Application ----------
if [ "$ns" = "argocd" ]; then
  echo "#### 🔄 Application (Sync / Health)"
  rows=$(jq -r '.items[] | (.status.sync.status // "Unknown") as $s | (.status.health.status // "Unknown") as $h
    | "| \(if $s != "Synced" or $h != "Healthy" then "⚠️ " else "" end)\(.metadata.name) | \($s) | \($h) |"' <<<"$apps_json")
  if [ -n "$rows" ]; then echo "| 앱 | Sync | Health |"; echo "|---|---|---|"; echo "$rows"; else echo "Application 없음 또는 조회 실패"; fi
  echo
fi

# ---------- Warning 이벤트 (최근 8건) ----------
ev=$(kubectl -n "$ns" get events --field-selector type=Warning -o json 2>/dev/null | jq -r --argjson now "$NOW" "$JQ_AGE"'
  [.items[] | {t: (.lastTimestamp // .eventTime // .metadata.creationTimestamp), r: .reason, o: .involvedObject.name, m: .message, c: (.count // 1)}]
  | sort_by(.t) | reverse | .[0:8][]
  | "- \(fmt($now - (.t | fromdateiso8601))) 전 · **\(.r)** · \(.o)\(if .c > 1 then " (x\(.c))" else "" end): \(.m | .[0:110])"')
echo "#### ⚡ 최근 Warning 이벤트"
if [ -n "$ev" ]; then echo "$ev"; else echo "없음 ✅"; fi
echo

# ---------- 이상 파드 로그 (최대 2개) ----------
badpods=$(jq -r '.items[] | select(.status.phase != "Succeeded")
  | select((.status.phase != "Running") or ((.status.containerStatuses // []) | any(.ready | not)))
  | .metadata.name' <<<"$pods_json" | head -2)
if [ -n "$badpods" ]; then
  echo "#### 🧾 이상 Pod 로그 (마지막 ${tail_n}줄)"
  for p in $badpods; do
    echo "**$p**"
    echo '```'
    kubectl -n "$ns" logs "$p" --all-containers --tail="$tail_n" 2>&1 | cut -c1-200 | head -c 1800
    echo
    echo '```'
  done
fi
exit 0
