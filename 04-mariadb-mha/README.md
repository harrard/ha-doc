# 4. MariaDB MHA 마스터 전환

> 개인 학습

Docker 컨테이너 3개로 MariaDB 복제 환경을 만들고, MHA(Master High Availability)로 마스터 전환을 테스트한 기록입니다.

## 구성

| 역할 | 비고 |
|---|---|
| manager | MHA Manager |
| master | MariaDB 10.6 마스터 |
| slave | MariaDB 10.6 슬레이브 |

- OS: CentOS 7 컨테이너
- 노드 간 SSH 키 인증, failover용 sudo 권한 설정

## 진행 순서

1. 컨테이너 생성, 패키지·MariaDB 설치
2. 마스터·슬레이브 복제 설정
3. MHA Node·Manager 설치, `mha.cnf` 작성
4. `masterha_check_ssh`, `masterha_check_repl`로 사전 점검
5. `masterha_master_switch`로 마스터 전환 테스트, 로그 확인

## 문서

- [MariaDB MHA 테스트 기록](mariadb-mha.md)
