# 1-4. 사설 레지스트리(harbor) 설정

#### harbor helm 저장소 추가

```yaml
##harbor 헬름 저장소 추가 및 배포(values.yaml) 설정##
helm repo add harbor https://helm.goharbor.io
helm repo update
helm show values harbor/harbor > harbor-values.yaml ##배포를 위한 values.yaml 생성
```

#### harbor-values.yaml 설정

```yaml
expose:
  type: ingress -> clusterIP ##istio gateway 사용할경우 ingress대신 변경
  tls:
    enabled: true -> enabled: false ##tls 비활성화 설정
  ingress:
    enabled: false ##추가
    hosts:
      core: core.harbor.domain -> core: harbor.lab.example.com ##도메인 변경

externalURL: https://core.harbor.domain -> externalURL: https://harbor.lab.example.com ##harbor 접근 도메인

##테스트로 trivy취약점 체크는 설치 안하려면 false
trivy:
  # enabled the flag to enable Trivy scanner
  enabled: false
#################################################################
##테스트목적으로 리소스 작게 수정
##core영역
core:
  resources:
    requests:
      memory: 128Mi
      cpu: 50m
    limits:
      memory: 512Mi
      cpu: 200m
  image:
    repository: goharbor/harbor-core
    tag: v2.14.3
##jobservice 영역
jobservice:
  resources:
    requests:
      memory: 64Mi
      cpu: 50m
    limits:
      memory: 256Mi
      cpu: 200m
  image:
    repository: goharbor/harbor-jobservice
    tag: v2.14.3
##registry영역
registry:
  registry:
    image:
      repository: goharbor/registry-photon
      tag: v2.14.3
    resources:
     requests:
      memory: 128Mi
      cpu: 50m
     limits:
      memory: 512Mi
      cpu: 200m
##database영역
database:
  # if external database is used, set "type" to "external"
  # and fill the connection information in "external" section
  type: internal
  internal:
    image:
      repository: goharbor/harbor-db
      tag: v2.14.3
    resources:
     requests:
      memory: 256Mi
      cpu: 100m
     limits:
      memory: 512Mi
      cpu: 300m
##redis영역
redis:
  # if external Redis is used, set "type" to "external"
  # and fill the connection information in "external" section
  type: internal
  internal:
    image:
      repository: goharbor/redis-photon
      tag: v2.14.3
    resources:
     requests:
      memory: 64Mi
      cpu: 50m
     limits:
      memory: 256Mi
      cpu: 100m
#################################################################

##볼륨 영역
  persistentVolumeClaim:
   registry:
      storageClass: "" -> storageClass: "longhorn"
     size: 1Gi ##테스트로 1G로 수정
   jobservice:
       storageClass: ""  -> storageClass: "longhorn"
        size: 1Gi ##테스트로 1G로 수정
    database:
      storageClass: ""  -> storageClass: "longhorn"
      size: 1Gi  ##테스트로 1G로 수정
    redis:
      storageClass: ""  -> storageClass: "longhorn"
      size: 1Gi  ##테스트로 1G로 수정
    trivy:
      storageClass: ""  -> storageClass: "longhorn"
      size: 1Gi  ##테스트로 1G로 수정

harborAdminPassword: "<HARBOR_ADMIN_PASSWORD>" ##사용할 패스워드로 변경(secret미사용)
```

#### harbor 배포

```yaml
##harbor 설치##
kubectl create namespace harbor
kubectl label namespace harbor istio-injection=disabled  ##harbor는 istio 사이드카 제외
helm install test-harbor harbor/harbor -n harbor -f harbor-values.yaml
```

#### 접속을 위한 harbor-httproute.yaml설정

```yaml
##vi harbor-httproute.yaml##
#######################################
##http redirect
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: harbor-redirect
  namespace: harbor
spec:
  parentRefs:
    - name: istio-gateway
      namespace: istio-system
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
    - name: istio-gateway
      namespace: istio-system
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

```

#### 확인 및 접속 후 images 프로젝트 저장소 생성

```yaml
#harbor httproute확인
kubectl get httproutes.gateway.networking.k8s.io -n harbor
```

![image.png](images/image-76.png)

#### 각 k3s 노드 harbor 레지스트리 연동

```yaml
#마스터 노드 설정
/etc/rancher/k3s/registries.yaml #저장
###############################################
cat > /etc/rancher/k3s/registries.yaml <<EOF
mirrors:
  docker.io:
    endpoint:
      - "https://harbor.lab.example.com/v2"
configs:
  "harbor.lab.example.com":
    auth:
      username: "admin"
      password: "<HARBOR_ADMIN_PASSWORD>"
    tls:
      cert_file: "/etc/rancher/k3s/ssl/lab.crt"
      key_file:  "/etc/rancher/k3s/ssl/lab.key"
      ca_file: "/etc/rancher/k3s/ssl/ca.crt"
     # insecure_skip_verify: true
EOF
###############################################
mkdir /etc/rancher/k3s/ssl ##ssl 디렉토리 생성
cp -rp /home/k3s_cailco/private_ssl/{lab.crt,lab.key,ca.crt} /etc/rancher/k3s/ssl ##기존에 생성한 사설인증서 /etc/rancher/k3s/ssl로 복사

#마스터 k3s 재시작
systemctl restart k3s

#테스트로 hosts 도메인 추가(모든 노드)
echo "192.168.122.34 harbor.lab.example.com" >> /etc/hosts
```

```yaml
#워커 노드 설정
mkdir -p /etc/rancher/k3s/ssl ##디렉토리 생성(k3s 및 ssl)

#마스터 -> 워커로 복사
scp /etc/rancher/k3s/registries.yaml root@192.168.122.31:/etc/rancher/k3s/
scp /etc/rancher/k3s/ssl/* root@192.168.122.31:/etc/rancher/k3s/ssl/
scp /etc/rancher/k3s/registries.yaml root@192.168.122.32:/etc/rancher/k3s/
scp /etc/rancher/k3s/ssl/* root@192.168.122.32:/etc/rancher/k3s/ssl/

#워커 k3s agent 재시작
systemctl restart k3s-agent
```
