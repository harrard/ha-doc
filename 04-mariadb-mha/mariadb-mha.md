# mariadb mha 테스트 관련

```
***
**centos7 / mariadb 10.6
172.17.0.4 manager
172.17.0.2 master
172.17.0.3 slave**

**##TEST 환경(도커 컨테이너)**
docker run --privileged --name manager centos:7 /sbin/init
docker run --privileged --name master centos:7 /sbin/init
docker run --privileged --name slave centos:7 /sbin/init

**##도커 start**
docker start manager master slave

**##필요 패키지 설치 - manager,master,slave**
docker exec -it manager /bin/bash ##master,slave도 동일 설치
sed -i 's/mirrorlist/#mirrorlist/g' /etc/yum.repos.d/CentOS-* && sed -i 's|#baseurl=http://mirror.centos.org|baseurl=http://vault.centos.org|g' /etc/yum.repos.d/CentOS-*
yum install -y net-tools passwd sudo openssh-server openssh-clients automake binutils bison gcc gcc-c++ gettext libtool make openssl openssl openssl-devel zlib zlib-devel cmake gcc-toolset-10-gcc gcc-toolset-10-gcc-c++ gcc-toolset-10-binutils gcc-toolset-10-annobin libaio libaio-devel perl ncurses-devel git redhat-rpm-config rpm-build rpm-sign cyrus-sasl cyrus-sasl-devel curl curl-devel libtirpc-devel libudev-devel
yum install epel-release -y
yum  install -y perl-DBD-MySQL perl-Config-Tiny perl-Log-Dispatch perl-Parallel-ForkManager perl-Log-Dispatch perl-Time-HiRes perl-CPAN perl-Module-Install

**##/etc/hosts 추가 - manager,master,slave**
echo -e "172.17.0.4 manager\n172.17.0.2 master\n172.17.0.3 slave" >> /etc/hosts

**##mariadb 설치 - manager,master,slave
#repo설정**
echo "[mariadb]
name = MariaDB
baseurl = https://archive.mariadb.org/mariadb-10.6/yum/centos7-amd64
gpgkey=https://yum.mariadb.org/RPM-GPG-KEY-MariaDB
gpgcheck=1" >> /etc/yum.repos.d/mariadb.repo

**#mariadb 패키지 설치 (테스트만 진행으로 기본설정으로 함)**
yum -y install MariaDB MariaDB-server MariaDB-client

**##master영역 my.cnf설정**
echo "[mysqld]
server-id=1
log-bin=/var/lib/mysql/binlog
sync_binlog=1
binlog_cache_size=2M
binlog_format=ROW
max_binlog_size=512M
expire_logs_days=7
log-bin-trust-function-creators=1
relay-log=/var/lib/mysql/relay_log
relay-log-index=/var/lib/mysql/relay_log.index
relay_log_purge=off
expire_logs_days=7
log_slave_updates=ON" > /etc/my.cnf

##slave영역 my.cnf설정
echo "[mysqld]
server-id=2
### Replication Option
log-bin=/var/lib/mysql/binlog
sync_binlog=1
binlog_cache_size=2M
binlog_format=ROW
max_binlog_size=512M
log-bin-trust-function-creators=1
relay-log=/var/lib/mysql/relay_log
relay-log-index=/var/lib/mysql/relay_log.index
relay_log_purge=off
expire_logs_days=7
log_slave_updates=ON
read_only=ON" > /etc/my.cnf

**#mariadb 시작**
systemctl start mariadb

**##리플리케이션 계정 생성 - master,slave** 
CREATE USER 'rep_user'@'%' IDENTIFIED BY '<PASSWORD>';
GRANT REPLICATION SLAVE ON *.* TO 'rep_user';
flush privileges;
  
**##리플리케이션 설정** 
show master status; - master : binlog 및 position값 확인

MariaDB [(none)]> show master status;
+---------------+----------+--------------+------------------+
| File          | Position | Binlog_Do_DB | Binlog_Ignore_DB |
+---------------+----------+--------------+------------------+
| binlog.000001 |      325 |              |                  |
+---------------+----------+--------------+------------------+

**##리플리케이션 연결 - slave**
CHANGE MASTER TO MASTER_HOST='172.17.0.2', MASTER_USER='rep_user',
MASTER_PASSWORD='<PASSWORD>',
MASTER_LOG_FILE='binlog.000001',
MASTER_LOG_POS=325;

**#slave 시작 및 확인**
start slave;
show slave status\G
MariaDB [(none)]> show slave status\G
*************************** 1. row ***************************
                Slave_IO_State: Waiting for master to send event
                   Master_Host: 172.17.0.2
                   Master_User: rep_user
                   Master_Port: 3306
                 Connect_Retry: 60
               Master_Log_File: binlog.000001
           Read_Master_Log_Pos: 325
                Relay_Log_File: relay_log.000002
                 Relay_Log_Pos: 552
         Relay_Master_Log_File: binlog.000001
              Slave_IO_Running: Yes
             Slave_SQL_Running: Yes

**#master에서 확인**
show slave hosts;
MariaDB [(none)]> show slave hosts;
+-----------+-------+------+-----------+
| Server_id | Host  | Port | Master_id |
+-----------+-------+------+-----------+
|         2 | slave | 3306 |         1 |
+-----------+-------+------+-----------

**#mariadb mha 계정 추가 - master (리플리케이션 연결 상태라 master에서만 생성하면됨)** 
 create user 'mha'@'%' identified by '<PASSWORD>';
 grant all privileges on *.* to 'mha'@'%' identified by '<PASSWORD>';
 flush privileges;
 
**#slave에서 확인 - slave**
use mysql;
select user, host from user;
 
**##서버 mha계정 생성 - manager,master,slave (도커로 올린 컨테이너3대)**
**#계정 생성 및 mha 디렉토리 생성**
groupadd mysql 
useradd -g mysql -d /home/mha -m -s /bin/bash mha
passwd mha

mkdir -p /usr/local/mha/scripts
chown -R mha:mysql /usr/local/mha

**##서버 mha계정 ssh 키 설정 - manager,master,slave ##노드간 failover 수행을 위해 패스워드 없이 접속 가능해야됨**
manager -> master,slave
master -> manager,slave
slave -> manager,master

**#mha 계정으로 전환**
su - mha
#키 생성
ssh-keygen -t rsa

**#키 복사**
ssh-copy-id -i master #각각 전부 키 복사

**##mha계정에 ifconfig sudo권한 추가 - manager,master,slave ##failover 활성화 및 비활성화를 위한 권한**
* root권한으로, visudo로 추가해도됨
echo "mha ALL=(ALL) NOPASSWD:/sbin/ifconfig" >> /etc/sudoers

**##mha 노드 설치 - manager,master,slave ##mha4mysql-node-0.57.tar.gz**
cd /usr/local/src
wget https://github.com/lzimd/mha-rpms/raw/master/mha4mysql-node-0.57.tar.gz
tar xvfz mha4mysql-node-0.57.tar.gz
 cd mha4mysql-node-0.57
 
**#컴파일 설치**
perl Makefile.PL
make && make install

**##mha 매니저 설치 - manager**
cd /usr/local/src
wget https://github.com/lzimd/mha-rpms/raw/master/mha4mysql-manager-0.57.tar.gz
tar xvfz mha4mysql-manager-0.57.tar.gz
cd mha4mysql-manager-0.57
**#컴파일 설치**
perl Makefile.PL
make && make install

**##mha 매니저 conf,scripts파일 복사 - manager**
cp /usr/local/src/mha4mysql-manager-0.57/samples/scripts/* /usr/local/mha/scripts
cp /usr/local/src/mha4mysql-manager-0.57/samples/conf/app1.cnf /usr/local/mha/mha.cnf

chown -R mha.mysql /usr/local/mha/mha.conf

**#log폴더 생성 - manager,master,slave**
mkdir -p /var/log/mariadb/mha
chown -R mha.mysql /var/log/mariadb/mha

**## 설치 경로 명령어 링크(패키지설치라서 제외)**
ln -s /usr/bin/mysqlbinlog /usr/local/bin/mysqlbinlog
ln -s /usr/bin/mysql /usr/local/bin/mysql

**##mha 매니저 실행 alias 설정 - manager**
su - mha
vi .bash_profile
set -o vi
alias sshcheck='/usr/local/bin/masterha_check_ssh --conf=/usr/local/mha/mha.cnf'
alias replcheck='/usr/local/bin/masterha_check_repl --conf=/usr/local/mha/mha.cnf'
alias start='/usr/local/bin/masterha_manager --conf=/usr/local/mha/mha.cnf &'
alias stop='/usr/local/bin/masterha_stop --conf=/usr/local/mha/mha.cnf'
alias status='/usr/local/bin/masterha_check_status --conf=/usr/local/mha/mha.cnf'
alias log='tail -f /var/log/mariadb/mha/manager.log'

**#적용**
. .bash_profile

**##mha 파일 설정**

vi /usr/local/mha/mha.cnf
[server default]

#mysql
user=mha
password=<PASSWORD>

#ssl
ssh_user=mha

#replica
repl_user=rep_user
repl_password=<PASSWORD>

#mha log
manager_workdir=/usr/local/mha
manager_log=/var/log/mariadb/mha/manager.log

#remote mha log
remote_workdir=/usr/local/mha

#binary bin log path
master_binlog_dir=/var/lib/mysql
master_ip_online_change_script=/usr/local/mha/scripts/master_ip_online_change
master_ip_failover_script=/usr/local/mha/scripts/master_ip_failover

[server1]
hostname=172.17.0.2
candidate_master=1

[server2]
hostname=172.17.0.3
candidate_master=1

**##master_ip_online_change_script 주석처리 - manager**
vi /usr/local/mha/scripts/master_ip_online_change

해당 라인들 주석처리
149 ## Drop application user so that nobody can connect. Disabling per-session binlog beforehand
150 ##$orig_master_handler->disable_log_bin_local();
151 ##print current_time_us() . " Drpping app user on the orig master..\n";
152 ##FIXME_xxx_drop_app_user($orig_master_handler);

244 ## Creating an app user on the new master
245 ##print current_time_us() . " Creating app user on the new master..\n";
246 ##FIXME_xxx_create_app_user($new_master_handler);
247 ##$new_master_handler->enable_log_bin_local();
248 ##$new_master_handler->disconnect();

**##master_ip_failover_script 주석 처리 - manager**

vi /usr/local/mha/scripts/master_ip_failover
해당 라인들 주석처리
86 ## Creating an app user on the new master
87 ##print "Creating app user on the new master..\n";
88 ##FIXME_xxx_create_user( $new_master_handler->{dbh} );
89 ##$new_master_handler->enable_log_bin_local();
90 ##$new_master_handler->disconnect();
91
92 ## Update master ip on the catalog database, etc
93 ##FIXME_xxx;

**#설정 확인** 
su - mha
sshcheck  ##masterha_check_ssh --conf=/usr/local/mha/mha.cnf의 alias

[mha@aefa51e0f8a1 mha]$ sshcheck
Wed Apr  2 07:50:32 2023 - [warning] Global configuration file /etc/masterha_default.cnf not found. Skipping.
Wed Apr  2 07:50:32 2023 - [info] Reading application default configuration from /usr/local/mha/mha.cnf..
Wed Apr  2 07:50:32 2023 - [info] Reading server configuration from /usr/local/mha/mha.cnf..
Wed Apr  2 07:50:32 2023 - [info] Starting SSH connection tests..
Wed Apr  2 07:50:33 2023 - [debug]
Wed Apr  2 07:50:32 2023 - [debug]  Connecting via SSH from mha@172.17.0.2(172.17.0.2:22) to mha@172.17.0.3(172.17.0.3:22)..
Wed Apr  2 07:50:32 2023 - [debug]   ok.
Wed Apr  2 07:50:33 2023 - [debug]
Wed Apr  2 07:50:33 2023 - [debug]  Connecting via SSH from mha@172.17.0.3(172.17.0.3:22) to mha@172.17.0.2(172.17.0.2:22)..
Wed Apr  2 07:50:33 2023 - [debug]   ok.
Wed Apr  2 07:50:33 2023 - [info] All SSH connection tests passed successfully.

**#리플리케이션 체크**
su - mha
replcheck ##masterha_check_repl --conf=/usr/local/mha/mha.cnf의 alias

[mha@aefa51e0f8a1 mha]$ replcheck
Thu Apr  3 01:26:03 2023 - [warning] Global configuration file /etc/masterha_default.cnf not found. Skipping.
Thu Apr  3 01:26:03 2023 - [info] Reading application default configuration from /usr/local/mha/mha.cnf..
Thu Apr  3 01:26:03 2023 - [info] Reading server configuration from /usr/local/mha/mha.cnf..
Thu Apr  3 01:26:03 2023 - [info] MHA::MasterMonitor version 0.57.
Thu Apr  3 01:26:04 2023 - [info] GTID failover mode = 0
Thu Apr  3 01:26:04 2023 - [info] Dead Servers:
Thu Apr  3 01:26:04 2023 - [info] Alive Servers:
Thu Apr  3 01:26:04 2023 - [info]   172.17.0.2(172.17.0.2:3306)
Thu Apr  3 01:26:04 2023 - [info]   172.17.0.3(172.17.0.3:3306)
Thu Apr  3 01:26:04 2023 - [info] Alive Slaves:
Thu Apr  3 01:26:04 2023 - [info]   172.17.0.3(172.17.0.3:3306)  Version=10.6.19-MariaDB-log (oldest major version between slaves) log-bin:enabled
Thu Apr  3 01:26:04 2023 - [info]     Replicating from 172.17.0.2(172.17.0.2:3306)
Thu Apr  3 01:26:04 2023 - [info]     Primary candidate for the new Master (candidate_master is set)
Thu Apr  3 01:26:04 2023 - [info] Current Alive Master: 172.17.0.2(172.17.0.2:3306)
Thu Apr  3 01:26:04 2023 - [info] Checking slave configurations..
Thu Apr  3 01:26:04 2023 - [info] Checking replication filtering settings..
Thu Apr  3 01:26:04 2023 - [info]  binlog_do_db= , binlog_ignore_db=
Thu Apr  3 01:26:04 2023 - [info]  Replication filtering check ok.
Thu Apr  3 01:26:04 2023 - [info] GTID (with auto-pos) is not supported
Thu Apr  3 01:26:04 2023 - [info] Starting SSH connection tests..
Thu Apr  3 01:26:05 2023 - [info] All SSH connection tests passed successfully.
Thu Apr  3 01:26:05 2023 - [info] Checking MHA Node version..
Thu Apr  3 01:26:06 2023 - [info]  Version check ok.
Thu Apr  3 01:26:06 2023 - [info] Checking SSH publickey authentication settings on the current master..
Thu Apr  3 01:26:06 2023 - [info] HealthCheck: SSH to 172.17.0.2 is reachable.
Thu Apr  3 01:26:06 2023 - [info] Master MHA Node version is 0.57.
Thu Apr  3 01:26:06 2023 - [info] Checking recovery script configurations on 172.17.0.2(172.17.0.2:3306)..
Thu Apr  3 01:26:06 2023 - [info]   Executing command: save_binary_logs --command=test --start_pos=4 --binlog_dir=/var/lib/mysql --output_file=/usr/local/mha/save_binary_logs_test --manager_version=0.57 --start_file=mysql.000002
Thu Apr  3 01:26:06 2023 - [info]   Connecting to mha@172.17.0.2(172.17.0.2:22)..
  Creating /usr/local/mha if not exists..    ok.
  Checking output directory is accessible or not..
   ok.
  Binlog found at /var/lib/mysql, up to mysql.000002
Thu Apr  3 01:26:06 2023 - [info] Binlog setting check done.
Thu Apr  3 01:26:06 2023 - [info] Checking SSH publickey authentication and checking recovery script configurations on all alive slave servers..
Thu Apr  3 01:26:06 2023 - [info]   Executing command : apply_diff_relay_logs --command=test --slave_user='mhauser' --slave_host=172.17.0.3 --slave_ip=172.17.0.3 --slave_port=3306 --workdir=/usr/local/mha --target_version=10.6.19-MariaDB-log --manager_version=0.57 --relay_log_info=/var/lib/mysql/relay-log.info  --relay_dir=/var/lib/mysql/  --slave_pass=xxx
Thu Apr  3 01:26:06 2023 - [info]   Connecting to mha@172.17.0.3(172.17.0.3:22)..
  Checking slave recovery environment settings..
    Opening /var/lib/mysql/relay-log.info ... ok.
    Relay log found at /var/lib/mysql, up to relay_log.000003
    Temporary relay log file is /var/lib/mysql/relay_log.000003
    Testing mysql connection and privileges.. done.
    Testing mysqlbinlog output.. done.
    Cleaning up test file(s).. done.
Thu Apr  3 01:26:06 2023 - [info] Slaves settings check done.
Thu Apr  3 01:26:06 2023 - [info]
172.17.0.2(172.17.0.2:3306) (current master)
 +--172.17.0.3(172.17.0.3:3306)

Thu Apr  3 01:26:06 2023 - [info] Checking replication health on 172.17.0.3..
Thu Apr  3 01:26:06 2023 - [info]  ok.
Thu Apr  3 01:26:06 2023 - [info] Checking master_ip_failover_script status:
Thu Apr  3 01:26:06 2023 - [info]   /usr/local/mha/scripts/master_ip_failover --command=status --ssh_user=mha --orig_master_host=172.17.0.2 --orig_master_ip=172.17.0.2 --orig_master_port=3306
Thu Apr  3 01:26:06 2023 - [info]  OK.
Thu Apr  3 01:26:06 2023 - [warning] shutdown_script is not defined.
Thu Apr  3 01:26:06 2023 - [info] Got exit code 0 (Not master dead).

MySQL Replication Health is OK.

**##확인 및 테스트 - manager**

**#실행 안해서 status확인 시 NOT RUNNING**
[mha@aefa51e0f8a1 ~]$ status
mha is stopped(2:NOT_RUNNING).
# 시작
[mha@aefa51e0f8a1 ~]$ start
[1] 2605
[mha@aefa51e0f8a1 ~]$ Thu Apr  3 01:32:40 2023 - [warning] Global configuration file /etc/masterha_default.cnf not found. Skipping.
Thu Apr  3 01:32:40 2023 - [info] Reading application default configuration from /usr/local/mha/mha.cnf..
Thu Apr  3 01:32:40 2023 - [info] Reading server configuration from /usr/local/mha/mha.cnf..

**# running 확인**
[mha@aefa51e0f8a1 ~]$ status
mha (pid:2605) is running(0:PING_OK), master:172.17.0.2

**## slave를 master로 변경 - manager**

[mha@aefa51e0f8a1 ~]$ stop
Stopped mha successfully.
[1]+  Exit 1                  /usr/local/bin/masterha_manager --conf=/usr/local/mha/mha.cnf

**##master 변경** 
masterha_master_switch --master_stat=alive --conf=/usr/local/mha/mha.cnf --orig_master_is_new_slave

[mha@aefa51e0f8a1 ~]$ masterha_master_switch --master_stat=alive --conf=/usr/local/mha/mha.cnf --orig_master_is_new_slave
Thu Apr  3 01:39:08 2023 - [info] MHA::MasterRotate version 0.57.
Thu Apr  3 01:39:08 2023 - [info] Starting online master switch..
Thu Apr  3 01:39:08 2023 - [info]
Thu Apr  3 01:39:08 2023 - [info] * Phase 1: Configuration Check Phase..
Thu Apr  3 01:39:08 2023 - [info]
Thu Apr  3 01:39:08 2023 - [warning] Global configuration file /etc/masterha_default.cnf not found. Skipping.
Thu Apr  3 01:39:08 2023 - [info] Reading application default configuration from /usr/local/mha/mha.cnf..
Thu Apr  3 01:39:08 2023 - [info] Reading server configuration from /usr/local/mha/mha.cnf..
Thu Apr  3 01:39:09 2023 - [info] GTID failover mode = 0
Thu Apr  3 01:39:09 2023 - [info] Current Alive Master: 172.17.0.2(172.17.0.2:3306)
Thu Apr  3 01:39:09 2023 - [info] Alive Slaves:
Thu Apr  3 01:39:09 2023 - [info]   172.17.0.3(172.17.0.3:3306)  Version=10.6.19-MariaDB-log (oldest major version between slaves) log-bin:enabled
Thu Apr  3 01:39:09 2023 - [info]     Replicating from 172.17.0.2(172.17.0.2:3306)
Thu Apr  3 01:39:09 2023 - [info]     Primary candidate for the new Master (candidate_master is set)

It is better to execute FLUSH NO_WRITE_TO_BINLOG TABLES on the master before switching. Is it ok to execute on 172.17.0.2(172.17.0.2:3306)? (YES/no): yes
Thu Apr  3 01:39:10 2023 - [info] Executing FLUSH NO_WRITE_TO_BINLOG TABLES. This may take long time..
Thu Apr  3 01:39:10 2023 - [info]  ok.
Thu Apr  3 01:39:10 2023 - [info] Checking MHA is not monitoring or doing failover..
Thu Apr  3 01:39:10 2023 - [info] Checking replication health on 172.17.0.3..
Thu Apr  3 01:39:10 2023 - [info]  ok.
Thu Apr  3 01:39:10 2023 - [info] Searching new master from slaves..
Thu Apr  3 01:39:10 2023 - [info]  Candidate masters from the configuration file:
Thu Apr  3 01:39:10 2023 - [info]   172.17.0.2(172.17.0.2:3306)  Version=10.6.19-MariaDB-log log-bin:enabled
Thu Apr  3 01:39:10 2023 - [info]   172.17.0.3(172.17.0.3:3306)  Version=10.6.19-MariaDB-log (oldest major version between slaves) log-bin:enabled
Thu Apr  3 01:39:10 2023 - [info]     Replicating from 172.17.0.2(172.17.0.2:3306)
Thu Apr  3 01:39:10 2023 - [info]     Primary candidate for the new Master (candidate_master is set)
Thu Apr  3 01:39:10 2023 - [info]  Non-candidate masters:
Thu Apr  3 01:39:10 2023 - [info]  Searching from candidate_master slaves which have received the latest relay log events..
Thu Apr  3 01:39:10 2023 - [info]
From:
172.17.0.2(172.17.0.2:3306) (current master)
 +--172.17.0.3(172.17.0.3:3306)

To:
172.17.0.3(172.17.0.3:3306) (new master)
 +--172.17.0.2(172.17.0.2:3306)

Starting master switch from 172.17.0.2(172.17.0.2:3306) to 172.17.0.3(172.17.0.3:3306)? (yes/NO): yes
Thu Apr  3 01:40:29 2023 - [info] Checking whether 172.17.0.3(172.17.0.3:3306) is ok for the new master..
Thu Apr  3 01:40:29 2023 - [info]  ok.
Thu Apr  3 01:40:29 2023 - [info] 172.17.0.2(172.17.0.2:3306): SHOW SLAVE STATUS returned empty result. To check replication filtering rules, temporarily executing CHANGE MASTER to a dummy host.
Thu Apr  3 01:40:29 2023 - [info] 172.17.0.2(172.17.0.2:3306): Resetting slave pointing to the dummy host.
Thu Apr  3 01:40:29 2023 - [info] ** Phase 1: Configuration Check Phase completed.
Thu Apr  3 01:40:29 2023 - [info]
Thu Apr  3 01:40:29 2023 - [info] * Phase 2: Rejecting updates Phase..
Thu Apr  3 01:40:29 2023 - [info]
Thu Apr  3 01:40:29 2023 - [info] Executing master ip online change script to disable write on the current master:
Thu Apr  3 01:40:29 2023 - [info]   /usr/local/mha/scripts/master_ip_online_change --command=stop --orig_master_host=172.17.0.2 --orig_master_ip=172.17.0.2 --orig_master_port=3306 --orig_master_user='mhauser' --new_master_host=172.17.0.3 --new_master_ip=172.17.0.3 --new_master_port=3306 --new_master_user='mhauser' --orig_master_ssh_user=mha --new_master_ssh_user=mha   --orig_master_is_new_slave --orig_master_password=xxx --new_master_password=xxx
Thu Apr  3 01:40:29 2023 424066 Set read_only on the new master.. ok.
Thu Apr  3 01:40:29 2023 425035 Set read_only=1 on the orig master.. ok.
Thu Apr  3 01:40:29 2023 425465 Killing all application threads..
Thu Apr  3 01:40:29 2023 425483 done.
Thu Apr  3 01:40:29 2023 - [info]  ok.
Thu Apr  3 01:40:29 2023 - [info] Locking all tables on the orig master to reject updates from everybody (including root):
Thu Apr  3 01:40:29 2023 - [info] Executing FLUSH TABLES WITH READ LOCK..
Thu Apr  3 01:40:29 2023 - [info]  ok.
Thu Apr  3 01:40:29 2023 - [info] Orig master binlog:pos is mysql.000002:1109.
Thu Apr  3 01:40:29 2023 - [info]  Waiting to execute all relay logs on 172.17.0.3(172.17.0.3:3306)..
Thu Apr  3 01:40:29 2023 - [info]  master_pos_wait(mysql.000002:1109) completed on 172.17.0.3(172.17.0.3:3306). Executed 0 events.
Thu Apr  3 01:40:29 2023 - [info]   done.
Thu Apr  3 01:40:29 2023 - [info] Getting new master's binlog name and position..
Thu Apr  3 01:40:29 2023 - [info]  mysql.000001:3222
Thu Apr  3 01:40:29 2023 - [info]  All other slaves should start replication from here. Statement should be: CHANGE MASTER TO MASTER_HOST='172.17.0.3', MASTER_PORT=3306, MASTER_LOG_FILE='mysql.000001', MASTER_LOG_POS=3222, MASTER_USER='rep_user', MASTER_PASSWORD='xxx';
Thu Apr  3 01:40:29 2023 - [info] Executing master ip online change script to allow write on the new master:
Thu Apr  3 01:40:29 2023 - [info]   /usr/local/mha/scripts/master_ip_online_change --command=start --orig_master_host=172.17.0.2 --orig_master_ip=172.17.0.2 --orig_master_port=3306 --orig_master_user='mhauser' --new_master_host=172.17.0.3 --new_master_ip=172.17.0.3 --new_master_port=3306 --new_master_user='mhauser' --orig_master_ssh_user=mha --new_master_ssh_user=mha   --orig_master_is_new_slave --orig_master_password=xxx --new_master_password=xxx
Thu Apr  3 01:40:29 2023 482392 Set read_only=0 on the new master.
Thu Apr  3 01:40:29 2023 - [info]  ok.
Thu Apr  3 01:40:29 2023 - [info]
Thu Apr  3 01:40:29 2023 - [info] * Switching slaves in parallel..
Thu Apr  3 01:40:29 2023 - [info]
Thu Apr  3 01:40:29 2023 - [info] Unlocking all tables on the orig master:
Thu Apr  3 01:40:29 2023 - [info] Executing UNLOCK TABLES..
Thu Apr  3 01:40:29 2023 - [info]  ok.
Thu Apr  3 01:40:29 2023 - [info] Starting orig master as a new slave..
Thu Apr  3 01:40:29 2023 - [info]  Resetting slave 172.17.0.2(172.17.0.2:3306) and starting replication from the new master 172.17.0.3(172.17.0.3:3306)..
Thu Apr  3 01:40:29 2023 - [info]  Executed CHANGE MASTER.
Thu Apr  3 01:40:29 2023 - [info]  Slave started.
Thu Apr  3 01:40:29 2023 - [info] All new slave servers switched successfully.
Thu Apr  3 01:40:29 2023 - [info]
Thu Apr  3 01:40:29 2023 - [info] * Phase 5: New master cleanup phase..
Thu Apr  3 01:40:29 2023 - [info]
Thu Apr  3 01:40:29 2023 - [info]  172.17.0.3: Resetting slave info succeeded.
Thu Apr  3 01:40:29 2023 - [info] Switching master to 172.17.0.3(172.17.0.3:3306) completed successfully.

**#master,slave 변경 확인**
show slave status\G - master ##slave로 변경 확인
show slave hosts; - slave ##master로 변경 확인

**#master,slave 되돌리기**
masterha_master_switch --master_stat=alive --conf=/usr/local/mha/mha.cnf --orig_master_is_new_slave 

show slave status\G 및 show slave hosts;로 확인하면 다시 master,slave 서로 변경된것 확인됨

**##failover 테스트 - manager**

**#mha 시작** 
start

mha@aefa51e0f8a1 ~]$ start
[1] 2842
[mha@aefa51e0f8a1 ~]$ Thu Apr  3 01:51:39 2023 - [warning] Global configuration file /etc/masterha_default.cnf not found. Skipping.
Thu Apr  3 01:51:39 2023 - [info] Reading application default configuration from /usr/local/mha/mha.cnf..
Thu Apr  3 01:51:39 2023 - [info] Reading server configuration from /usr/local/mha/mha.cnf..

**#mha 상태 확인**
status

[mha@aefa51e0f8a1 ~]$ status
mha (pid:2842) is running(0:PING_OK), master:172.17.0.2

**#master db 중지 - master**
systemctl stop mariadb

**#로그 확인 - manager**
log #tail -f /var/log/mariadb/mha/manager.log의 alias

----- Failover Report -----

mha: MySQL Master failover 172.17.0.2(172.17.0.2:3306) to 172.17.0.3(172.17.0.3:3306) succeeded

Master 172.17.0.2(172.17.0.2:3306) is down!

Check MHA Manager logs at aefa51e0f8a1:/var/log/mariadb/mha/manager.log for details.

Started automated(non-interactive) failover.
Invalidated master IP address on 172.17.0.2(172.17.0.2:3306)
The latest slave 172.17.0.3(172.17.0.3:3306) has all relay logs for recovery.
Selected 172.17.0.3(172.17.0.3:3306) as a new master.
172.17.0.3(172.17.0.3:3306): OK: Applying all logs succeeded.
172.17.0.3(172.17.0.3:3306): OK: Activated master IP address.
Generating relay diff files from the latest slave succeeded.
172.17.0.3(172.17.0.3:3306): Resetting slave info succeeded.
Master failover to 172.17.0.3(172.17.0.3:3306) completed successfully.

* 172.17.0.2(master) -> 172.17.0.3(slave)가 master로 승격 됨, 이후 복구 후 slave 다시 구성 하고 masterha_master_switch --master_stat=alive --conf=/usr/local/mha/mha.cnf --orig_master_is_new_slave 하면 되돌릴수있음
* candidate_master=1 값으로 우선순위 설정할수있음
```
