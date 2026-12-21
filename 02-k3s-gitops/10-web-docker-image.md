# 4-1. 웹환경을 위한 도커 이미지 빌드

#### Dockerfile

```yaml
FROM php:8.4-apache

RUN apt-get update && apt-get install -y \
    libxml2-dev \
    libonig-dev \
    && rm -rf /var/lib/apt/lists/*

RUN docker-php-ext-install \
    pdo_mysql \
    mysqli \
    mbstring \
    xml

COPY . /var/www/html/
RUN mkdir -p /var/www/html/uploads && \
       chown -R www-data:www-data /var/www/html && \
       chmod -R 755 /var/www/html/uploads
```

#### .dockerignore

```yaml
vi .dockerignore
bak
.git
.log
Dockerfile
```

#### 도커 이미지 빌드 및 확인

```yaml
docker build -t harbor.lab.example.com/images/board-web:v1 .

docker run -d -p 8080:80 --name board-web harbor.lab.example.com/images/board-web:v1
```

#### 빌드 이미지 harbor 레지스트리에 추가

```yaml
#daemon.json에 harbor 도메인추가
cat > /etc/docker/daemon.json << EOF
{
  "insecure-registries": ["harbor.lab.example.com"] 
}
EOF

##도커 재시작
systemctl restart docker

#hosts추가
echo "192.168.122.34 harbor.lab.example.com" >> /etc/hosts

#harbor 로그인
root@localhost docker_file]#  docker login harbor.lab.example.com
Username: admin
Password:

WARNING! Your credentials are stored unencrypted in '/root/.docker/config.json'.
Configure a credential helper to remove this warning. See
https://docs.docker.com/go/credential-store/

Login Succeeded

```

#### 빌드 이미지 harbor 저장소에 push

```yaml
docker push harbor.lab.example.com/images/board-web:v1
```

![image.png](images/image-109.png)
