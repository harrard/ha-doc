# 1-1. k3s 설치 및 환경 구성 - (cailco / mettallb / istio )

#### 구성 환경

```yaml
OS : rockylinux 9버전
<마스터노드>
192.168.122.30 k3s-master01
<워커노드>
192.168.122.31 k3s-worker01
192.168.122.32 k3s-worker02

CNI : cailco
L2 로드밸런서(external) : mettalb
ingress : istio Gateway ,HTTPRoute(Gateway API)

볼륨분산스토리지 : longhorn /data영역 100GB
```

#### 초기 설정 및 k3s 설치

```yaml
##마스터1대(sqlite) / 노드 2대##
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
192.168.122.31 k3s-worker01
192.168.122.32 k3s-worker02" >> /etc/hosts

#마스터 노드
mkdir -p /etc/rancher/k3s
echo 'write-kubeconfig-mode: "0644"
flannel-backend: "none"
disable-network-policy: true
disable:
  - traefik
  - servicelb
kube-proxy-arg:
  - "ipvs-strict-arp=true"
  - "proxy-mode=ipvs"' >> /etc/rancher/k3s/config.yaml

#마스터 노드 k3s 설치
curl -sfL https://get.k3s.io |K3S_TOKEN=SECRET sh -s - server 

#각 워커 노드 k3s 설치
curl -sfL https://get.k3s.io | K3S_TOKEN=SECRET sh -s - agent --server https://<마스터IP OR 호스트네임>:6443

```

#### calico 설치

```yaml
#helm 추가
helm repo add projectcalico https://docs.tigera.io/calico/charts
helm repo update

#vaules 설정
cat > calico_values.yaml <<EOF
installation:
  kubernetesProvider: ""
  cni:
    type: Calico
  calicoNetwork:
    bgp: Disabled
    ipPools:
    - cidr: 10.42.0.0/16
      encapsulation: VXLANCrossSubnet # 성능 최적화
      natOutgoing: Enabled           # 파드 외부 통신 허용
      nodeSelector: all()            # 모든 노드 적용
EOF

#네임스페이스 생성
kubectl create namespace tigera-operator
#calico 설치
helm install calico projectcalico/tigera-operator --version v3.31.4 -f calico_values.yaml --namespace tigera-operator
```

#### gateway api 설치(Istio Gateway API)

- [https://istio.io/latest/docs/tasks/traffic-management/ingress/gateway-api/](https://istio.io/latest/docs/tasks/traffic-management/ingress/gateway-api/)

```
#설치
kubectl get crd gateways.gateway.networking.k8s.io &> /dev/null || \
  { kubectl kustomize "github.com/kubernetes-sigs/gateway-api/config/crd?ref=v1.4.0" | kubectl apply -f -; }

#확인
kubectl get crd | grep 'gateway.networking.k8s.io'
```

#### metallb 설치

```yaml
#helm 추가 및 설치
helm repo add metallb https://metallb.github.io/metallb
helm repo update
helm install metallb metallb/metallb -n metallb-system --create-namespace
```

```yaml
#metallb ip pool 추가

cat > lb-ippool.yaml << EOF
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: lb-ip-pool
  namespace: metallb-system
spec:
  addresses:
  - 192.168.122.34-192.168.122.35
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: l2-advertisement
  namespace: metallb-system
spec:
  ipAddressPools:
  - lb-ip-pool
EOF

#metallb ippool 적용
kubectl apply -f  lb-ippool.yaml

#확인
kubectl get ipaddresspool -n metallb-system
```

#### istio 설치

```yaml
#helm 추가
helm repo add istio https://istio-release.storage.googleapis.com/charts
helm repo update

#istio 설치
helm install istio-base istio/base -n istio-system --set defaultRevision=default --create-namespace

helm install istiod istio/istiod -n istio-system --wait

* Istio Gateway : Gateway + VirtualService
* Istio Gateway API : Gateway + HTTPRoute
* gateway api로 istio/gateway는 따로 설치안해줘도됨

#확인
kubectl get svc -n istio-system
```
