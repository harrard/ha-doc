# 2-6. k3s 이미지 빌드 파이프 라인 및  ArgoCD를 통한 배포 설정

### #1. argocd 설치 (helm)

```
kubectl create ns argocd
helm repo add argocd https://argoproj.github.io/argo-helm
helm repo update

helm search repo argocd

helm show values argocd/argo-cd  > argocd-values.yaml
```

```yaml
###argocd-values.yaml###
global:
  # -- Default domain used by all components
  ## Used for ingresses, certificates, SSO, notifications, etc.
  domain: argocd.example.com -> argocd.lab.example.com #변경
  params:
    server.insecure: true ##params: 밑에 추가,argocd는 http 통신을 위한 설정
#####################

```

```yaml
**helm 설치후 insecure변경할려면 
kubectl edit configmap argocd-cmd-params-cm -n argocd
  server.insecure: "true" ##data에 추가
##디플로이먼트 재시작
kubectl rollout restart deployment argocd-server -n argocd

```

```yaml
#설치
helm install argocd argocd/argo-cd -n argocd -f argocd-values.yaml

#패스워드 확인
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d
```

```yaml
##접속을 위한 argocd httproute 적용
###argocd-istio-httproute.yaml###
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: argocd-route
  namespace: argocd
spec:
  parentRefs:
    - name: multi-gateway # 이전에 만든 Gateway 이름과 일치해야 함
      namespace: istio-system
      sectionName: https # Gateway 설정의 name: https만 연결
        #sectionName: http # Gateway 설정의 name: http만 연결
  hostnames:
    - "argocd.lab.example.com"
  rules:
    - matches:
        - path: { type: PathPrefix, value: / }
      backendRefs:
        - name: argocd-server
          port: 80
```

```yaml
#적용
kubectl apply -f argocd-istio-httproute.yaml
```

#접속확인 (admin / 초기비밀번호 : kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d)

![image.png](images/image-100.png)

### #2. 배포를 위한 사전 gitea 저장소에 배포 deployment 추가

```yaml
###deployment.yaml###
apiVersion: apps/v1
kind: Deployment
metadata:
  name: test-app-deployment
  labels:
    app: test-app
spec:
  replicas: 2
  selector:
    matchLabels:
      app: test-app
  template:
    metadata:
      labels:
        app: test-app
    spec:
      containers:
      - name: test-app
        image: harbor.lab.example.com/test-project/test-app:12345
        ports:
        - containerPort: 80
```

![image.png](images/image-101.png)

### #3. 기존 Jenkinsfile 수정 및 Jenkins  CREDENTIALS 생성

