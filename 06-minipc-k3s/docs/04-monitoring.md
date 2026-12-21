# 04. 모니터링 · 알림

kube-prometheus-stack(Prometheus, Grafana, Alertmanager)을 Argo CD로 배포하고 알림은 Telegram으로 받는다.

관련 파일: [`manifests/monitoring/`](../manifests/monitoring/)

## Secret

```bash
kubectl create namespace monitoring
kubectl -n monitoring create secret generic alertmanager-telegram --from-literal=token='<TELEGRAM_BOT_TOKEN>'
kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user='admin' --from-literal=admin-password='<PASSWORD>'
```

배포는 gitops 저장소의 `apps/monitoring.yaml`로 Argo CD가 한다.

## values.yaml

[values.yaml](../manifests/monitoring/values.yaml)
- k3s는 컨트롤 플레인이 단일 프로세스이고 kube-proxy는 Cilium이 대신하므로 controller-manager, scheduler, etcd, kube-proxy 수집은 끔
- 보존 7일, `retentionSize: 12GB` (PVC 15Gi), 수집 간격 60초
- `*SelectorNilUsesHelmValues: false`로 `release` 라벨이 없는 ServiceMonitor·PrometheusRule도 읽게 함 (coffee-log 규칙이 무시돼서)
- 직접 만든 규칙과 겹치는 기본 규칙(KubePodCrashLooping, NodeMemoryHighUtilization)은 끔

## Alertmanager → Telegram

[alertmanager-values.yaml](../manifests/monitoring/alertmanager-values.yaml)
- Watchdog, InfoInhibitor는 버림
- info는 24시간, 나머지는 4시간마다 재알림
- 같은 알림·네임스페이스에 critical이 울리는 동안 warning·info는 보내지 않음

테스트

```bash
curl -X POST http://alertmanager.example.com/api/v2/alerts -H 'Content-Type: application/json' -d '[{
  "labels": {"alertname": "TEST", "severity": "warning", "namespace": "test"},
  "annotations": {"summary": "시험 알림", "description": "Alertmanager → 텔레그램 테스트"}
}]'
```

## 알림 규칙

[rules.yaml](../manifests/monitoring/manifests/rules.yaml)에 직접 만든 규칙

- NodeMemoryHigh: 메모리 90% 초과 5분 (critical)
- NodeDiskHigh: 루트 디스크 85% 초과 10분. local-path PVC가 같은 디스크라 PVC 알림도 겸함
- PodCrashLooping, PodNotReady
- GiteaDown: Gitea가 멈추면 Git, CI, 이미지 pull이 모두 멈추므로 critical
- ArgoCDAppDegraded, ArgoCDAppOutOfSync

앱별 규칙은 앱 폴더에 따로 뒀다. ([coffee-log](../manifests/coffee-log/monitoring.yaml), [mattermost](../manifests/mattermost/prometheusrule.yaml))

## Gitea · Argo CD 지표

모니터링 설치 후 Gitea와 Argo CD(controller, repoServer, server)의 `serviceMonitor.enabled`를 `true`로 바꾸고 업그레이드했다.

```bash
helm upgrade gitea gitea-charts/gitea -n gitea --version 12.7.0 -f gitea/values.yaml
helm upgrade argocd argo/argo-cd -n argocd --version 10.18.2 -f argocd/values.yaml
```

`http://prometheus.example.com/targets`에 gitea, argocd 대상이 추가된 것 확인.
