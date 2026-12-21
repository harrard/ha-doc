# llama.cpp / gemma4(e4b) / searxng / litellm을 통한 로컬 gemini cli연결

```
##윈도우 .wslconfig 설정##
##wsl2 네트워크 병목 현상으로 아래처럼 수정함 
윈도우 사용자 폴더(C:\Users\사용자명)에  생성(.wslconfig )
.wslconfig 
[wsl2]
# 네트워크 최적화
networkingMode=mirrored
dnsTunneling=true
firewall=true

# 메모리 성능 최적화 (32GB 중 24GB를 WSL에 할당)
memory=24GB
# swap할당
swap=8GB
# 프로세서 할당 (6코어 활용)
processors=6
# WSL2 종료시 할당된 메모리 즉시 윈도우로 반환
#autoMemoryReclaim=dropCache ##에러 떠서 추가안하고 설정함

```

```
##ubuntu24.04 설정
#레포지토리 kakak미러로 변경
sudo sed -i 's/archive.ubuntu.com/mirror.kakao.com/g' /etc/apt/sources.list.d/ubuntu.sources
sudo sed -i 's/security.ubuntu.com/mirror.kakao.com/g' /etc/apt/sources.list.d/ubuntu.sources
sudo apt update

#도커 설치
https://docs.docker.com/engine/install/ubuntu/ 

#유저 도커 sudo 제거
sudo usermod -aG docker $USER
newgrp docker

##ubuntu24.04 -> NVIDIA Container Toolkit 설치##
##(NVIDIA Toolkit 설치) - wsl2 내부 도커컨테이너 윈도우설치된 GPU 접근을 위한 설정

#  GPG 키 다운로드 및 저장
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | sudo gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg

# 저장소 리스트 생성 
curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | \
sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list

# 설치
sudo apt-get update
sudo apt-get install -y nvidia-container-toolkit

#도커 /etc/docker/daemon.json에 등록
sudo nvidia-ctk runtime configure --runtime=docker

# 도커 서비스 재시작
sudo systemctl restart docker

#확인 
nvidia-smi

##gemma-4-26B-A4B 모델설정 

#경로 설정
mkdir -p llm_server/models && cd llm_server
##models 디렉토리 gemma-4-E4B-it-GGU .gguf 모델파일 해당 디렉토리에 추가

#파이썬 및 허깅페이스 cli설치(# huggingface-cli 및 가속 라이브러리 설치)
#venv 가상환경에서 다운로드
#venv환경을 위한 패키지설치
sudo apt update
sudo apt install python3-venv
sudo apt install python3-pip
# 생성
python3 -m venv download_venv
# 활성화
source download_venv/bin/activate
# 허깅페이스 패키지 설치
pip install -U "huggingface_hub[cli,hf_transfer]" 

#병렬 다운로드 활성
export HF_HUB_ENABLE_HF_TRANSFER=1

# unsloth 저장소에서 gguf 파일 models에 다운로드
~~hf download unsloth/gemma-4-E4B-it-GGUF \
    --local-dir ./models \
    --include "*Q4_K_M*"  
hf download unsloth/gemma-4-E4B-it-GGUF     --local-dir /home/user/llm_server/models     --include "*Q8_0*"
hf download unsloth/Qwen3.5-9B-GGUF     --local-dir /home/user/llm_server/models     --include "*Q4_K_M*"

hf download unsloth/gemma-4-E4B-it-GGUF     --local-dir /home/user/llm_server/models   --include "*Q8_0*"

* https://unsloth.ai/docs/models/gemma-4 참조

#mmproj-F16.gguf 다운로드(이미지 이해모델)
hf download unsloth/gemma-4-E4B-it-GGUF     --local-dir /home/user/llm_server/models mmproj-F16.gguf~~

##qwen 9b모델로 다시 설정 진행함##
hf download unsloth/Qwen3.5-9B-GGUF     --local-dir /home/user/llm_server/models     --include "*Q4_K_M*"
#mmproj-F16.gguf 다운로드(이미지 이해모델)
hf download unsloth/~~Qwen3.5-9B-GGUF~~     --local-dir /home/user/llm_server/models mmproj-F16.gguf

#다운로드 완료후 가상환경 종
deactivat
```

