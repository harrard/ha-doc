#!/usr/bin/env bash
# host-health.sh — 호스트 OS 상태 점검 (CPU, 메모리, 스왑, 디스크, inode, 온도, 서비스) → 마크다운
# 점검과 판정은 스크립트가 하므로 LLM이 필요 없다.
#
# 사용법
#   host-health.sh             전체 리포트 (마크다운)
#   host-health.sh --issues    이상 항목만 한 줄씩 출력 (없으면 출력 없음)
#
# 임계값은 아래 값을 고치거나, 환경 변수로 덮어쓸 수 있다. 예) MEM_WARN=70 host-health.sh
# 필요: bash, awk, df, ps (기본 설치). 선택: curl(llama.cpp 확인), top(프로세스 표)

set -u
export PATH=/usr/local/bin:/usr/bin:/bin:$PATH
export LC_ALL=C.UTF-8

# ---------- 임계값 ----------
CPU_WARN="${CPU_WARN:-95}"           # CPU 사용률 % (샘플 시간 동안의 평균)
LOAD_FACTOR="${LOAD_FACTOR:-1.5}"    # 5분 load 가 (코어 수 x 이 값)을 넘으면 이상
MEM_WARN="${MEM_WARN:-85}"           # 메모리 사용률 % (MemAvailable 기준)
SWAP_WARN="${SWAP_WARN:-50}"         # 스왑 사용률 %
DISK_WARN="${DISK_WARN:-85}"         # 디스크 사용률 %
INODE_WARN="${INODE_WARN:-85}"       # inode 사용률 %
TEMP_WARN="${TEMP_WARN:-85}"         # 온도 °C (센서가 있을 때만)
LLAMA_URL="${LLAMA_URL-http://127.0.0.1:8787}"   # llama.cpp 서버. 안 쓰면 LLAMA_URL="" 로 비움
CPU_SAMPLE_SEC="${CPU_SAMPLE_SEC:-2}"            # CPU 사용률 측정 시간(초)
# ----------------------------

MODE="${1:-report}"
issues=()
add() { issues+=("$1"); }

# 이상 항목 문구에는 변하는 숫자(현재값)를 넣지 않는다. 같은 이상이 반복 알림되는 것을 막기 위해서다.
# 현재값은 리포트 본문에서만 보여 준다.

# ---------- CPU ----------
cpu_snap() { awk '/^cpu /{t=0; for(i=2;i<=NF;i++) t+=$i; print $5+$6, t}' /proc/stat; }
read -r i1 t1 < <(cpu_snap)
sleep "$CPU_SAMPLE_SEC"
read -r i2 t2 < <(cpu_snap)
cpu_pct=$(awk -v i1="$i1" -v t1="$t1" -v i2="$i2" -v t2="$t2" \
  'BEGIN{d=t2-t1; if (d<=0) print 0; else printf "%d", (1-(i2-i1)/d)*100}')
cores=$(nproc)
read -r l1 l5 l15 _ < /proc/loadavg
load_high=$(awk -v l="$l5" -v c="$cores" -v f="$LOAD_FACTOR" 'BEGIN{print (l > c*f) ? 1 : 0}')

[ "$cpu_pct" -ge "$CPU_WARN" ] && add "호스트 CPU 사용률 ${CPU_WARN}% 이상"
[ "$load_high" -eq 1 ] && add "호스트 load(5분) 과다 (코어 수의 ${LOAD_FACTOR}배 초과)"

# ---------- 메모리 / 스왑 ----------
read -r mem_total mem_avail swap_total swap_free < <(awk '
  /^MemTotal:/{a=$2} /^MemAvailable:/{b=$2} /^SwapTotal:/{c=$2} /^SwapFree:/{d=$2}
  END{print a, b, c, d}' /proc/meminfo)
mem_used=$((mem_total - mem_avail))
mem_pct=$((mem_used * 100 / mem_total))
swap_used=$((swap_total - swap_free))
if [ "$swap_total" -gt 0 ]; then swap_pct=$((swap_used * 100 / swap_total)); else swap_pct=0; fi
gi() { awk -v k="$1" 'BEGIN{printf "%.1fGi", k/1048576}'; }

[ "$mem_pct" -ge "$MEM_WARN" ] && add "호스트 메모리 사용률 ${MEM_WARN}% 초과"
[ "$swap_total" -gt 0 ] && [ "$swap_pct" -ge "$SWAP_WARN" ] && add "호스트 스왑 사용률 ${SWAP_WARN}% 초과"

# ---------- 디스크 / inode ----------
# 같은 장치가 여러 경로로 마운트된 경우(컨테이너 bind mount 등)는 가장 짧은 경로 하나만 사용
disk_rows=""
while read -r src tgt size used avail pcent; do
  [ -z "${tgt:-}" ] && continue
  p=${pcent%\%}; p=${p:-0}
  ip=$(df -i --output=ipcent "$tgt" 2>/dev/null | tail -1 | tr -dc '0-9'); ip=${ip:-0}
  dic="✅"; iic="✅"
  if [ "$p" -ge "$DISK_WARN" ];  then dic="⚠️"; add "디스크 $tgt 사용률 ${DISK_WARN}% 초과"; fi
  if [ "$ip" -ge "$INODE_WARN" ]; then iic="⚠️"; add "디스크 $tgt inode 사용률 ${INODE_WARN}% 초과"; fi
  disk_rows+="| \`$tgt\` | $used / $size | ${avail} | ${p}% $dic | ${ip}% $iic |"$'\n'
done < <(df -h --output=source,target,size,used,avail,pcent \
           -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs -x fuse.lxcfs 2>/dev/null \
         | tail -n +2 | awk '{print length($2), $0}' | sort -k2,2 -k1,1n \
         | awk '!seen[$2]++ {print $2, $3, $4, $5, $6, $7}')

# ---------- 온도 (센서가 있을 때만) ----------
temp_c=""
for z in /sys/class/thermal/thermal_zone*/temp; do
  [ -r "$z" ] || continue
  v=$(cat "$z" 2>/dev/null) || continue
  [ -z "$v" ] && continue
  v=$((v / 1000))
  if [ -z "$temp_c" ] || [ "$v" -gt "$temp_c" ]; then temp_c=$v; fi
done
[ -n "$temp_c" ] && [ "$temp_c" -ge "$TEMP_WARN" ] && add "호스트 온도 ${TEMP_WARN}°C 초과"

# ---------- 서비스 / 로컬 LLM ----------
failed=$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | head -3 | paste -sd, -)
[ -n "$failed" ] && add "실패한 systemd 서비스: $failed"

