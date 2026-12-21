# AWS site to site vpn 테스트

```

###온프레미스 역할(서울리전)###
#구조
VPC CIDR : 10.0.0.0/16
퍼블릭 서브넷 : 10.0.0.0/24
프라이빗 서브넷: 10.0.1.0/24
퍼블릭 연결 -> openswan EC2 + EIP
프라이빗 연결 -> 테스트 EC2

1. VPC 생성
이름 태그 : onprem-vpc
IPv4 CIDR : 10.0.0.0/16

2. 인터넷 게이트웨이 생성
이름 태그 : onprem-igw
[인터넷 게이트웨이 생성] -> 생성한 onprem-igw 선택 -> 작업 -> VPC에 연결 -> onprem-vpc 선택 -> [인터넷 게이트웨이 연결]

3. 서브넷 생성
VPC ID -> onprem-vpc 선택
#퍼블릭 서브넷
서브넷 이름 : onprem-public-subnet
가용 영역 : ap-northeast-2a
IPv4 서브넷 CIDR : 10.0.0.0/24
#프라이빗 서브넷
새 서브넷 추가
서브넷 이름 : onprem-private-subnet
가용 영역 : ap-northeast-2a
IPv4 서브넷 CIDR : 10.0.1.0/24
[서브넷 생성]

4. 라우팅 테이블 생성 및 설정
#퍼블릭 라우팅 테이블
이름 : onprem-public-rt
VPC : onprem-vpc 선택
생성된 onprem-public-rt 선택 -> 라우팅 탭 -> 라우팅 편집 클릭 -> 라우팅 추가
대상 : 0.0.0.0/0 -> 인터넷 게이트웨이 -> 생성한 onprem-igw 선택 -> 변경 사항 저장
생성된 onprem-public-rt 선택 -> 서브넷 연결  -> 서브넷 연결 편집 -> onprem-public-subnet 선택 -> 연결 저장
#프라이빗 라우팅 테이블
이름 : onprem-private-rt
VPC : onprem-vpc 선택
생성된 onprem-private-rt 선택 -> 서브넷 연결  -> 서브넷 연결 편집 -> onprem-private-subnet 선택 -> 연결 저장

5. EC2 인스턴스 생성
#openswan EC2 생성
이름 및 태그 : onprem-openswan-ec2
AMI : 아마존 2023
인스턴스 : t3-micro
키페어 : 키페어 없음 ##테스트로 따로 안만듬
[ 네트워크 설정 ] -> 편집 
VPC -> onprem-vpc 선택
서브넷 -> onprem-public-subnet 선택
보안 그룹 생성 -> 보안 그룹 이름 : onprem-openswan-sg
[ 인바운드 보안 그룹 규칙 설정 ]
SSH | 22 | 0.0.0.0/0 ##일단 테스트로 전체 허용
사용자 지정 UDP | 500 | 0.0.0.0/0 ##IKE 포트
사용자 지정 UDP | 4500 | 0.0.0.0/0 ##NAT-T
모든 ICMP-IPv4 | 전체 | 0.0.0.0/0 ##ping
모든 트래픽 | 전체 | 10.0.0.0/16 ##vpc 
모든 트래픽 | 전체 | 172.16.0.0/16 | AWS VPC(클라우드역할용)
#테스트 서버 EC2 생성
이름 및 태그 : onprem-test-ec2
AMI : 아마존 2023
인스턴스 : t3-micro
키페어 : 키페어 없음 ##테스트로 따로 안만듬
[ 네트워크 설정 ] -> 편집 
VPC -> onprem-vpc 선택
서브넷 -> onprem-private-subnet 선택
보안 그룹 생성 -> 보안 그룹 이름 : onprem-private-sg
[ 인바운드 보안 그룹 규칙 설정 ]
SSH | 22 | 0.0.0.0/0 ##일단 테스트로 전체 허용
모든 ICMP-IPv4 | 전체 | 0.0.0.0/0 ##ping
모든 트래픽 | 전체 | 10.0.0.0/16 ##vpc 
모든 트래픽 | 전체 | 172.16.0.0/16 | AWS VPC(클라우드역할용)

6. EIP 할당 및 연결(openswan EC2 )
EC -> 탄력적 IP -> 탄력적 IP 주소 할당 -> 할당
할당한 EIP 선택 -> 작업 -> 탄력적 IP 주소 연결 -> onprem-openswan-ec2 선택 -> 연결
* 테스트 EIP : 203.0.113.10

7. Source/Destination Check 비활성화
EC2 -> 인스턴스 -> OnPrem-OpenSwan 인스턴스 선택 -> 작업 -> 네트워킹 -> 소스/대상 확인 변경 -> 중지 체크 -> 저장
**onprem-openswan-ec2 는 라우터 역할을 할 것이니, 패킷의 출발지나 목적지 주소가 본인과 다르더라도 통과시켜달라고 AWS에게 허락을 구하는 과정
**이 설정을 하지 않으면 Openswan 설정 해도 데이터 전송X

SSH | 22 | 0.0.0.0/0 ##일단 테스트로 전체 허용
사용자 지정 UDP | 500 | 0.0.0.0/0 ##IKE 포트
사용자 지정 UDP | 4500 | 0.0.0.0/0 ##NAT-T
모든 ICMP-IPv4 | 전체 | 0.0.0.0/0 ##ping
모든 트래픽 | 전체 | 10.0.0.0/16 ##vpc 
모든 트래픽 | 전체 | 172.16.0.0/16 | AWS VPC(클라우드역할용)
 
##온프레미스 역할(서울리전) 체크 리스트
✅ VPC: OnPrem-VPC (10.0.0.0/16)
✅ IGW: OnPrem-IGW (VPC에 연결됨)
✅ 서브넷: OnPrem-Public-Subnet (10.0.0.0/24)
✅ 서브넷: OnPrem-Private-Subnet (10.0.1.0/24)
✅ 라우팅 테이블: OnPrem-Public-RT (IGW 연결)
✅ 라우팅 테이블: OnPrem-Private-RT
✅ 보안 그룹: OnPrem-OpenSwan-SG
✅ 보안 그룹: OnPrem-Test-SG
✅ EC2: OnPrem-OpenSwan (10.0.0.10 + EIP)
✅ EC2: OnPrem-Test-Server (10.0.1.100)
✅ Source/Dest Check 비활성화 완료
⭐ OpenSwan EIP 메모: _______________

###AWS 역할(도쿄리전)###
1. VPC 생성
이름 태그 : aws-vpc
IPv4 CIDR : 172.16.0.0/16
생성한 aws-vpc 선택 -> 작업 -> VPC 설정 편집 -> DNS 호스트 이름 활성화 체크 -> 저장

2. 서브넷 생성
VPC ID -> aws-vpc 선택
새 서브넷 추가
서브넷 이름 : aws-private-subnet
가용 영역 : ap-northeast-1a
IPv4 서브넷 CIDR : 172.16.1.0/24 
[서브넷 생성]

3. 가상 프라이빗 게이트웨이(VGW) 생성
VPC -> 가상 프라이빗 게이트웨이 -> 가상 프라이빗 게이트웨이 생성 
이름 태그 : aws-vgw -> 가상 프라이빗 게이트웨이 생성
생성된 aws-vgw 선택 -> 작업 -> VCP에 연결 -> 사용 가능한 VPC -> 생성한 aws-vpc 선택 -> vpc에 연결 

4. 라우팅 테이블 설정
VPC -> 라우팅 테이블 -> 라우팅 테이블 생성
이름 : aws-private-rt
VPC : aws-vpc 선택 
#서브넷 연결 
생성한  aws-private-rt 선택 서브넷 연결 편집 -> aws-private-subnet 선택 -> 연결 저장

5. 라우팅 테이블 설정 (VGW 전파 활성화)
VPC -> 라우팅 테이블 -> aws-private-rt 선택 -> 작업 -> 라우팅 전파 편집 클릭 -> 전파 활성화 체크 후 저장

6. 고객 게이트웨이 (CGW) 생성
VPC -> 고객 게이트웨이 -> 고객 게이트웨이 생성 
이름 태그 : OnPrem-CGW
IP 주소 : openswan ec2에 연결한 EIP (테스트시 IP : 203.0.113.10)
고객 게이트웨이 생성 클릭

7. Site-to-Site VPN Connection 생성
VPC -> Site-to-Site VPN 연결 -> VPN 연결 생성
이름 태그 : OnPrem-VPN
대상 게이트웨이 유형 : 가상 프라이빗 게이트웨이
가상 프라이빗 게이트 웨이 : 생성한 aws-vgw 선택
고객 게이트웨이 ID : OnPrem-CGW
라우팅 옵션 -> 정적 선택
정적 IP 접두사  : 10.0.0.0/16 #onprem VPC대역
이후 VPN 연결 생성

8. VPN 구성 내용 다운로드
생성한 VPC 연결 선택 -> 구성 다운로드 
공급업체 : Openswan
다운로드

9. 테스트 서버 EC2 생성
EC2 -> 인스턴스 시작 
이름 : aws-test-ec2
AMI : 아마존 2023
인스턴스 : t3-micro
키페어 : 키페어 없음 ##테스트로 따로 안만듬
[ 네트워크 설정 ] -> 편집 
VPC -> aws-vpc 선택
서브넷 -> aws-private-subnet 선택
보안 그룹 생성 -> 보안 그룹 이름 : aws-private-sg
[ 인바운드 보안 그룹 규칙 설정 ]
SSH | 22 | 0.0.0.0/0 ##일단 테스트로 전체 허용
모든 ICMP-IPv4 | 전체 | 0.0.0.0/0 ##ping
모든 트래픽 | 전체 | 10.0.0.0/16 ##onprem vpc 
인스턴스 시작

##AWS 역할(도쿄리전) 생성 완료 체크리스트
✅ VPC: AWS-VPC (172.16.0.0/16)
✅ 서브넷: AWS-Private-Subnet (172.16.1.0/24)
✅ VGW: AWS-VGW (VPC에 연결됨)
✅ 라우팅 테이블: AWS-Private-RT (VGW 전파 활성화)
✅ CGW: OnPrem-CGW (OpenSwan EIP 사용)
✅ VPN: OnPrem-VPN (Available 상태)
✅ 보안 그룹: AWS-Test-SG
✅ EC2: AWS-Test-Server (172.16.1.100)
⭐ VPN 구성 파일 다운로드 완료

###openswan 설정 (서울리전)###
1. openswan ec2 접속
sudo -i 
dnf install -y libreswan

다운로드한 VPC 구성 내용 참고하여 설정
echo "net.ipv4.ip_forward = 1
net.ipv4.conf.default.rp_filter = 0
net.ipv4.conf.default.accept_source_route = 0" >> /etc/sysctl.conf
sysctl -p

vi /etc/ipsec.d/aws.conf
conn Tunnel1
	authby=secret
	auto=start
	left=%defaultroute
	leftid=203.0.113.10
	right=203.0.113.11
	type=tunnel
	ikelifetime=8h
	keylife=1h
	phase2alg=aes128-sha1;modp1024
	ike=aes128-sha1;modp1024
	#auth=esp ##주석처리
	keyingtries=%forever
	keyexchange=ike
	leftsubnet=10.0.0.0/16 ##onprem vpc
	rightsubnet=172.16.0.0/16 ##aws vpc
	dpddelay=10
	dpdtimeout=30
	dpdaction=restart_by_peer
##############################################################################
위에 구성으로 하면 연결이 계속 안됨.. 아래처럼 설정함
conn Tunnel1
        authby=secret
        auto=start
        left=%defaultroute
        leftid=203.0.113.10
        right=203.0.113.11
        type=tunnel
        ikelifetime=8h
        keylife=1h
        #phase2alg=aes128-sha1;modp1024
        phase2alg=aes_gcm_c;modp2048
        #ike=aes128-sha1;modp1024
        keyingtries=%forever
        keyexchange=ike
        leftsubnet=10.0.0.0/16
        rightsubnet=172.16.0.0/16
        dpddelay=10
        dpdtimeout=30
        dpdaction=restart_by_peer

vi /etc/ipsec.d/aws.secrets
203.0.113.10 203.0.113.11: PSK "<IPSEC_PSK>"

systemctl start ipsec && system enable ipsec
systemctl status ipsec 혹은 ipsec status |grep Total ##연결 확인

#도쿄리전에서 site-to-site vpn연결 생성한 OnPrem-VPN 선택 -> 더털 세부 정보 보면 Tunnel 1 상태 위로로 표기되면 정상 연결

###private subnet 라우팅 추가(서울리전)###
VPC -> 라우팅 테이블 -> onprem-private-rt 선택 -> 라우팅 탭 선택 -> 라우팅 편집 -> 라우팅 추가 
 대상(Destination) : 172.16.0.0/16  | 대상(Target) : 인스턴스 -> onprem-openswan-ec2 선택 -> 변경 사항 저장

###연결 테스트(ping)
#onprem-openswan-ec2
[root@ip-10-0-0-244 ipsec.d]# ping 172.16.1.55 ##도쿄리전 ec2 프라이빗IP
PING 172.16.1.55 (172.16.1.55) 56(84) bytes of data.
64 bytes from 172.16.1.55: icmp_seq=1 ttl=127 time=36.0 ms

#서울리전 테스트ec2 키페어 생성안해서 다시 만들어서 테스트 진행함
ssh -i test-key.pem ec2-user@10.0.1.69
[ec2-user@ip-10-0-1-69 ~]$ ping 172.16.1.55
PING 172.16.1.55 (172.16.1.55) 56(84) bytes of data.
64 bytes from 172.16.1.55: icmp_seq=1 ttl=126 time=36.3 ms
64 bytes from 172.16.1.55: icmp_seq=2 ttl=126 time=36.4 ms
```
