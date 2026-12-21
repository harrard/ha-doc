# k3s CNI (Cilium) 구성 내용

[온프레미스 k3s CNI(Cilium)구성](13-cilium-install.md)

```
## k3s 인프라 환경 구성## 문서내용 토대로 수정
##TEST를 위한 사설SSL 생성
kubectl create secret tls lab-tls   --cert=lab.crt   --key=lab.key   -n kube-system

##공용으로 사용할 gateway api
##total-cilium-gateway.yaml##
###########################
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: cilium-gateway
  namespace: kube-system
spec:
  gatewayClassName: cilium
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: All
  - name: https
    protocol: HTTPS
    port: 443
    tls:
      mode: Terminate
      certificateRefs:
      - name: lab-tls
        kind: Secret
    allowedRoutes:
      namespaces:
        from: All
############################
```

```
1. longhorn설정 (이전 내용그대로 설정함)

2. harbor 설정 (이전 내용그대로 helm설정)
##httproute설정
vi harbor-httproute.yaml
#######################################
##http redirect
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: harbor-redirect
  namespace: harbor
spec:
  parentRefs:
    - name: cilium-gateway
      namespace: kube-system
      sectionName: http
  hostnames:
    - "harbor.lab.example.com"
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
  name: harbor-route-https
  namespace: harbor
spec:
  parentRefs:
    - name: cilium-gateway
      namespace: kube-system
      sectionName: https
        #sectionName: http
#      kind: Gateway
#      group: gateway.networking.k8s.io
  hostnames:
    - "harbor.lab.example.com"
  rules:
    - matches:
        - path: { type: PathPrefix, value: /api/ }
        - path: { type: PathPrefix, value: /c/ }
        - path: { type: PathPrefix, value: /chartrepo/ }
        - path: { type: PathPrefix, value: /service/ }
        - path: { type: PathPrefix, value: /v1/ }
        - path: { type: PathPrefix, value: /v2/ }
      backendRefs:
        - name: test-harbor-core
          port: 80

    - matches:
        - path: { type: PathPrefix, value: / }
      backendRefs:
        - name: test-harbor-portal
          port: 80
#######################################

3. gitea 설정
###helm설정###(디비:sqlite3)
vi  gitea-values.yaml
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
    

#httproute설정 (http로 접속시 https 리다이렉트 설정)
vi gitea-httproute.yaml
###########################################
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: gitea-redirect
  namespace: gitea
spec:
  parentRefs:
    - name: cilium-gateway
      namespace: kube-system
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
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: gitea-https
  namespace: gitea
spec:
  parentRefs:
    - name: cilium-gateway
      namespace: kube-system
      sectionName: https
  hostnames:
    - "gitea.lab.example.com"
  rules:
    - matches:
        - path: { type: PathPrefix, value: / }
      backendRefs:
        - name: gitea-http
          port: 3000
################################################

#4.jenkins 설정 (이전 내용그대로 매니페스트설정)
##httproute 설정
vi jenkins-httproute.yaml
##http redirect
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: jenkins-redirect
  namespace: jenkins
spec:
  parentRefs:
    - name: cilium-gateway
      namespace: kube-system
      sectionName: http
  hostnames:
    - "jenkins.lab.example.com"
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
  name: jenkins-route-https
  namespace: jenkins
spec:
  parentRefs:
    - name: cilium-gateway
      namespace: kube-system
      sectionName: https
  hostnames:
    - "jenkins.lab.example.com"
  rules:
    - matches:
        - path: { type: PathPrefix, value: / }
      backendRefs:
        - name: jenkins-service
          port: 8080
```

testmall

#### 12-rustfs.yaml

```yaml
# RustFS — StatefulSet + Longhorn PVC.
# 외부 노출은 HTTPRoute가 아니라 LoadBalancer(9000)로 한다:
# presigned URL은 호스트/경로가 서명에 포함되므로, 경로 재작성 없는 "VIP:9000 직행"이
# compose 시절(<VM IP>:9000)과 동일한 가장 단순한 구조.
apiVersion: v1
kind: Service
metadata:
  name: rustfs
  namespace: testmall
  labels:
    app: rustfs
  annotations:
    # Cilium LB IPAM 풀에서 고정 IP 요청.
    # ⚠️ 01-configmap.yaml의 S3_PUBLIC_ENDPOINT와 반드시 일치시킬 것 (환경에 맞게 교체)
    lbipam.cilium.io/ips: "192.168.122.36"
spec:
  type: LoadBalancer
  selector:
    app: rustfs
  ports:
    - name: s3
      port: 9000
      targetPort: 9000
    - name: console
      port: 9001
      targetPort: 9001
---
# StatefulSet 관리용 headless Service (파드 고정 식별자)
apiVersion: v1
kind: Service
metadata:
  name: rustfs-headless
  namespace: testmall
  labels:
    app: rustfs
spec:
  clusterIP: None
  selector:
    app: rustfs
  ports:
    - name: s3
      port: 9000
---
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: rustfs
  namespace: testmall
spec:
  serviceName: rustfs-headless
  replicas: 1   # 분산 모드는 RustFS에서도 아직 테스트 단계 — 단일 인스턴스 유지
  selector:
    matchLabels:
      app: rustfs
  template:
    metadata:
      labels:
        app: rustfs
    spec:
      # RustFS 컨테이너는 non-root(UID/GID 10001)로 실행된다.
      # Longhorn 새 볼륨은 root 소유로 마운트되므로 그대로는 Permission denied(13) —
      # fsGroup이 마운트 시점에 볼륨 그룹 소유권을 10001로 맞춰준다 (기존 PVC에도 적용됨)
      securityContext:
        fsGroup: 10001
      containers:
        - name: rustfs
          # 이상 동작 시 특정 릴리스 태그로 고정할 것 (RC 단계)
          image: rustfs/rustfs:latest
          env:
            - name: RUSTFS_ACCESS_KEY
              valueFrom:
                secretKeyRef: { name: testmall-secret, key: S3_ACCESS_KEY }
            - name: RUSTFS_SECRET_KEY
              valueFrom:
                secretKeyRef: { name: testmall-secret, key: S3_SECRET_KEY }
            # 브라우저 → RustFS presigned 직행은 교차 출처 요청 — 명시적으로 허용
            - name: RUSTFS_CORS_ALLOWED_ORIGINS
              value: "*"
          ports:
            - name: s3
              containerPort: 9000
            - name: console
              containerPort: 9001
          volumeMounts:
            - name: data
              mountPath: /data
          readinessProbe:
            httpGet:
              path: /health
              port: 9000
            initialDelaySeconds: 10
            periodSeconds: 5
            failureThreshold: 6
          livenessProbe:
            httpGet:
              path: /health
              port: 9000
            initialDelaySeconds: 30
            periodSeconds: 15
          resources:
            requests:
              cpu: 100m
              memory: 128Mi
            limits:
              cpu: 500m
              memory: 512Mi
  volumeClaimTemplates:
    - metadata:
        name: data
      spec:
        accessModes: ["ReadWriteOnce"]
        storageClassName: longhorn
        resources:
          requests:
            storage: 10Gi

```
