# 2-5. k3s 이미지 빌드 파이프 라인 설정

```yaml
##gitea -> Jenkins 빌드 -> kaniko 이미지 빌드 -> harbor 이미지 배포 파이프라인 설정
```

### #1. Jenkins cloud 쿠버네티스 설정

```yaml
Jenkins 관리 -> Cloud -> + New Cloud 선택
Cloude name : kubernetes  임의 이름 추가
Type : kubernetes 선택 후 Create

#Cloud kubernetes Configuration
Name : kubernetes
Kubernetes URL : https://kubernetes.default.svc.cluster.local ##쿠버네티스 svc
Kubernetes Namespace : jenkins -> Test Connection 체크
Jenkins URL : http://jenkins-service.jenkins.svc.cluster.local:8080 ##jenkins svc
이후 Apply -> Save
```

![image.png](images/image-91.png)

![image.png](images/image-92.png)

### #2. harbor 연동을 위한 secret 생성

```
kubectl create secret docker-registry harbor-regcred \
  --docker-server=test-harbor-core.harbor.svc.cluster.local \
  --docker-username=admin \
  --docker-password=<HARBOR_ADMIN_PASSWORD> \
  -n jenkins
```

### #3. Jenkins 빌드를 위한 Jenkinsfile 및 Dockerfile 등 생성 (gitea 저장소 연결된 위치에 생성)

- harbor에 test-project 프로젝트 생성

![image.png](images/image-93.png)

- Jenkinsfile  ##사전 테스트한 Jenkinsfile 수정

```yaml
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
        HARBOR_REGISTRY = "test-harbor-core.harbor.svc.cluster.local"
        HARBOR_PROJECT = "test-project"
        IMAGE_NAME = "test-app"
        DOCKERFILE_PATH = "Dockerfile"
    }

    stages {
        stage('Checkout from Gitea') {
            steps {
                echo "Checking out source code..."
                checkout scm
            }
        }

        stage('Generate Image Tag') {
            steps {
                script {
                    def gitCommit = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
                    env.IMAGE_TAG = gitCommit
                    echo "Image tag will be: ${env.IMAGE_TAG}"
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
                        --destination ${HARBOR_REGISTRY}/${HARBOR_PROJECT}/${IMAGE_NAME}:${IMAGE_TAG} \\
                        --destination ${HARBOR_REGISTRY}/${HARBOR_PROJECT}/${IMAGE_NAME}:latest \\
                        --skip-tls-verify
                    """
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
            echo "Image successfully pushed to Harbor: ${HARBOR_REGISTRY}/${HARBOR_PROJECT}/${IMAGE_NAME}:${IMAGE_TAG}"
        }
        failure {
            echo 'Pipeline failed!!'
        }
    }
}
```

- Dockerfile ##테스트 nginx 이미지

```
###Dockerfile###
FROM nginx:alpine
CMD ["nginx", "-g", "daemon off;"]
```

- gitea에 push

![image.png](images/image-94.png)

![image.png](images/image-95.png)

- Jenkins 프로젝트 빌드 확인 및 harbor 이미지 확인

![image.png](images/image-96.png)

![image.png](images/image-97.png)

![image.png](images/image-98.png)

![image.png](images/image-99.png)

- 빌드 진행시 jnlp 및 kaniko 파드 생성 후 빌드 끝나면 자동 삭제됨