#### llama.cpp / openwebui / litellm (docker-compose.yaml)

```yaml
services:
  llama-cpp:
    image:  ghcr.io/ggml-org/llama.cpp:full-cuda
    container_name: llama-cpp
    volumes:
      - ./models:/models
    runtime: nvidia
    ports:
      - "8787:8787"
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all
              capabilities: [gpu]
    command: >
      -s
      -m /models/gemma-4-E4B-it-Q8_0.gguf
      --mmproj /models/mmproj-F16.gguf
      --host 0.0.0.0
      --port 8787
      -t 5
      -b 512
      --ctx-size 16384
      -ngl 999
      --flash-attn on
      --mlock
      --temp 1.0
      --top-p 0.95
      --top-k 64
      -ctk q4_0
      -ctv q4_0
      --chat-template-kwargs '{"enable_thinking":true}'
    environment:
      - TZ=Asia/Seoul
    networks:
      - webui-network

  open-webui:
    image: ghcr.io/open-webui/open-webui:main
    container_name: open-webui
    ports:
      - "3000:8080"
    volumes:
      - open-webui-data:/app/backend/data
    environment:
      - 'OPENAI_API_BASE_URL=http://llama-cpp:8787/v1'
      - 'OPENAI_API_KEY=not-needed'
      - 'ENABLE_RAG_WEB_SEARCH=True'
      - 'RAG_WEB_SEARCH_ENGINE=searxng'
      - 'SEARXNG_QUERY_URL=http://searxng-core:9090/search?q=<query>'
        # - 'WEBUI_SECRET_KEY=<WEBUI_SECRET_KEY>'
        #- 'NOTION_ID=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'
      - 'TZ=Asia/Seoul'
    networks:
      - webui-network
    depends_on:
      - llama-cpp
    restart: unless-stopped

  litellm:
    image: docker.litellm.ai/berriai/litellm:main-latest
    container_name: litellm
    ports:
      - "4000:4000"
    volumes:
      - ./litellm-config.yaml:/app/config.yaml
    environment:
      - 'TZ=Asia/Seoul'
    command: [ "--config", "/app/config.yaml", "--port", "4000" , "--num_workers", "4" ]
    networks:
      - webui-network
    depends_on:
      - llama-cpp
    restart: unless-stopped

volumes:
  open-webui-data:

networks:
  webui-network:
    name: webui-network
    driver: bridge
```

#### litellm-config.yaml

```
model_list:
  - model_name: gemini-2.5-pro
    litellm_params:
      model: openai/gemma-4-E4B-it-Q8_0.gguf
      api_base: http://llama-cpp:8787/v1
      api_key: sk-dummy
        #router_settings:
        #  model_group_alias: {"gemini-2.5-pro": "gemma-4-E4B-it-Q8_0.gguf"}
```

#### litellm 환경변수 추가

```
# ~/.bashrc에 추가
export ANTHROPIC_BASE_URL="http://localhost:4000"
export ANTHROPIC_AUTH_TOKEN="local-llm-key"  # config.yaml master_key와 동일하게

source ~/.bashrc
```

#### searxng 설정

```
mkdir -p ./searxng/core-config/
cd ./searxng/

curl -fsSL \
    -O https://raw.githubusercontent.com/searxng/searxng/master/container/docker-compose.yml \
    -O https://raw.githubusercontent.com/searxng/searxng/master/container/.env.example

cp -i .env.example .env
vi .env

#실행 및 다운하면 settings.yaml 파일 core-config/settings.yml에 추가됨
docker compose up -d
docker compose down

vi core-config/settings.yml
```