```yaml
##Jenkinsfile## 수정 후 git push

pipeline {
    agent {
        kubernetes {
            yaml """
apiVersion: v1
kind: Pod
spec:
  containers:
  - name: kaniko
    image: gcr.io/kaniko-project/executor:debug
    imagePullPolicy: Always
    command:
    - sleep
    args:
    - 99d
    tty: true
    volumeMounts:
      - name: harbor-registry-secret
        mountPath: /kaniko/.docker/
  volumes:
    - name: harbor-registry-secret
      secret:
        secretName: harbor-regcred
        items:
          - key: .dockerconfigjson
            path: config.json
"""
        }
    }

    environment {
        // --- 수정된 부분: 두 개의 레지스트리 주소 정의 ---
        HARBOR_INTERNAL_REGISTRY = "test-harbor-core.harbor.svc.cluster.local"
        HARBOR_EXTERNAL_REGISTRY = "harbor.lab.example.com"

        HARBOR_PROJECT = "test-project"
        IMAGE_NAME = "test-app"
        DOCKERFILE_PATH = "Dockerfile"
        GITOPS_REPO_URL = "http://gitea-http.gitea.svc.cluster.local:3000/admin/test-lab.git"
        GITOPS_REPO_CREDENTIALS_ID = "gitea_credentials"
        K8S_MANIFEST_PATH = "deployment.yaml"
    }

    stages {
        stage('Checkout from Gitea') {
            steps {
                echo "Checking out source code..."
                checkout scm
            }
        }

        stage('Generate Image Tag & Names') {
            steps {
                script {
                    def gitCommit = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
                    env.IMAGE_TAG = gitCommit

                    // --- 수정된 부분: 내부용/외부용 전체 이미지 이름 생성 ---
                    env.INTERNAL_FULL_IMAGE_NAME = "${HARBOR_INTERNAL_REGISTRY}/${HARBOR_PROJECT}/${IMAGE_NAME}"
                    env.EXTERNAL_FULL_IMAGE_NAME = "${HARBOR_EXTERNAL_REGISTRY}/${HARBOR_PROJECT}/${IMAGE_NAME}"

                    echo "Image tag will be: ${env.IMAGE_TAG}"
                    echo "Image for pushing (internal): ${env.INTERNAL_FULL_IMAGE_NAME}:${env.IMAGE_TAG}"
                    echo "Image for pulling (external): ${env.EXTERNAL_FULL_IMAGE_NAME}:${env.IMAGE_TAG}"
                }
            }
        }

        stage('Build and Push with Kaniko') {
            steps {
                container(name: 'kaniko') {
                    echo "Building Docker image with Kaniko..."
                    sh """
                    /kaniko/executor \\
                        --context `pwd` \\
                        --dockerfile ${DOCKERFILE_PATH} \\
                        --destination ${INTERNAL_FULL_IMAGE_NAME}:${IMAGE_TAG} \\
                        --destination ${INTERNAL_FULL_IMAGE_NAME}:latest \\
                        --skip-tls-verify
                    """
                }
            }
        }

        stage('Update K8s Manifest in GitOps Repo') {
            steps {
                echo "Updating Kubernetes manifest..."
                 withCredentials([usernamePassword(credentialsId: GITOPS_REPO_CREDENTIALS_ID, usernameVariable: 'GIT_USERNAME', passwordVariable: 'GIT_PASSWORD')]) {
                    sh "git clone http://${GIT_USERNAME}:${GIT_PASSWORD}@gitea-http.gitea.svc.cluster.local:3000/admin/test-lab.git gitops-repo"

                    dir('gitops-repo') {
                        // --- 수정된 부분: sed 명령어에서 외부 주소를 사용하도록 변경 ---
                        // deployment.yaml에는 반드시 노드가 접근 가능한 외부 주소를 기록해야 합니다.
                        sh """
                        sed -i 's|image: ${HARBOR_EXTERNAL_REGISTRY}/${HARBOR_PROJECT}/${IMAGE_NAME}:.*|image: ${EXTERNAL_FULL_IMAGE_NAME}:${IMAGE_TAG}|g' ${K8S_MANIFEST_PATH}
                        """

                        sh "git config user.email 'admin@lab.example.com'"
                        sh "git config user.name 'admin'"

                        script {
                            def changes = sh(script: 'git status --porcelain', returnStdout: true).trim()

                            if (changes) {
                                echo "Changes detected in manifest file. Committing and pushing..."
                                sh "git add ${K8S_MANIFEST_PATH}"
                                sh "git commit -m 'Update image to ${IMAGE_NAME}:${IMAGE_TAG} [ci skip]'"
                                sh "git pull --rebase origin main"
                                sh "git push origin main"
                            } else {
                                echo "No changes detected in manifest file. Skipping commit."
                            }
                        }
                    }
                }
            }
        }
    }

    post {
        always {
            echo 'Pipeline finished.'
            cleanWs()
        }
        success {
            echo "Image successfully"
        }
        failure {
            echo 'Pipeline failed!!'
        }
    }
}

```

```yaml
##Jenkins gitea연동을 위한 credentials 생성
Jnekins 관리 -> Credentials -> System -> Global credentials
Kind : Username with password
Username : admin ##gitea계정
Password : gitea패스워드
ID : gitea_credentials ##임의생성이지만 Jenkinsfile GITOPS_REPO_CREDENTIALS_ID = "gitea_credentials" 동일ID값으로 작성
```

### #3. ArgoCD 설정

```yaml
##레포지토리 연동##
Settings -> Repositories -> + CONNECT REPO 클릭

Choose your connection method: VIA HTTP/HTTPS  선택
Name (optional) : test-app #임의
default : Project 선택
Repository URL : http://gitea-http.gitea.svc.cluster.local:3000/admin/test-lab #gitea
이후 CONNECT 클릭
```

![image.png](images/image-102.png)

![image.png](images/image-103.png)

```yaml
##어플리케이션 연동##
Applications -> + NEW APP -> EDIT AS YAML 클릭
```

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: test-app
spec:
  destination:
    namespace: default
    server: https://kubernetes.default.svc
  source:
    path: .
    repoURL: http://gitea-http.gitea.svc.cluster.local:3000/admin/test-lab.git
    targetRevision: HEAD
  sources: []
  project: default
  syncPolicy:
    syncOptions: []
    automated:
      prune: false
      selfHeal: false
      enabled: true
```

![image.png](images/image-104.png)

![image.png](images/image-105.png)

![image.png](images/image-106.png)

![image.png](images/image-107.png)

![image.png](images/image-108.png)

정상 배포 확인

gitea 연동된 소스 코드 변경 → Jenkins 파이프라인 트리거 발생 하여 test-app 이미지를 kaniko를 통해 빌드 후 harbor에 push , argocd로 최종 deployment 배포
