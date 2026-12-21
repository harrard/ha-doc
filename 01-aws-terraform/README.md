# 1. Terraform으로 AWS 웹 서비스 구성

> 개인 학습

Terraform으로 서울 리전에 2개 가용 영역 웹 서비스 환경을 코드로 구성한 기록입니다.

![구성도](images/architecture.drawio.png)

## 구성

- **네트워크:** VPC `10.1.0.0/16`, 가용 영역 `ap-northeast-2a` / `ap-northeast-2c`, 퍼블릭·프라이빗 서브넷, IGW, NAT Gateway
- **서버:** 퍼블릭 서브넷의 Bastion EC2, 프라이빗 서브넷의 웹 서버 EC2 2대
- **로드밸런서:** ALB로 웹 서버 2대에 분산
- **DB:** RDS (프라이빗 서브넷)
- **정적 파일:** S3 + CloudFront

## 문서

| 순서 | 문서 | 내용 |
|---|---|---|
| 1 | [네트워크 생성](01-network.md) | provider, 변수, VPC, 서브넷, IGW, 라우팅 테이블 |
| 2 | [인스턴스 생성](02-instance.md) | 보안 그룹, Bastion·프라이빗 EC2, tfvars, outputs |
| 3 | [웹사이트 구성](03-website.md) | VPC → EC2 → S3·CloudFront → RDS → 웹 소스 배포 → ALB → 테스트 |
