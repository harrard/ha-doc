# Notes

- 개인 테스트 환경에서 직접 구성하고 정리한 내용입니다.
- 노션에 정리해 온 기록을 깃허브로 옮긴 내용입니다.

## 목차

| # | 주제 | 다룬 기술 | 구분 |
|---|---|---|---|
| 1 | [Terraform으로 AWS 웹 서비스 구성](01-aws-terraform/) | Terraform, VPC, EC2(Bastion), NAT Gateway, ALB, RDS, S3, CloudFront | 개인 학습 |
| 2 | [k3s GitOps 파이프라인](02-k3s-gitops/) | k3s, Calico·Cilium, Istio·Gateway API, MetalLB, Longhorn, Harbor, Gitea, Jenkins(kaniko), ArgoCD | 개인 학습 |
| 3 | [AWS Site-to-Site VPN](03-aws-site-to-site-vpn/) | AWS Site-to-Site VPN, Openswan(IPsec), VPC 라우팅 | 개인 학습 |
| 4 | [MariaDB MHA 마스터 전환](04-mariadb-mha/) | MariaDB 10.6 Replication, MHA, Docker | 개인 학습 |
| 5 | [로컬 LLM 환경](05-local-llm/) | llama.cpp, LiteLLM, SearXNG, Open WebUI, Claude Code, Gemini CLI, WSL2 | 개인 학습 |
| 6 | [Mini PC k3s 홈랩](06-minipc-k3s/) | k3s, Cilium·Gateway API, Gitea Actions, Argo CD(GitOps), kube-prometheus-stack, llama.cpp, Hermes, Cloudflare Tunnel | 개인 학습 |


- IP·도메인·계정·비밀번호·토큰은 모두 예시 값입니다.
  - 공인 IP: `203.0.113.0/24` (문서용 대역)
  - 도메인: `example.com`, `lab.example.com`
  - 비밀값: `<PASSWORD>` 같은 자리 표시자
- 실습에 사용한 AWS 계정과 리소스는 모두 삭제했습니다.
