# 4-3. 게시판 웹서버 매니페스트

#### 네임스페이스 생성

```yaml
kubectl create ns board-web-ns
```

#### ReadWriteMany를 위한 nfs 설치

```yaml
iscsi만 설치해서 ReadWriteMany로 설정 시 아래 에러
kubectl describe pod board-web-6db6d4c775-mllmx -n board-web-ns 확인해보니 
mount -t nfs -o vers=4.1,noresvport,timeo=600,retrans=5,softerr 10.43.91.35:/pvc-7ed58a16-125a-4fdf-8716-9570d2cb5cbb /var/lib/kubelet/plugins/kubernetes.io/csi/driver.longhorn.io/4471ea3dbfe306fc8986b20fc37f2ecc27289ab9870a57e6c1729d7bc484eae7/globalmount
Output: mount: /var/lib/kubelet/plugins/kubernetes.io/csi/driver.longhorn.io/4471ea3dbfe306fc8986b20fc37f2ecc27289ab9870a57e6c1729d7bc484eae7/globalmount: bad option; for several filesystems (e.g. nfs, cifs) you might need a /sbin/mount.<type> helper program.
####################################################################################
#각 노드 전체 nfs설치
dnf install nfs-utils -y
#rpcbind실행
systemctl enable --now rpcbind
#재부팅 등록 및 실행
systemctl enable --now nfs-server
```

#### 1. board-web-pvc.yaml

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: board-web-pvc
  namespace: board-web-ns
spec:
  accessModes:
    - ReadWriteMany # 이미지 삭제나 수정 여러 파드에서 공통으로 하기위해 rwx설정
  storageClassName: longhorn
  resources:
    requests:
      storage: 1Gi # 테스트라 크게 필요없음
```

#### 2. board-web-secret.yaml

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: web-mariadb-secret   # PHP Deployment에서 참조할 이름
  namespace: board-web-ns     
type: Opaque
stringData:  ##테스트라 평문 생성
  password: "<PASSWORD>"     # mariadb 커넥션할 패스워드와 동일
```

#### 3. board-web-deployment.yaml

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: board-web
  namespace: board-web-ns
spec:
  replicas: 2 
  selector:
    matchLabels:
      app: board-web
  template:
    metadata:
      labels:
        app: board-web
    spec:
      containers:
      - name: board-web
        image: harbor.lab.example.com/images/board-web:v1 # 빌드 이미지 주소
        ports:
        - containerPort: 80
        env:
        - name: DB_HOST
          value: "mariadb-svc.mariadb-ns.svc.cluster.local"  ##mariadb service 및 ns
        - name: DB_NAME ##config.php 변수와 동일하게
          value: "board_db" 
        - name: DB_USER ##config.php 변수와 동일하게
          value: "board_user"
        - name: DB_PASS ##config.php 변수와 동일하게 
          valueFrom:
            secretKeyRef:
              name: web-mariadb-secret
              key: password
        volumeMounts:
        - name: upload-vol
          mountPath: /var/www/html/uploads # 이미지 빌드할때 생성한 uploads
      volumes:
      - name: upload-vol
        persistentVolumeClaim:
          claimName: board-web-pvc
```

#### 4. board-web-service.yaml

```yaml
apiVersion: v1
kind: Service
metadata:
  name: board-web-service
  namespace: board-web-ns
spec:
  selector:
    app: board-web
  type: ClusterIP
  ports:
    - port: 80
      name: tcp
      targetPort: 80
```

#### 5. board-web-httproute.yaml

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: board-web-redirect
  namespace: board-web-ns
spec:
  parentRefs:
    - name: istio-gateway  ##kubectl get gateway -n istio-system (istio-gateway로 생성)
      namespace: istio-system
      sectionName: http
  hostnames:
    - "www.lab.example.com"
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
  name: board-web-https
  namespace: board-web-ns
spec:
  parentRefs:
    - name: istio-gateway
      namespace: istio-system
      sectionName: https
  hostnames:
    - "www.lab.example.com"
  rules:
    - matches:
        - path: { type: PathPrefix, value: / }
      backendRefs:
        - name: board-web-service
          port: 80
```

#### 확인

![image.png](images/image-110.png)

kubectl get endpoints -n board-web-ns