#### searxng docker-compose.yaml 설정

```
# Read the documentation before using the `docker-compose.yml` file:
# https://docs.searxng.org/admin/installation-docker.html

name: searxng

services:
  core:
    container_name: searxng-core
    environment:
      - TZ=Asia/Seoul
    image: docker.io/searxng/searxng:${SEARXNG_VERSION:-latest}
    restart: always
    ports:
      - ${SEARXNG_HOST:+${SEARXNG_HOST}:}${SEARXNG_PORT:-9090}:${SEARXNG_PORT:-9090}
    env_file: ./.env
    volumes:
      - ./core-config/:/etc/searxng/:Z
      - core-data:/var/cache/searxng/
    depends_on:
      - valkey
    networks:
      - webui-network

  valkey:
    container_name: searxng-valkey
    environment:
      - TZ=Asia/Seoul
    image: docker.io/valkey/valkey:9-alpine
    command: valkey-server --save 30 1 --loglevel warning
    restart: always
    volumes:
      - valkey-data:/data/
    networks:
      - webui-network

volumes:
  core-data:
  valkey-data:

networks:
  webui-network:
    external: true
```

#### .env 내용

```yaml
# Read the documentation before using the `docker-compose.yml` file:
# https://docs.searxng.org/admin/installation-docker.html
#
# Additional ENVs:
# https://docs.searxng.org/admin/settings/settings_general.html#settings-general
# https://docs.searxng.org/admin/settings/settings_server.html#settings-server

# Use a specific version tag. E.g. "latest" or "2026.3.25-541c6c3cb".
#SEARXNG_VERSION=latest

# Listen to a specific address.
#SEARXNG_HOST=0.0.0.0
SEARXNG_HOST=127.0.0.1  ##내부에서만 접근을 위한 127.0.0.1로 설

# Listen to a specific port.
SEARXNG_PORT=9090

#SEARXNG_VERSION=latest

# Listen to a specific address.
#SEARXNG_HOST=[::]
```

#### setting.yaml 내용 (내용이 너무많아 추후 확인해서 수정해야할듯)

```yaml
  formats:
    - html
    - json ##추가
search:
  upstream_proxy:
    # 요청 시 실제 브라우저의 User-Agent를 사용하도록 설정
    useragent_suffix: ""
  default_lang: "ko-KR"
server:
  # Is overwritten by ${SEARXNG_PORT} and ${SEARXNG_BIND_ADDRESS}
  port: 9090
  bind_address: "0.0.0.0"
  image_proxy: true
  http_protocol_version: "1.1"
```

#openwebui연동 (계정 → 설정 → 관리자 설정 → 웹 검색)

![image.png](images/image-113.png)

![image.png](images/image-114.png)

#gemini cli설치

```
// 최신 LTS Node.js 설치:
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.4/install.sh | bash

source ~/.bashrc 

nvm install --lts
nvm use --lts

sudo apt update
sudo apt install -y python3-pip nodejs npm

sudo apt update
sudo apt install -y python3-pip nodejs npm

sudo npm install -g @google/gemini-cli

vi ~/.bashrc
#export GOOGLE_API_KEY="sk-dummy"
export GEMINI_API_KEY="sk-dummy"
#export GOOGLE_GEMINI_BASE_URL="http://localhost:4000/v1"
export GOOGLE_GEMINI_BASE_URL="http://localhost:4000"
export GEMINI_MODEL="gemini-2.5-pro"
export GEMINI_MAX_OUTPUT_TOKENS=8192

source ~/.bashrc

#실행
cd ~/llm_server
 gemini --sandbox=false --model gemini-2.5-pro
 
 
```

#litellm 컨테이너 로그확인

```
docker logs -f litellm

curl http://localhost:4000/v1/models
```

![image.png](images/image-115.png)

#gemini cli 로컬 확인

![image.png](images/image-116.png)
