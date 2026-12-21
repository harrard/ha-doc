# 1-3. k3s 분산스토리지 - longhorn

#### longhorn 스토리지 설치

```yaml
##k3s 각 노드 iscsi 설치 
dnf install iscsi-initiator-utils -y
systemctl enable --now iscsid
systemctl status iscsid

##longhron설치 (helm)
helm repo add longhorn https://charts.longhorn.io
helm repo update

helm show values longhorn/longhorn > longhorn_values.yaml

#네임스페이스 생성
kubectl create ns longhorn-system

#longhorn_values.yaml 수정
vi longhorn_values.yaml
#########################################
defaultSettings:
  storageOverProvisioningPercentage: 200
  defaultReplicaCount: 2 ##테스트로 1로 하고했음
  defaultDataPath: "/data/longhorn-vol" ##longhorn-vol은 따로 만들어주지 않아도됨
  replicaSoftAntiAffinity: true  ##스토리지 볼륨 복제본 다른 워커노드에 분산 배치
  defaultDataLocality: best-effort ##성능 향상 (I/O 로컬 처리) 
  storageMinimalAvailablePercentage: 5 ##기본값25%-> 테스트를위한 5%를 제외한 전부 활용으로 설
  ui:
    # -- Service type for Longhorn UI. (Options: "ClusterIP", "NodePort", "LoadBalancer", "Rancher-Proxy")
    type: NodePort ##ClusterIP -> NodePort로 변경
    nodePort: 32000
#########################################

#설치
helm install longhorn longhorn/longhorn -n longhorn-system -f longhorn_values.yaml
#helm install longhorn longhorn/longhorn -n longhorn-system --set defaultSettings.defaultDataLocality="best-effort" --set defaultSettings.defaultDataPath="/data/longhorn-vol" --set defaultSettings.replicaSoftAntiAffinity="true" --set service.ui.type=NodePort --set service.ui.nodePort=30080 
#helm install longhorn longhorn/longhorn --namespace longhorn-system --create-namespace \--set service.ui.type=NodePort

#확인
kubectl get all -n longhorn-system
 
#longhorn 접속 확인
[root@k3s-master01 longhorn]# kubectl get svc -n longhorn-system |grep frontend
longhorn-frontend            NodePort    10.43.238.221   <none>        80:31901/TCP   119m

```
