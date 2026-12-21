# 05. Coffee Log 앱 CI/CD

파이프라인 테스트용 웹 앱 Coffee Log(원두·추출 기록)를 Gitea Actions로 빌드하고 Argo CD로 배포했다.

- backend: Python 3.12, FastAPI, SQLAlchemy(asyncpg), `/metrics`
- frontend: nginx 정적 파일 + `/api` 프록시
- DB: PostgreSQL 17 StatefulSet (PVC 2Gi)

관련 파일: [`manifests/coffee-log/`](../manifests/coffee-log/), [`workflow.example.yaml`](../manifests/gitea/workflow.example.yaml)

## 흐름

```
coffee-log 저장소 main push
 → Gitea Actions: 커밋 해시 8자리 태그로 backend·frontend 빌드 → Gitea 레지스트리 push
 → gitops 저장소 coffee-log/kustomization.yaml 의 newTag 변경 커밋
 → Argo CD가 변경 감지 (최대 3분) → 배포
```

## Secret

```bash
kubectl create namespace coffee-log
kubectl -n coffee-log create secret generic coffee-log-db --from-literal=password='<DB_PASSWORD>'
kubectl -n coffee-log create secret generic coffee-log-auth \
  --from-literal=username='admin' --from-literal=password='<PASSWORD>' \
  --from-literal=session-secret="$(openssl rand -hex 32)"
```

로그인 Secret이 없으면 backend 파드가 시작하지 않는다.
Gitea coffee-log 저장소 설정 → Actions → Secrets에 `REGISTRY_USER`, `REGISTRY_TOKEN` 등록.

## 소스 · 워크플로 push

```bash
git clone http://gitea.example.com/user/coffee-log.git && cd coffee-log
# backend, frontend, docker-compose.yml 복사
mkdir -p .gitea/workflows && cp workflow.example.yaml .gitea/workflows/build.yaml
git add -A && git commit -m "first source" && git push -u origin main
```

- Actions 탭에서 성공 확인
- 사용자 → Packages에 이미지 2개
- gitops 저장소에 `coffee-log: <태그>` 커밋이 생기고 `newTag`가 `latest`에서 바뀜

![Gitea Actions 빌드](../images/gitea_action.png)

## Argo CD에 앱 추가

```bash
cd ~/gitops && git pull
cp coffee-log.yaml apps/           # manifests/argocd/apps/coffee-log.yaml
git add -A && git commit -m "coffee-log APP add" && git push

kubectl -n argocd get applications   # coffee-log Synced Healthy
kubectl -n coffee-log get pods
```

## 앱 모니터링

[monitoring.yaml](../manifests/coffee-log/monitoring.yaml)에 ServiceMonitor와 알림 규칙을 같이 뒀다.

- BeanStockLow, BeanRoastOld: 원두 재고·로스팅 경과일
- CoffeeLogBackendDown, CoffeeLogHighErrorRate(5xx 5% 초과)

재고 기준값을 지표(`coffee_alert_*`)로 같이 내보내서 웹에서 기준을 바꿔도 규칙은 그대로 둘 수 있게 했다.
