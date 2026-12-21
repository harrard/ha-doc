# 2. k3s GitOps 파이프라인

> 개인 학습

온프레미스 VM에 k3s 클러스터를 구성하고, 코드 push부터 이미지 빌드·배포까지 이어지는 GitOps 흐름을 만든 기록입니다.

## 흐름

```
Gitea (소스 push)
  → Jenkins (webhook 수신, kaniko로 이미지 빌드)
  → Harbor (사설 레지스트리에 이미지 push)
  → Gitea GitOps 저장소의 매니페스트 이미지 태그 갱신
  → ArgoCD (변경 감지 후 k3s에 배포)
```

## 문서

| 단계 | 문서 | 내용 |
|---|---|---|
| 클러스터 | [01. k3s 설치](01-k3s-install-calico-metallb-istio.md) | k3s, Calico, Gateway API, MetalLB, Istio |
| | [02. 사설 SSL·Gateway](02-private-ssl-gateway-api.md) | 사설 CA·인증서 생성, 공용 Gateway |
| | [03. Longhorn](03-longhorn.md) | 분산 스토리지 |
| | [04. Harbor](04-harbor-registry.md) | 사설 레지스트리, 노드별 레지스트리 연동 |
| CI/CD | [05. Gitea](05-gitea.md) | Helm 배포, HTTPRoute |
| | [06. Jenkins](06-jenkins-manifest.md) | 매니페스트로 설치 |
| | [07. Jenkins-Gitea webhook](07-jenkins-gitea-webhook.md) | 토큰, webhook 연동 |
| | [08. 이미지 빌드 파이프라인](08-image-build-pipeline.md) | Jenkins Kubernetes cloud, kaniko, Harbor secret |
| | [09. ArgoCD 배포](09-argocd-deploy.md) | ArgoCD 설치, Jenkinsfile에서 매니페스트 갱신 |
| 애플리케이션 | [10. 웹 이미지 빌드](10-web-docker-image.md) | Dockerfile, Harbor push |
| | [11. MariaDB](11-mariadb-manifest.md) | PVC, ConfigMap, Secret, Deployment |
| | [12. 게시판 웹](12-board-web-manifest.md) | NFS(ReadWriteMany), Deployment, HTTPRoute |
| Cilium 구성 | [13. Cilium 설치](13-cilium-install.md) | Cilium CNI로 k3s 구성, Hubble 확인 |
| | [14. Cilium Gateway와 앱 구성](14-cilium-gateway-apps.md) | Cilium Gateway API 공용 게이트웨이, 애플리케이션 배포 설정 |
