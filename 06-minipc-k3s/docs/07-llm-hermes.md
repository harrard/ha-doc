# 07. 로컬 LLM · Hermes 점검 보고

미니PC 내장 GPU(Vulkan)로 llama.cpp를 빌드해 Qwen3.5 9B를 띄우고 Hermes Agent의 모델로 연결했다.
매일 아침 Hermes cron이 점검 스크립트를 실행해서 결과를 Mattermost 채널로 보낸다.

관련 파일: [`scripts/`](../scripts/)

## llama.cpp Vulkan 빌드

```bash
sudo apt install -y build-essential cmake ninja-build pkg-config git curl jq \
  libvulkan-dev vulkan-tools glslc spirv-headers mesa-vulkan-drivers libvulkan1 mesa-utils libssl-dev
vulkaninfo --summary
sudo usermod -aG render,video $USER      # 재로그인

git clone https://github.com/ggml-org/llama.cpp.git && cd llama.cpp
cmake -B build -DCMAKE_BUILD_TYPE=Release -DGGML_VULKAN=ON -DGGML_NATIVE=ON
cmake --build build --config Release -j4

./build/bin/llama-cli --list-devices
#  Vulkan0: AMD Radeon 760M Graphics (RADV PHOENIX) (13988 MiB, 13906 MiB free)
```

모델: `Qwen3.5-9B-Q4_K_M.gguf`

## llama-server 서비스

`/etc/systemd/system/llama-server.service`

```ini
[Service]
User=user
SupplementaryGroups=render video
ExecStart=/home/user/llama.cpp/build/bin/llama-server \
  -m /home/user/llm_model/Qwen3.5-9B-Q4_K_M.gguf \
  --host 127.0.0.1 --port 8787 \
  -t 6 --threads-batch 6 -b 1024 -ub 512 \
  --ctx-size 65536 -ngl 99 --flash-attn on \
  -ctk q8_0 -ctv q8_0 \
  --jinja --chat-template-kwargs '{"enable_thinking": false}' \
  --predict 8192 --parallel 1 --cache-ram 1024
Restart=on-failure
RestartSec=10
Nice=5
```

처음에는 `0.0.0.0`, 배치 256/128, KV 캐시 q4_0, thinking 켬으로 시작했다가 지금 값으로 바꿨다.
처음 서비스 파일은 `--predict 4096` 뒤에 `\`가 빠져서 그 아래 옵션이 적용되지 않았다.

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now llama-server
curl http://127.0.0.1:8787/health
curl http://127.0.0.1:8787/v1/models
```

## Hermes Agent

```bash
curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash
hermes model        # http://localhost:8787/v1
```

## 점검 보고 cron

```bash
hermes -p rocky cron create "0 9 * * *" --no-agent --script cluster-health.sh \
  --deliver mattermost:<MATTERMOST_CHANNEL_ID> --name "cluster-health.sh"
hermes -p rocky cron create "5 9 * * *" --no-agent --script host-health.sh \
  --deliver mattermost:<MATTERMOST_CHANNEL_ID> --name "host-health.sh"
```

`--no-agent`라서 LLM을 거치지 않고 스크립트 출력을 그대로 보낸다. 점검과 판정은 스크립트가 한다.
처음에는 `* 9 * * *`(9시대 매분 실행)로 등록했다가 `0 9 * * *`로 다시 등록했다.

![Mattermost 점검 보고](../images/mattermost.png)

## 스크립트

- [cluster-health.sh](../scripts/cluster-health.sh): 노드, 비정상 파드, 최근 재시작 반복, Argo CD 상태, llama.cpp 응답. `--issues`는 이상 항목만 출력
- [host-health.sh](../scripts/host-health.sh): CPU, load, 메모리·스왑, 디스크·inode, 온도, 실패한 systemd 서비스, 상위 프로세스
- [ns-detail.sh](../scripts/ns-detail.sh): 네임스페이스 하나의 파드, PVC, Warning 이벤트, 이상 파드 로그
- [ns-report.sh](../scripts/ns-report.sh): 주요 네임스페이스마다 ns-detail.sh 실행

조회 명령만 쓰고 임계값은 환경 변수로 바꿀 수 있게 했다.
이상 항목 문구에는 현재값을 넣지 않았다. 숫자만 바뀐 같은 이상이 새 알림처럼 반복되지 않게 하려고.
