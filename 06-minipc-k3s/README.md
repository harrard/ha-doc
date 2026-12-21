# Mini PC Homelab (k3s GitOps)

- 개인 테스트 환경(미니PC 1대)에서 직접 구성하고 정리한 내용입니다.
- 실무 운영 경험이 아닌 개인 학습 기록입니다.

## 구성 요약

```mermaid
flowchart TB
    user(["사용자 PC"])
    cf["Cloudflare Tunnel"]

    subgraph host["Mini PC · Ubuntu 24.04"]
        direction TB
        subgraph k3s["k3s 단일 노드 · Cilium CNI"]
            gw["Gateway API<br/>192.168.0.11:80<br/>(Cilium L2 LoadBalancer)"]
            gitea["Gitea<br/>Git · Actions · Registry"]
            runner["Actions Runner<br/>act_runner + dind"]
            argo["Argo CD<br/>app-of-apps"]
            mon["kube-prometheus-stack<br/>Prometheus · Grafana · Alertmanager"]
            app["Coffee Log<br/>FastAPI · nginx · PostgreSQL"]
            mm["Mattermost<br/>+ PostgreSQL"]
            cfd["cloudflared"]
        end
        llama["llama.cpp<br/>Vulkan · Qwen3.5 9B"]
        hermes["Hermes Agent<br/>cron"]
        scripts["점검 스크립트<br/>cluster-health · host-health"]
    end

    tg(["Telegram"])

    user -->|LAN| gw
    user -->|외부| cf --> cfd --> gw
    gw --> gitea & argo & mon & app & mm
    gitea -->|작업 전달| runner

    hermes -->|모델| llama
    hermes -->|매일 09:00 실행| scripts
    hermes -->|결과 전송| mm
    mon -->|알림| tg
```

### 배포 흐름

```mermaid
flowchart LR
    dev["앱 저장소<br/>push"] --> ci["Gitea Actions<br/>이미지 빌드"]
    ci -->|push| reg[("Gitea<br/>Registry")]
    ci -->|newTag 커밋| ops["gitops 저장소"]
    ops -->|감지| argo["Argo CD"]
    argo -->|배포| k8s["k3s"]
    reg -->|이미지 pull| k8s
```

### 화면

| Argo CD 앱 (모두 Synced / Healthy) | Mattermost 아침 점검 보고                        |
| ------------------------------- | ------------------------------------------ |
| ![Argo CD](images/argocd.png)   | ![Mattermost 점검 보고](images/mattermost.png) |

## 목차

| # | 문서 | 다룬 기술 |
|---|---|---|
| 1 | [k3s · Cilium · Gateway API](docs/01-k3s-cilium-gateway.md) | k3s, Cilium(kube-proxy 대체, L2 announcement, LB IPAM), Gateway API, CoreDNS |
| 2 | [Gitea · Actions 러너 · 레지스트리](docs/02-gitea-actions-registry.md) | Gitea Helm, act_runner + dind, 내장 컨테이너 레지스트리 |
| 3 | [Argo CD · GitOps 저장소](docs/03-argocd-gitops.md) | Argo CD Helm, app-of-apps, 멀티 소스 Application |
| 4 | [모니터링 · 알림](docs/04-monitoring.md) | kube-prometheus-stack, PrometheusRule, Alertmanager → Telegram |
| 5 | [Coffee Log 앱 CI/CD](docs/05-coffee-log-cicd.md) | Gitea Actions, Kustomize 이미지 태그, Argo CD 자동 배포 |
| 6 | [Mattermost](docs/06-mattermost.md) | Mattermost Team Edition, PostgreSQL StatefulSet |
| 7 | [로컬 LLM · Hermes 점검 보고](docs/07-llm-hermes.md) | llama.cpp(Vulkan), systemd, Hermes Agent cron, Shell 점검 스크립트 |
| 8 | [Cloudflare Tunnel](docs/08-cloudflare-tunnel.md) | cloudflared(호스트·k3s), Cloudflare Access |

## 폴더

| 경로 | 내용 |
|---|---|
| `docs/` | 단계별 구성 기록 |
| `manifests/` | 실제 사용한 Helm values·매니페스트 (값은 예시로 변경) |
| `scripts/` | Hermes cron이 실행하는 점검 스크립트 |

## 환경

| 항목 | 값 |
|---|---|
| OS | Ubuntu 24.04.5 LTS (커널 6.8) |
| CPU / 메모리 / 디스크 | 12스레드 / 약 19GiB / NVMe 512GB |
| GPU | AMD Radeon 760M (내장, Vulkan) |
| k3s | v1.37.2+k3s1 (단일 노드) |
| Cilium | 1.20.4 |
| Gateway API | v1.6.3 |
| Gitea | Helm 차트 12.7.0 (Gitea 1.27.0) |
| Argo CD | Helm 차트 10.18.2 (Argo CD v3.6.2) |
| kube-prometheus-stack | 93.6.0 |
| Mattermost | Team Edition 12.1.0 |

## 표기

- IP·도메인·계정·토큰은 예시 값입니다.
  - 노드 IP `192.168.0.10`, LoadBalancer IP `192.168.0.11`
  - 도메인 `example.com`, 계정 `user`
  - 비밀값은 `<GITEA_TOKEN>` 같은 자리 표시자
