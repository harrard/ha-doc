# 2-1. k3s CI/CD 환경 - Gitea

#### gitea helm 저장소 추가

```yaml
#gitea helm 저장소 추가
helm repo add gitea-charts https://dl.gitea.io/charts/
helm repo update
#values 추출
helm show values gitea-charts/gitea > gitea-values.yaml

```

#### gitea values 설정(gitea-values.yaml)

```yaml
##vi gitea-values.yaml##
###########################################################
###########################################################
  storageClass: "longhorn" ##스토리지 클래스 설정
  hosts:
    - host: gitea.lab.example.com
      paths:
        - path: /
persistence:
  enabled: true
  create: true
  mount: true
  claimName: gitea-shared-storage
  size: 2Gi
  accessModes:
    - ReadWriteOnce
  labels: {}
  storageClass: longhorn
gitea:
  admin:
    # existingSecret: gitea-admin-secret
    existingSecret:
    username: admin ##admin으로 변경
postgresql-ha:
  ## @param postgresql-ha.enabled Enable PostgreSQL HA
  enabled: false ##false로 변경
## @section PostgreSQL
postgresql:
  ## @param postgresql.enabled Enable PostgreSQL
  enabled: false ##기본 false 아닐시 false로 변경
valkey-cluster:
  enabled: false ##false로 변경

resources: ##리소스영역 작게 수
  requests:
    cpu: 100m
    memory: 256Mi
  limits:
    cpu: 300m
    memory: 512Mi
persistence:
  enabled: true
  create: true
  mount: true
  claimName: gitea-shared-storage
  size: 2Gi
  accessModes:
    - ReadWriteOnce
  labels: {}
  storageClass: longhorn
gitea:
  database: ##추가
    type: sqlite3 ##추가
  config:
    database: ##추가
      DB_TYPE: sqlite3 ##추가
      PATH: /data/gitea/gitea.db ##추가

  admin:
    # existingSecret: gitea-admin-secret
    existingSecret:
    username: admin

################################################
```

#### gitea helm 배포 및 설정

```yaml
#네임스페이스 생성
kubectl create namespace gitea
#gitea istio 사이드카 제외
kubectl label namespace gitea istio-injection=disabled 

#배포
helm install gitea gitea-charts/gitea -n gitea  -f gitea-values.yaml

```

#### gitea httproute 설정

```yaml
##gitea-httproute.yaml##

##http redirect
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: gitea-redirect
  namespace: gitea
spec:
  parentRefs:
    - name: istio-gateway
      namespace: istio-system
      sectionName: http
  hostnames:
    - "gitea.lab.example.com"
  rules:
    - matches:
        - path: { type: PathPrefix, value: / }
      filters:
        - type: RequestRedirect
          requestRedirect:
            scheme: https
            port: 443
            statusCode: 301
---
##https
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: gitea-route-https
  namespace: gitea
spec:
  parentRefs:
    - name: istio-gateway
      namespace: istio-system
      sectionName: https
        #sectionName: http
  hostnames:
    - "gitea.lab.example.com"
  rules:
    - matches:
        - path: { type: PathPrefix, value: / }
      backendRefs:
        - name: gitea-http
          port: 3000
  ########################################################
  kubectl apply -f gitea-httproute.yaml

```

#### 접속

![image.png](images/image-77.png)
