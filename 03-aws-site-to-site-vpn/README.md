# 3. AWS Site-to-Site VPN

> 개인 학습

서울 리전 VPC를 온프레미스로 가정하고, 도쿄 리전 VPC와 AWS Site-to-Site VPN으로 연결한 기록입니다.
온프레미스 쪽 VPN 장비는 EC2에 Openswan(IPsec)을 설치해 대신했습니다.

## 구성

| 역할 | 리전 | 구성 |
|---|---|---|
| 온프레미스 (가정) | 서울 | VPC `10.0.0.0/16`, 퍼블릭 서브넷(Openswan EC2 + EIP), 프라이빗 서브넷(테스트 EC2) |
| AWS | 도쿄 | VPC, Virtual Private Gateway, Customer Gateway, Site-to-Site VPN 연결 |

## 진행 순서

1. 서울 리전에 온프레미스 역할 VPC·서브넷·라우팅 구성
2. 도쿄 리전에 VPC와 Site-to-Site VPN 연결 생성
3. 서울 리전 EC2에 Openswan 설치, 터널 설정
4. 터널 상태 확인, 프라이빗 서브넷 라우팅 추가
5. 서울 프라이빗 EC2 → 도쿄 프라이빗 EC2 ping 테스트

## 문서

- [Site-to-Site VPN 구성 기록](site-to-site-vpn-openswan.md)
