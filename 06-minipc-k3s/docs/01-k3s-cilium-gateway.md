# 01. k3s · Cilium · Gateway API

k3s 기본 구성요소(flannel, kube-proxy, Traefik, ServiceLB)를 끄고 Cilium으로 CNI, kube-proxy 대체, LoadBalancer IP 광고를 처리했다.
외부 진입은 Ingress 대신 Gateway API 하나로 두고 서비스마다 HTTPRoute를 붙였다.

관련 파일: [`manifests/platform/`](../manifests/platform/)

## k3s 설치

설정 파일을 먼저 두고 설치한다. ([k3s-config.yaml](../manifests/platform/k3s-config.yaml))

```yaml
flannel-backend: "none"
disable-network-policy: true
disable-kube-proxy: true
disable:
  - traefik
  - servicelb
cluster-cidr: "10.42.0.0/16"
service-cidr: "10.43.0.0/16"
```

```bash
sudo mkdir -p /etc/rancher/k3s
sudo cp k3s-config.yaml /etc/rancher/k3s/config.yaml
curl -sfL https://get.k3s.io | sh -s - server

echo 'export KUBECONFIG=/etc/rancher/k3s/k3s.yaml' >> ~/.bashrc
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

## Gateway API CRD

Cilium에서 `gatewayAPI.enabled=true`를 쓰려면 CRD가 먼저 있어야 해서 Cilium보다 먼저 설치했다.

```bash
kubectl apply --server-side -f \
  https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.6.3/standard-install.yaml
```

## Cilium

```bash
helm repo add cilium https://helm.cilium.io/
helm install cilium cilium/cilium --version 1.20.4 \
  --namespace kube-system \
  --set kubeProxyReplacement=true \
  --set k8sServiceHost=192.168.0.10 \
  --set k8sServicePort=6443 \
  --set gatewayAPI.enabled=true \
  --set l2announcements.enabled=true \
  --set externalIPs.enabled=true \
  --set ipam.mode=cluster-pool \
  --set ipam.operator.clusterPoolIPv4PodCIDRList="{10.42.0.0/16}" \
  --set ipam.operator.clusterPoolIPv4MaskSize=24 \
  --set hubble.enabled=false \
  --set ingressController.enabled=false \
  --set routingMode=tunnel \
  --set tunnelProtocol=vxlan \
  --set operator.replicas=1
```

- kube-proxy를 껐기 때문에 `kubeProxyReplacement=true`로 Service 처리를 Cilium이 맡고, API 서버 주소(`k8sServiceHost`)를 직접 지정해야 한다.
- `l2announcements`는 MetalLB 대신 LoadBalancer IP를 ARP로 광고하는 용도.
- 단일 노드라 operator는 1개.

## LoadBalancer IP 풀 · L2 광고

```bash
kubectl apply -f cilium-ip-pool.yaml     # 192.168.0.11/32 하나만 사용
kubectl apply -f cilium-l2-policy.yaml   # enp2s0 에서 ARP 광고
```

## 공용 Gateway

`gateway` 네임스페이스에 Gateway `home` 하나를 만들고 모든 네임스페이스의 HTTPRoute를 받게 했다. ([gateway.yaml](../manifests/platform/gateway.yaml))
Cilium이 Gateway용 LoadBalancer Service를 만들면서 IP 풀의 `192.168.0.11`을 받는다.

```bash
kubectl apply -f gateway.yaml
kubectl -n gateway get gateway home      # PROGRAMMED=True
curl -i http://192.168.0.11/             # HTTPRoute가 없을 때는 404
```

## 클러스터 내부 DNS

러너나 k3s 이미지 pull처럼 클러스터 안에서도 `*.example.com`이 Gateway IP로 가야 해서 CoreDNS에 hosts를 추가했다. ([coredns-custom.yaml](../manifests/platform/coredns-custom.yaml))

```bash
kubectl apply -f coredns-custom.yaml
kubectl -n kube-system rollout restart deploy/coredns
kubectl run -it --rm dns --image=busybox:1.36 --restart=Never -- nslookup gitea.example.com
```

LAN의 다른 PC는 hosts 파일에 추가해서 접속했다.

```
192.168.0.11 gitea.example.com argocd.example.com grafana.example.com prometheus.example.com alertmanager.example.com coffee.example.com mm.example.com
```
