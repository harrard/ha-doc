#!/usr/bin/env bash
export HOME=/home/user
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml     # k3s 기본 경로면 /etc/rancher/k3s/k3s.yaml
/home/user/.hermes/profiles/rocky/scripts/ns-detail.sh gitea
echo
echo "---"
echo
/home/user/.hermes/profiles/rocky/scripts/ns-detail.sh argocd
echo
echo "---"
echo
/home/user/.hermes/profiles/rocky/scripts/ns-detail.sh mattermost
echo
echo "---"
echo
/home/user/.hermes/profiles/rocky/scripts/ns-detail.sh coffee-log
echo
echo "---"
echo
/home/user/.hermes/profiles/rocky/scripts/ns-detail.sh monitoring
echo
echo "---"
echo
/home/user/.hermes/profiles/rocky/scripts/ns-detail.sh kube-system
echo
echo "---"
echo
/home/user/.hermes/profiles/rocky/scripts/ns-detail.sh cloudflare



