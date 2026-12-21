# 06. Mattermost

점검 보고를 받을 메신저로 Mattermost Team Edition 12.1.0을 올렸다. Operator 없이 Deployment + PostgreSQL StatefulSet으로 만들고 Argo CD로 배포했다.

관련 파일: [`manifests/mattermost/`](../manifests/mattermost/)

## DB Secret

```bash
kubectl create ns mattermost
DB_PASS=$(openssl rand -hex 24)
kubectl -n mattermost create secret generic mm-postgres \
  --from-literal=POSTGRES_USER=mmuser \
  --from-literal=POSTGRES_PASSWORD="$DB_PASS" \
  --from-literal=POSTGRES_DB=mattermost \
  --from-literal=DSN="postgres://mmuser:${DB_PASS}@postgres:5432/mattermost?sslmode=disable&connect_timeout=10"
```

## 매니페스트

- [postgres.yaml](../manifests/mattermost/postgres.yaml): PostgreSQL 16.4, PVC 10Gi
- [mattermost-team-edition.yaml](../manifests/mattermost/mattermost-team-edition.yaml): PVC 20Gi, `Recreate`, probe `/api/v4/system/ping`
- [httproute.yaml](../manifests/mattermost/httproute.yaml): `mm.example.com`
- [prometheusrule.yaml](../manifests/mattermost/prometheusrule.yaml): Mattermost, PostgreSQL 다운 알림
- [kustomization.yaml](../manifests/mattermost/kustomization.yaml)

`MM_CONFIG`에 DSN을 넣어서 설정을 파일 대신 DB에 저장한다.

## 배포

```bash
cd ~/gitops
mkdir -p mattermost
cp {httproute,mattermost-team-edition,postgres,kustomization,prometheusrule}.yaml mattermost/
cp mattermost.yaml apps/
git add . && git commit -m "mattermost" && git push

kubectl apply -f apps/mattermost.yaml   # 처음 배포는 직접 적용
```
