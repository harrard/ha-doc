# 2-4. k3s CI/CD 환경 - Jenkins/gitea(webhook)

#### Jenkins 사전 플러그인 설치

```
Kubernetes
Kubernetes CLI
Pipeline
Git
Gitea Plugin 
Multibranch Scan Webhook Trigger
ssh agent
```

#### gitea 저장소 생성 및 테스트 Jenkinsfile 추가

- git push로 example → web저장소에 Jenkinsfile push함

#example계정의 web저장소 생성

![image.png](images/image-79.png)

#테스트 Jenkinsfile

```
pipeline {
    agent any
    stages {
        stage('Checkout') {
            steps {
                echo "Checking gitea(example)..."
            }
        }
    }
}

```

#### gitea 토큰 생성

- 계정 → 설정 → 어플리케이션
- 토큰 이름 [ gitea-token] 입력(임의) / Read and Write 전체 선택 후 토큰 생성
- 생성한 토큰 키값 따로 메모장에 복사 ( jenkins 연동 설정시 사용)

![image.png](images/image-80.png)

#### Jenkins Gitea Servers 설정

- Jenkins 관리 → System → Gitea Servers
- Name [ gitea server ] 임의 이름 추가 , Server URL [ http://gitea-http.gitea.svc.cluster.local:3000 ] gitea svc 및 포트
- Manage hooks → + Add → Jenkins → Kind [ Gitea Personal Access Token ] → Token [ gitea에서 복사한 토큰값] → ID [ gitea-token ] 임의 ID명 추가 , Description [ gitea token ] 임의 설명 추가 → Add → Save

![image.png](images/image-81.png)

![image.png](images/image-82.png)

#### 테스트를 위한 Jenkins 프로젝트 생성

- 새로운 아이템 → Multibranch Pipeline 선택 → 이름은 임의로 test-project

![image.png](images/image-83.png)

![image.png](images/image-84.png)

- Branch Sources → Add source → Gitea 선택
- Credentials 생성한 [gitea token] 선택 , Owner (gitea계정) [admin] 입력 , Repository는 Owner입력시 자동 추가됨
- Behaviours Discover pull requests from origin,Discover pull requests from forks 제거
- Discover branches [ All branches ] 선택
- Add → Filter by name (with regular expression) 선택 → Regular expression (main.*) ****변경

![image.png](images/image-85.png)

- Mode는 설정 그대로
- Scan Multibranch Pipeline Triggers : Periodically if not otherwise run체크 해제, Scan by webhook 체크

* Periodically if not otherwise run 체크 시 git push 이후에도 계속 빌드되어서 해제

- Trigger token [gitea-token] 임의 추가 후 Apply → Save
- Trigger token의 ?클릭하면 Mutilbranch Scan Webhook Trigger URL 설정 예시 표시(The token to match with webhook token. Receive any HTTP request, JENKINS_URL/multibranch-webhook-trigger/invoke?token=[Trigger token] If a token match, than a multibranch scan will bi triggered.)

#### jenkins → gitea webhook 접근 권한 허용 (gitea helm 설정)

- jenkins 파드의 IP가 gitea로의 접근 권한이 없기 때문에 대역 허용 설정 안하면 웹훅 에러 아래와 같이 발생

![image.png](images/image-86.png)

- gitea helm values.yaml 수정

```yaml
gitea:
  config:
    webhook:  ##추가
      #ALLOWED_HOST_LIST: "jenkins-service.jenkins.svc.cluster.local,10.43.118.103"
      ALLOWED_HOST_LIST: "*" ##추가 (테스트로 전체허용)
      
helm upgrade gitea gitea-charts/gitea -n gitea -f gitea-values.yaml
```

#### gitea webhook 추가

- 생성한 저장소 → 설정 → 웹훅 → Webhook 추가 → Gitea 선택
- 대상 URL [ http://jenkins-service.jenkins.svc.cluster.local:8080/multibranch-webhook-trigger/invoke?token=gitea-token ] 입력 후 Webhook 추가
- 이후 추가 한 웹훅에서 전달 시험 후 정상 동작 확인

![image.png](images/image-87.png)

- Test Push Event 후 아래 이미지 처럼 나오면 정상 연동

![image.png](images/image-88.png)

#### Jenkins 연동 완료

![image.png](images/image-89.png)

![image.png](images/image-90.png)
