# llama.cpp Qwen3.5-9B-MTP-GGUF mtp

```
 *mtp 기능 5월에 추가로 llama.cpp 이미지 재빌드
  hf download unsloth/Qwen3.5-9B-MTP-GGUF --local-dir /home/user/llm_server/mtp_models --include "*Q4_K_M*"

  
  ##빌드
  ######################################################
  git clone https://github.com/ggml-org/llama.cpp.git
cd llama.cpp

git pull

docker build \
  -t llama-mtp \
  -f .devops/cuda.Dockerfile \
  --target full .
  #############################################
  
  https://huggingface.co/unsloth/Qwen3.5-9B-MTP-GGUF 모델로 변경
  https://unsloth.ai/docs/models/qwen3.5#qwen3.5-small-0.8b-2b-4b-9b
```

#docker-compose.yaml

```
services:
  llama-cpp:
    image:  llama-mtp:latest
    container_name: llama-cpp
    volumes:
      - ./mtp_models:/models  ##경로 수정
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
      -m /models/Qwen3.5-9B-Q4_K_M.gguf
      --spec-type draft-mtp
      --spec-draft-n-max 3
      --host 0.0.0.0
      --port 8787
      -t 5
      -b 512
      -ub 256
      --ctx-size 32768
      -ngl 99
      --flash-attn on
      --mlock
      --no-mmap
      --temp 0.6
      --top-p 0.95
      --top-k 20
      --min-p 0.00
      -ctk q4_0
      -ctv q4_0
      --jinja
      --threads 6
      --threads-batch 6
      --chat-template-kwargs '{"enable_thinking": true}'
    environment:
      - TZ=Asia/Seoul
    networks:
      - webui-network
    restart: unless-stopped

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
      - 'TZ=Asia/Seoul'
    networks:
      - webui-network
    depends_on:
      - llama-cpp
    restart: unless-stopped

  litellm:
    image: ghcr.io/berriai/litellm:main-v1.83.7-stable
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