llm_line=""
if [ -n "$LLAMA_URL" ] && command -v curl >/dev/null 2>&1; then
  if curl -fsS -m 3 "$LLAMA_URL/health" >/dev/null 2>&1; then llm_line="✅ 응답 정상"
  else llm_line="❌ 응답 없음"; add "llama.cpp 서버 응답 없음"; fi
fi

# ---------- 이상 항목만 출력 ----------
if [ "$MODE" = "--issues" ]; then
  [ ${#issues[@]} -gt 0 ] && printf '%s\n' "${issues[@]}"
  exit 0
fi

# ---------- 리포트 ----------
ic() { if [ "$1" -ge "$2" ]; then echo "⚠️"; else echo "✅"; fi; }
host=$(hostname)
os=$( . /etc/os-release 2>/dev/null && echo "${PRETTY_NAME:-Linux}" )
up=$(awk '{s=int($1); printf "%dd%dh", s/86400, (s%86400)/3600}' /proc/uptime)

if [ ${#issues[@]} -eq 0 ]; then
  echo "## ✅ 호스트 상태 점검 결과 (\`$host\`)"
  echo "**전체 상태: 정상** 🎉"
else
  echo "## ⚠️ 호스트 상태 점검 결과 (\`$host\`)"
  echo "**전체 상태: 주의 (${#issues[@]}건)**"
fi
echo "점검 시각: $(date '+%Y-%m-%d %H:%M')"
echo

if [ ${#issues[@]} -gt 0 ]; then
  echo "### 🚨 이상 항목"
  printf -- '- %s\n' "${issues[@]}"
  echo
fi

echo "### 🖥️ 시스템"
echo "- OS: $os (커널 $(uname -r))"
echo "- 가동 시간: $up"
[ -n "$temp_c" ] && echo "- 온도: ${temp_c}°C $(ic "$temp_c" "$TEMP_WARN")"
echo

echo "### ⚙️ CPU"
echo "- 사용률: ${cpu_pct}% $(ic "$cpu_pct" "$CPU_WARN") (최근 ${CPU_SAMPLE_SEC}초 평균, 코어 ${cores}개)"
echo "- load: ${l1} / ${l5} / ${l15} (1·5·15분) $( [ "$load_high" -eq 1 ] && echo "⚠️" || echo "✅" )"
echo

echo "### 🧠 메모리"
echo "- 사용: $(gi "$mem_used") / $(gi "$mem_total") (${mem_pct}%) $(ic "$mem_pct" "$MEM_WARN")"
if [ "$swap_total" -gt 0 ]; then
  echo "- 스왑: $(gi "$swap_used") / $(gi "$swap_total") (${swap_pct}%) $(ic "$swap_pct" "$SWAP_WARN")"
else
  echo "- 스왑: 사용 안 함"
fi
echo

echo "### 💾 디스크"
echo "| 마운트 | 사용 / 전체 | 여유 | 사용률 | inode |"
echo "|---|---|---|---|---|"
printf '%s' "$disk_rows"
echo

# 프로세스 표 (top 이 있을 때만)
if command -v top >/dev/null 2>&1; then
  top_cpu=$(top -b -n2 -d1 -o %CPU -w 200 2>/dev/null \
    | awk '/^top - /{f++} f==2 && /^ *[0-9]+ /{c=$9; m=$10; $1=$2=$3=$4=$5=$6=$7=$8=$9=$10=$11=""; sub(/^ +/,""); printf "| %s | %s%% | %s%% |\n", $0, c, m}' \
    | head -3)
  top_mem=$(ps -eo rss=,comm= --sort=-rss 2>/dev/null | head -3 \
    | awk '{r=$1; $1=""; sub(/^ +/,""); printf "| %s | %dMi |\n", $0, r/1024}')
  echo "### 🔝 상위 프로세스"
  echo "**CPU 기준**"
  echo
  echo "| 프로세스 | CPU | 메모리 |"
  echo "|---|---|---|"
  echo "$top_cpu"
  echo
  echo "**메모리 기준**"
  echo
  echo "| 프로세스 | 사용량 |"
  echo "|---|---|"
  echo "$top_mem"
  echo
fi

echo "### 🔧 서비스"
if [ -n "$failed" ]; then echo "- ⚠️ 실패한 systemd 서비스: $failed"; else echo "- systemd 실패 서비스 없음 ✅"; fi
[ -n "$llm_line" ] && echo "- 로컬 LLM(llama.cpp): $llm_line"
exit 0
