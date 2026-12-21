# 1-2. k3s 사설SSL 인증서 설정 / gateway api 생성

#### 테스트 환경을 위한 사설SSL인증서 생성

```yaml
##https 접속을 위한 테스트 self signed certificate 생성##

##인증서

# CA 개인키 생성 (4096비트, 패스워드 없음)
openssl genrsa -out ca.key 4096

# CA 인증서 생성 (자체 서명)
openssl req -x509 -new -nodes -key ca.key -sha256 -days 3650 -out ca.crt \
  -subj "/C=KR/ST=Seoul/L=Seoul/O=MyOrg/OU=Dev/CN=Kuberexample Root CA"

# private key 생성 (서버용)
openssl genrsa -out lab.key 4096

# CSR 생성 (서버용)
openssl req -new -key lab.key -out lab.csr \
  -subj "/C=KR/ST=Seoul/L=Seoul/O=MyOrg/OU=Dev/CN=*.lab.example.com"

# v3_ext 파일 생성 (CA 역할 및 SAN 설정)
cat <<EOF > v3_ca.ext  
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:TRUE, pathlen:0 
keyUsage = digitalSignature, keyCertSign, cRLSign 
extendedKeyUsage = serverAuth, clientAuth
subjectAltName = @alt_names

[alt_names]
DNS.1 = lab.example.com
DNS.2 = *.lab.example.com
EOF

# 서버 인증서 생성 (CA로 서명, CA 역할 확장 파일 사용)
openssl x509 -req -in lab.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
  -out lab.crt -days 365 -sha256 -extfile v3_ca.ext

#인증서 secret 등록
#istio를 사용하여 harbor https를 접근 하기 때문에 네임스페이스 (istio-system)으로 secret생성
kubectl create secret tls lab-tls \
  --cert=lab.crt \
  --key=lab.key \
  -n istio-system
  
#확인
 kubectl get secret -nistio-system|grep istio-ca-secret
```

#### 테스트할 노드 혹은 접속 테스트서버에 추가

```yaml
##테스트 서버에 인증서 신뢰 설정
# 인증서 CA 복사
 cp -rp lab.crt /etc/pki/ca-trust/source/anchors
# 신뢰  저장소 업데이트
update-ca-trust extract

이후 CURL확인

#우분투계열 경로
 cp -rp lab.crt /usr/local/share/ca-certificates/
sudo update-ca-certificates
```

#### 테스트  환경에 공용으로 사용할 gateway api 생성

```yaml
#gatewayclass 확인 (istio)
kubectl get gatewayclass

##total-istio-gateway.yaml##
vi total-istio-gateway.yaml
###########################
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: istio-gateway
  namespace: istio-system
spec:
  gatewayClassName: istio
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

#apply
kubectl apply -f total-istio-gateway.yaml

#확인
kubectl get svc -n istio-system
```
