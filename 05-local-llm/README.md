# 5. 로컬 LLM 환경

> 개인 학습

WSL2에서 llama.cpp로 로컬 모델(Gemma, Qwen)을 띄우고, LiteLLM을 거쳐 Claude Code·Gemini CLI가 로컬 모델을 쓰도록 연동한 기록입니다.

## 구성

```
Claude Code / Gemini CLI / VS Code
  → LiteLLM (API 형식 변환·라우팅)
  → llama.cpp 서버 (GGUF 모델)
  + SearXNG (웹 검색), Open WebUI (웹 UI)
```

## 문서

| 문서 | 내용 |
|---|---|
| [01. Gemma + LiteLLM + Gemini CLI](01-llamacpp-gemma-litellm-gemini-cli.md) | WSL2 자원 설정, Docker 설치, 모델 다운로드, Gemini CLI 연결 |
| [02. Claude Code + 로컬 모델](02-claude-code-local-model.md) | Qwen3.5-9B, Open WebUI, SearXNG, Claude Code 설정 |
| [03. VS Code 연동](03-claude-code-vscode.md) | VS Code Claude Code 확장(WSL 모드), LiteLLM 설정 |
| [04. Qwen MTP](04-llamacpp-qwen-mtp.md) | llama.cpp MTP 기능 적용을 위한 이미지 재빌드 |
