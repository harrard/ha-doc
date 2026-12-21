# 03. Argo CD · GitOps 저장소

Argo CD는 Helm으로 직접 설치하고, 그 위의 앱은 Gitea의 `gitops` 저장소를 기준으로 Argo CD가 배포한다 (app-of-apps).

관련 파일: [`manifests/argocd/`](../manifests/argocd/)

## Argo CD 설치

```bash
helm repo add argo https://argoproj.github.io/argo-helm
helm install argocd argo/argo-cd -n argocd --create-namespace --version 10.18.2 -f values.yaml
kubectl apply -f httproute.yaml

kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
```

[values.yaml](../manifests/argocd/values.yaml)
- Gateway 뒤에서 HTTP로 받기 때문에 `server.insecure: true` (없으면 리다이렉트가 반복됨)
- 저장소 확인 간격 `timeout.reconciliation: 180s`
- dex, notifications, redis-ha는 끄고 applicationSet은 0 (알림은 Alertmanager로)
- 지표 serviceMonitor는 모니터링 설치 후에 켬 ([04](04-monitoring.md))

## gitops 저장소 구조

```
gitops/
├── apps/          root 앱이 보는 폴더 (파일 1개 = Application 1개)
│   ├── monitoring.yaml
│   ├── coffee-log.yaml
│   └── mattermost.yaml
├── monitoring/
├── coffee-log/
└── mattermost/
```

![gitops 저장소](../images/gitea_gitops_repo.png)

## 저장소 등록 · root 앱

```bash
kubectl apply -f repo-secret.yaml    # 클러스터 내부 주소로 gitops 저장소 등록 (읽기 토큰)
kubectl apply -f root-app.yaml       # apps/ 폴더를 배포하는 Application
kubectl -n argocd get applications
```

root 앱만 한 번 직접 적용하고, 이후로는 `apps/`에 파일을 넣고 빼는 것으로 앱을 추가·삭제한다 (`prune`, `selfHeal`).

## monitoring 앱 (멀티 소스)

[apps/monitoring.yaml](../manifests/argocd/apps/monitoring.yaml)은 소스를 3개 쓴다.

1. 외부 Helm 차트 `kube-prometheus-stack` 93.6.0
2. gitops 저장소를 `ref: values`로 잡아서 values 파일을 `$values/monitoring/values.yaml`로 지정
3. gitops 저장소의 `monitoring/manifests` (HTTPRoute, 추가 알림 규칙)

Prometheus Operator CRD가 커서 `ServerSideApply=true`를 넣었다.

![Argo CD 앱 목록](../images/argocd.png)

## 평소 작업

- 앱 코드 수정 → 앱 저장소 push (빌드부터 배포까지 자동, [05](05-coffee-log-cicd.md))
- 매니페스트·알림 규칙 수정 → gitops 저장소 수정 후 push
- 새 앱 → gitops에 매니페스트 폴더를 만들고 `apps/`에 Application 파일 추가
- Gitea, Argo CD, Cilium 설정 → values.yaml 수정 후 `helm upgrade` (GitOps로 관리하지 않음)

gitops 저장소를 손으로 고칠 때는 항상 `git pull`부터 한다. CI가 이미지 태그 커밋을 계속 쌓기 때문이다.
