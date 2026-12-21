# 온프레미스 k3s CNI(Cilium)구성

```

##k3s구성##
OS : Rocky 9.8
CNI : cilium

##초기 설정
echo "net.ipv4.ip_forward=1" >> /etc/sysctl.conf
sysctl -p
sed -i '/.*swap.*/s/^/#/' /etc/fstab
swapoff -a

##firewalld disable로 진행
systemctl stop firewalld && systemctl disable firewalld

##hostname 설정
hostnamectl set-hostname k3s-master01
hostnamectl set-hostname k3s-worker01
hostnamectl set-hostname k3s-worker02

##노드 전체
echo "192.168.122.30 k3s-master01
192.168.122.33 k3s-worker01
192.168.122.34 k3s-worker02" >> /etc/hosts

##k3 config yaml설정
mkdir -p /etc/rancher/k3s
 vi /etc/rancher/k3s/config.yaml
#################################
**임베디드 etcd는 디스크I/O중요해서 경로 아래처럼 ssd사용해서 경로 지정해주는게 좋음
# /etc/rancher/k3s/config.yaml
data-dir: /mnt/fast-ssd/k3s-data
##/etc/rancher/k3s/config.yaml(마스터노드)
cluster-init: true ##임베디드etcd사용
write-kubeconfig-mode: "0644"
flannel-backend: "none"
disable-network-policy: true
disable-kube-proxy: true
disable:
  - traefik
  - servicelb
#kube-proxy-arg:
#  - "ipvs-strict-arp=true"

###########################

##k3s 설치
#첫번째 마스터 노드
curl -sfL https://get.k3s.io |K3S_TOKEN=SECRET sh -s - server 

##비활성화 및 설정확인
journalctl -u k3s | grep -E "flannel|network-policy" ##안나오면 정상 disable

##kube-proxy 미노출시 비활성화
curl -s http://127.0.0.1:10256/healthz

##워커노드
curl -sfL https://get.k3s.io | K3S_TOKEN=SECRET sh -s - agent --server https://<마스터IP OR 호스트네임>:6443

##gateway api 설치 ##(https://gateway-api.sigs.k8s.io/guides/getting-started/#installing-a-gateway-controller) ##cilium 문서 참고
kubectl apply -f https://raw.githubusercontent.com/kubernetes-sigs/gateway-api/v1.4.1/config/crd/standard/gateway.networking.k8s.io_gatewayclasses.yaml
kubectl apply -f https://raw.githubusercontent.com/kubernetes-sigs/gateway-api/v1.4.1/config/crd/standard/gateway.networking.k8s.io_gateways.yaml
kubectl apply -f https://raw.githubusercontent.com/kubernetes-sigs/gateway-api/v1.4.1/config/crd/standard/gateway.networking.k8s.io_httproutes.yaml
kubectl apply -f https://raw.githubusercontent.com/kubernetes-sigs/gateway-api/v1.4.1/config/crd/standard/gateway.networking.k8s.io_referencegrants.yaml
kubectl apply -f https://raw.githubusercontent.com/kubernetes-sigs/gateway-api/v1.4.1/config/crd/standard/gateway.networking.k8s.io_grpcroutes.yaml
~~~~#통합설치(GatewayClass, Gateway, HTTPRoute, ReferenceGrant, GRPCRoute, TLSRoute등)
~~kubectl apply --server-side -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.6.1/standard-install.yaml~~

##확인
kubectl get crd | grep 'gateway.networking.k8s.io'

##Cilium cni 설치(helm)
##--set ingressController.loadbalancerMode=dedicated ** 독립적인 IP 사용시 , shared는 하나로
##--set gatewayAPI.enabled=true **cilium ingress대신 사용할려면 활성화
##helm설치
curl -fsSL -o get_helm.sh https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4
chmod 700 get_helm.sh
./get_helm.sh

##k3s.yaml 환경변수 추가
echo 'export KUBECONFIG=/etc/rancher/k3s/k3s.yaml' >> /etc/profile
. /etc/profile

#cilium repo 추
helm repo add cilium https://helm.cilium.io/
helm repo update
##cilium gateway api용(vxlan -> native모드)
helm install cilium cilium/cilium --version 1.19.0 \
  --namespace kube-system \
  --create-namespace \
  --set kubeProxyReplacement=true \
  --set k8sServiceHost=192.168.122.30 \
  --set k8sServicePort=6443 \
  --set gatewayAPI.enabled=true \
  --set l2announcements.enabled=true \
  --set externalIPs.enabled=true \
  --set ipam.operator.clusterPoolIPv4PodCIDRList="10.42.0.0/16" \
  --set ipam.operator.clusterPoolIPv4MaskSize=24 \
  --set hubble.enabled=true \
  --set hubble.relay.enabled=true \
  --set hubble.ui.enabled=true \
  --set ingressController.enabled=false \
  --set routingMode=native \
  --set autoDirectNodeRoutes=true \
  --set ipv4NativeRoutingCIDR="10.42.0.0/16"

#native모드 적용확인
# 특정 cilium pod 내에서 실행
kubectl get cm -n kube-system cilium-config -o yaml | grep routing-mode ##native확
##ingress로 구성할경우
~~##cilium ingress 용
helm install cilium cilium/cilium --version 1.19.0 \
--namespace kube-system \
--set kubeProxyReplacement=true \
--set k8sServiceHost=192.168.219.201 \
--set k8sServicePort=6443 \
--set l2announcements.enabled=true \
--set externalIPs.enabled=true \
--set ipam.operator.clusterPoolIPv4PodCIDRList="10.42.0.0/16" \
--set ipam.operator.clusterPoolIPv4MaskSize=24 \
--set ingressController.enabled=true  \
--set ingressController.loadbalancerMode=shared \
--set hubble.enabled=true \
--set hubble.relay.enabled=true \
--set hubble.ui.enabled=true~~

##Cilium pod running확인kubectl get pod -A
~~cilium status~~
kubectl get gatewayclass ##cilium gateway확인

##Cilium ipool##
vi cilium-ip-pool.yaml
apiVersion: "cilium.io/v2"
kind: CiliumLoadBalancerIPPool
metadata:
  name: "loadbalancer-ippool"
spec:
  blocks:
    - cidr: "192.168.122.35/32" #사용할 공인IP 
  serviceSelector:
    matchLabels: {}  ##모든 로드밸런서에서 해당IP사용하기위해(gateway api 해당설정없으면 팬딩)
########################################################################
**gateway api를 사용할때 하나의IP로 포트 중복되어 팬딩되는문제로 ip하나 추가
cat cilium-ip-pool.yaml
apiVersion: "cilium.io/v2"
kind: CiliumLoadBalancerIPPool
metadata:
  name: "loadbalancer-ippool"
spec:
  blocks:
    - start: "192.168.122.35"
      stop: "192.168.122.36"
  serviceSelector:
    matchLabels: {}
##############################################################

##Cilium ipool 확인
kubectl get ciliumloadbalancerippools.v2.cilium.io ##kubectl get ippool

##CiliumL2AnnouncementPolicy이 없으면 외부에서 통신이 안됨
kubectl get ciliuml2announcementpolicies -n kube-system ##만약 없으면 추가해줘야함

##cilium-l2-policy.yaml 생성##
vi cilium-l2-policy.yaml
#############################################
apiVersion: cilium.io/v2alpha1
kind: CiliumL2AnnouncementPolicy
metadata:
  name: cilium-l2-policy
  namespace: kube-system
spec:
  externalIPs: true
  loadBalancerIPs: true
  nodeSelector:
    matchLabels: {}
  interfaces:
    - ^enp1s0$   ##통신하는 인터페이스(공인,사설통신할경우 인터페이스 더추가해주면됨)
#    - ^.*$ ##모든 이더넷
##############################################
kubectl apply -f cilium-l2-policy.yaml
```

