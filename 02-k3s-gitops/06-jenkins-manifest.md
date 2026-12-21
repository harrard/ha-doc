# 2-2. k3s CI/CD 환경 - Jenkins (매니페스트 설치)

#### 네임스페이스 생성 및 istio 사이드카 비활성화

```yaml
##네임스페이스 생성
kubectl create namespace jenkins

##jenkins istio 사이드카 비활성화
kubectl label namespace jenkins istio-injection=disabled
```

#### 1. jenkins-01-serviceAccount.yaml 추가

```yaml
###jenkins-01-serviceAccount.yaml###
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: jenkins-admin
rules:
  - apiGroups: [""]
    resources: ["*"]
    verbs: ["*"]
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: jenkins-admin
  namespace: jenkins
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: jenkins-admin
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: jenkins-admin
subjects:
- kind: ServiceAccount
  name: jenkins-admin
  namespace: jenkins
```

#### 2. jenkins-02-pvc.yaml 추가

```yaml
###jenkins-02-pvc.yaml###
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: jenkins-pvc
  namespace: jenkins
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: longhorn
  resources:
    requests:
      storage: 5Gi
```

#### 3. jenkins-03-deployment.yaml 추가

```yaml
###jenkins-03-deployment.yaml###
apiVersion: apps/v1
kind: Deployment
metadata:
  name: jenkins
  namespace: jenkins
spec:
  replicas: 1
  selector:
    matchLabels:
      app: jenkins-server
  strategy:
    type: Recreate
  template:
    metadata:
      labels:
        app: jenkins-server
    spec:
      securityContext:
            # Note: fsGroup may be customized for a bit of better
            # filesystem security on the shared host
            fsGroup: 1000
            runAsUser: 1000
            ### runAsGroup: 1000
      serviceAccountName: jenkins-admin
      containers:
        - name: jenkins
          image: jenkins/jenkins:lts
          env:
          - name: JENKINS_JAVA_OPTS
            value: "-Duser.timezone=Asia/Seoul"
          - name: TZ
            value: "Asia/Seoul"

          # OPTIONAL: check for new floating-tag LTS releases whenever the pod is restarted:
          imagePullPolicy: Always
          ports:
            - name: httpport
              containerPort: 8080
            - name: jnlpport
              containerPort: 50000
          livenessProbe:
            httpGet:
              path: "/login"
              port: 8080
            initialDelaySeconds: 90
            periodSeconds: 10
            timeoutSeconds: 5
            failureThreshold: 5
          readinessProbe:
            httpGet:
              path: "/login"
              port: 8080
            initialDelaySeconds: 60
            periodSeconds: 10
            timeoutSeconds: 5
            failureThreshold: 3
          volumeMounts:
            - name: jenkins-data
              mountPath: /var/jenkins_home
      volumes:
        - name: jenkins-data
          persistentVolumeClaim:
              claimName: jenkins-pvc
```

#### 4. jenkins-04-service.yaml 추가

```yaml
###jenkins-04-service.yaml###
apiVersion: v1
kind: Service
metadata:
  name: jenkins-service
  namespace: jenkins
  annotations:
      prometheus.io/scrape: 'true'
      prometheus.io/path:   /
      prometheus.io/port:   '8080'
spec:
  selector:
    app: jenkins-server
  type: ClusterIP
  ports:
    - port: 8080
      name: tcp
      targetPort: 8080
    - name: jnlpport
      port: 50000
      targetPort: 50000
```

#### 5. jenkins-istio-httproute.yaml 추가

```yaml
##http redirect
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: jenkins-redirect
  namespace: jenkins
spec:
  parentRefs:
    - name: istio-gateway
      namespace: istio-system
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
  name: harbor-route-https
  namespace: jenkins
spec:
  parentRefs:
    - name: istio-gateway
      namespace: istio-system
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

#### 6. 매니페스트 배포 및 확인

```yaml
#배포
kubectl apply -f jenkins-01-serviceAccount.yaml
kubectl apply -f jenkins-02-pvc.yaml
kubectl apply -f jenkins-03-deployment.yaml
kubectl apply -f jenkins-04-service.yaml
kubectl apply -f jenkins-istio-httproute.yaml

##jenkins pod 로그로 패스워드 확인
#kubectl logs jenkins-UUID -n jenkins
kubectl logs jenkins-7474b9c9b5-2w7zc -n jenkins
<JENKINS_INITIAL_ADMIN_PASSWORD>

##이후
jenkins.lab.example.com 으로 접속
```

![image.png](images/image-78.png)
