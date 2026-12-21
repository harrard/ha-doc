# 로컬 클로드코드cli vscode 연동

#### vscode 설치 및 설정

```
#vscode 설치
https://code.visualstudio.com/download

#vscode WSL 확장 설치 
EXTENSIONS(Ctrl+Shift+X) -> WSL 설치 

#WSL 연결
Ctrl+Shift+P -> WSL: Connect to WSL 선택 -> Open Folder -> /home/user/llm_server/local_claude_cli/ -> OK
** /home/user/llm_server/local_claude_cli/는 클로드코드 프로젝트 경로

#터미널로 실행해서 클로드코드 cli 실행 방법
Ctrl+` → 터미널 열기

```

![image.png](images/image-119.png)

#### Claude Code 확장 설치 및 실행 (wsl 모드에서 진행)

```
#Claude Code 확장 설치
EXTENSIONS(Ctrl+Shift+X) -> Claude Code for VS Code 설치
```

#### VS Code settings.json 설정

```
Ctrl+Shift+P → Preferences: Open User Settings (JSON):
```

```json
{
  "terminal.integrated.env.linux": {
    "ANTHROPIC_BASE_URL": "http://localhost:4000",
    "ANTHROPIC_AUTH_TOKEN": "local-llm-key"
  },
  "claude.defaultModel": "qwen3.5-9b"
}
```

* 이후 Claude code : open해서 질의할경우 API Error: 400 {"error":{"message":"400: {'error': 'anthropic_messages: Invalid model name passed in model=claude-sonnet-4-6. Call `/v1/models` to view available models for your key.'}","type":"None","param":"None","code":"400"}} 
에러 발생시 litellm에 claude-sonnet-4-6.모델 내용이 없어서 발생

#### litellm-config.yaml 내용 수정

```yaml
model_list:
  - model_name: qwen3.5-9b
    litellm_params:
      model: openai/qwen3.5-9b
      api_base: http://llama-cpp:8787/v1
      api_key: not-needed
      max_tokens: 16384

  - model_name: claude-sonnet-4-6
    litellm_params:
      model: openai/qwen3.5-9b
      api_base: http://llama-cpp:8787/v1
      api_key: not-needed
      max_tokens: 16384

  - model_name: claude-sonnet-4-5-20250929
    litellm_params:
      model: openai/qwen3.5-9b
      api_base: http://llama-cpp:8787/v1
      api_key: not-needed
      max_tokens: 16384

  - model_name: claude-3-5-sonnet-20241022
    litellm_params:
      model: openai/qwen3.5-9b
      api_base: http://llama-cpp:8787/v1
      api_key: not-needed
      max_tokens: 16384

  - model_name: claude-opus-4-7
    litellm_params:
      model: openai/qwen3.5-9b
      api_base: http://llama-cpp:8787/v1
      api_key: not-needed
      max_tokens: 16384

  - model_name: claude-haiku-4-5-20251001
    litellm_params:
      model: openai/qwen3.5-9b
      api_base: http://llama-cpp:8787/v1
      api_key: not-needed
      max_tokens: 16384

litellm_settings:
  drop_params: true
  request_timeout: 600
  num_retries: 2
  system_prompt: "You must always respond in Korean. Never use Chinese characters."

general_settings:
  master_key: local-llm-key
```

```yaml
이후  docker compose restart litellm
```

![image.png](images/image-120.png)
