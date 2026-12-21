# 08. Cloudflare Tunnel

공유기 포트를 열지 않고 외부에서 접속하려고 Cloudflare Tunnel을 썼다.
SSH는 호스트에 설치한 cloudflared로 연결했고, k3s 안에도 cloudflared를 Deployment로 띄웠다.

관련 파일: [`manifests/cloudflare/cloudflared.yaml`](../manifests/cloudflare/cloudflared.yaml)

## SSH 외부 접속 (호스트 cloudflared)

```bash
sudo mkdir -p --mode=0755 /usr/share/keyrings
curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg | sudo tee /usr/share/keyrings/cloudflare-main.gpg >/dev/null
echo 'deb [signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared any main' \
  | sudo tee /etc/apt/sources.list.d/cloudflared.list
sudo apt update && sudo apt install -y cloudflared

cloudflared tunnel login
cloudflared tunnel create ubuntu-ssh
cloudflared tunnel route dns ubuntu-ssh ssh.example.com
```

`~/.cloudflared/config.yml`

```yaml
tunnel: <TUNNEL_ID>
credentials-file: /home/user/.cloudflared/<TUNNEL_ID>.json
ingress:
  - hostname: ssh.example.com
    service: ssh://localhost:<SSH_PORT>
  - service: http_status:404
```

```bash
sudo cloudflared --config /home/user/.cloudflared/config.yml service install
sudo systemctl enable --now cloudflared
```

sshd 포트는 22에서 바꿨다.

Windows 클라이언트

```powershell
winget install Cloudflare.cloudflared
```

`%USERPROFILE%\.ssh\config`

```
Host homelab
    HostName ssh.example.com
    User user
    Port <SSH_PORT>
    ProxyCommand C:\Program Files (x86)\cloudflared\cloudflared.exe access ssh --hostname %h
```

Cloudflare Zero Trust → Access → Applications → Self-hosted에 `ssh.example.com`을 추가하고 이메일 인증을 걸었다.

## k3s cloudflared

`cloudflare` 네임스페이스에 Deployment로 띄우고 터널 토큰은 Secret에서 읽는다.
토큰 방식이라 공개할 호스트명과 연결할 서비스는 Cloudflare 대시보드에서 정한다.

```bash
kubectl create namespace cloudflare
kubectl -n cloudflare create secret generic cloudflared-token --from-literal=token='<TUNNEL_TOKEN>'
kubectl apply -f cloudflared.yaml
```

Prometheus와 Alertmanager 웹은 로그인이 없어서 외부 연동에서는 빼고 내부에서만 접근하도록 했다.