##cilium cli로 설치 할 경우

```
CILIUM_CLI_VERSION=$(curl -s https://raw.githubusercontent.com/cilium/cilium-cli/main/stable.txt)
CLI_ARCH=amd64
if [ "$(uname -m)" = "aarch64" ]; then CLI_ARCH=arm64; fi
curl -L --fail --remote-name-all https://github.com/cilium/cilium-cli/releases/download/${CILIUM_CLI_VERSION}/cilium-linux-${CLI_ARCH}.tar.gz{,.sha256sum}
sha256sum --check cilium-linux-${CLI_ARCH}.tar.gz.sha256sum
sudo tar xzvfC cilium-linux-${CLI_ARCH}.tar.gz /usr/local/bin
rm cilium-linux-${CLI_ARCH}.tar.gz{,.sha256sum}

##Cilium cni 설치
cilium install --version 1.19.1 --set kubeProxyReplacement=true --set gatewayAPI.enabled=true --set k8sServiceHost=192.168.122.30 --set k8sServicePort=6443 --set l2announcements.enabled=true --set externalIPs.enabled=true --set ipam.operator.clusterPoolIPv4PodCIDRList="10.42.0.0/16" --set ipam.operator.clusterPoolIPv4MaskSize=24 --set ingressController.enabled=true  --set ingressController.loadbalancerMode=shared

```

##테스트 nginx 서비스

```
##cat nginx-deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx-app
spec:
  replicas: 2
  selector:
    matchLabels:
      app: nginx-app
  template:
    metadata:
      labels:
        app: nginx-app
    spec:
      containers:
      - name: nginx
        image: nginx:latest
        ports:
        - containerPort: 80

##cat nginx-svc.yaml
apiVersion: v1
kind: Service
metadata:
  name: nginx-service
spec:
  selector:
    app: nginx-app
  ports:
    - protocol: TCP
      port: 80
      targetPort: 80
  type: ClusterIP
  
  
 ## cat gateway-nginx.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: cilium-gateway
  namespace: default
spec:
  gatewayClassName: cilium
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: All

## cat nginx-httproute.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: nginx-route
  namespace: default
spec:
  parentRefs:
  - name: cilium-gateway
  hostnames:
  - "www.lab.example.com"
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: nginx-service
      port: 80

kubectl get gateway ##확인
curl www.lab.example.com
```

## hubble접속 해서 확인

```
~~cilium hubble enable --ui

cilium status~~

##외부에서 접속 확인을 위해 임시로 nodeport적용
kubectl patch svc hubble-ui -n kube-system -p '{"spec": {"type": "NodePort"}}'
 kubectl get svc  -n kube-system
```

![image.png](images/image-151.png)

**외부 ping안될 경우 coredns forward를 직접 dns입력(외부로 안나갈 경우 jenkins제대로 설치안됨) 

```
##coredns 영역 forword
kubectl -n kube-system edit configmap coredns
forward . 8.8.8.8 1.1.1.1 ##/etc/resolv.conf대신 dns추가
##재시작
kubectl -n kube-system rollout restart deployment coredns

##ping 정상 확인
 kubectl run dns-test --rm -it --image=busybox --restart=Never -- nslookup www.google.co.kr
```
