# 02. Gitea · Actions 러너 · 컨테이너 레지스트리

Gitea 하나로 Git 저장소, CI(Gitea Actions), 컨테이너 레지스트리를 같이 쓴다.
외부 DB·캐시 없이 단일 파드(SQLite, 메모리 캐시)로 구성했다.

관련 파일: [`manifests/gitea/`](../manifests/gitea/)

## Gitea 설치

```bash
kubectl create namespace gitea
kubectl -n gitea create secret generic gitea-admin \
  --from-literal=username='user' --from-literal=password='<PASSWORD>'

helm repo add gitea-charts https://dl.gitea.com/charts/
helm install gitea gitea-charts/gitea -n gitea --version 12.7.0 -f values.yaml
kubectl -n gitea rollout status deploy/gitea
kubectl apply -f httproute.yaml
```

[values.yaml](../manifests/gitea/values.yaml)에서 바꾼 부분

- postgresql, valkey, redis 하위 차트를 끄고 `sqlite3` + 메모리 세션·캐시 + `level` 큐로 단일 파드 구성
- RWO PVC에 SQLite라서 `strategy: Recreate`
- Ingress는 끄고 HTTPRoute 사용, SSH는 NodePort 30022
- Actions, Packages 활성화, 회원가입 비활성화
- 웹훅을 클러스터 내부 주소로 보낼 수 있게 `ALLOWED_HOST_LIST: private`
- 관리자 비밀번호는 `initialOnlyNoReset` (웹에서 바꾼 비밀번호를 helm upgrade가 덮어쓰지 않게)

설치 후 웹에서 `coffee-log`, `gitops` 저장소를 만들고(초기화 체크 안 함), 액세스 토큰을 package·repository 읽기/쓰기 권한으로 만들었다.

## Actions 러너

러너는 StatefulSet 하나에 `act_runner`와 `docker:dind` 컨테이너를 같이 두고 `/var/run`을 공유하는 방식으로 했다. ([runner.yaml](../manifests/gitea/runner/runner.yaml))

- 레지스트리가 HTTP라서 dind에 `--insecure-registry=gitea.example.com`
- 같은 호스트에 llama-server가 있어서 dind 메모리 상한 2Gi
- 등록 정보(`/data/.runner`)는 PVC에 저장, 동시 작업 1개

```bash
kubectl -n gitea exec deploy/gitea -- gitea actions generate-runner-token
kubectl -n gitea create secret generic gitea-runner --from-literal=token='<RUNNER_TOKEN>'
kubectl apply -f runner/config.yaml
kubectl apply -f runner/runner.yaml
kubectl -n gitea logs sts/gitea-runner -c runner     # successfully 확인
```

웹의 Actions → 러너에 `minipc-runner`가 유휴 상태로 보이면 정상.

## k3s 이미지 레지스트리로 사용

k3s(containerd)가 Gitea 레지스트리에서 이미지를 받도록 `registries.yaml`을 둔다. ([registries.example.yaml](../manifests/gitea/registries.example.yaml))

```bash
sudo cp registries.yaml /etc/rancher/k3s/registries.yaml   # password 에 Gitea 토큰
sudo chmod 600 /etc/rancher/k3s/registries.yaml
sudo systemctl restart k3s
```
