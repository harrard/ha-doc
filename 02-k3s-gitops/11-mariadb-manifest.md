# 4-2. mariadb 매니페스트

#### 네임스페이스 생성

```yaml
kubectl create ns mariadb-ns
```

#### 1. mariadb-pvc.yaml

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mariadb-pvc
  namespace: mariadb-ns
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: longhorn  # longhorn스토리지 사용
  resources:
    requests:
      storage: 2Gi
```

#### 2. mariadb-configmap.yaml

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: mariadb-initdb-config
  namespace: mariadb-ns
data:
  init.sql: |
    CREATE DATABASE board_db DEFAULT CHARACTER SET utf8mb4;
    CREATE USER 'board_user'@'%' IDENTIFIED BY '<PASSWORD>';
    GRANT ALL PRIVILEGES ON board_db.* TO 'board_user'@'%';
    FLUSH PRIVILEGES;
    USE board_db;
    CREATE TABLE IF NOT EXISTS posts (
        id INT AUTO_INCREMENT PRIMARY KEY,
        title VARCHAR(200) NOT NULL,
        author VARCHAR(50) NOT NULL,
        content TEXT NOT NULL,
        image VARCHAR(255) DEFAULT NULL,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
        views INT DEFAULT 0
    );
  my.cnf: |
   [client]
    default-character-set = utf8mb4

    [mysql]
    default-character-set = utf8mb4

    [mysqld]
    character-set-client-handshake = FALSE
    character-set-server = utf8mb4
    collation-server = utf8mb4_unicode_ci
```

#### 3. mariadb-secret.yaml

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: mariadb-secret
  namespace: mariadb-ns
type: Opaque
#data: ##base64로 추
stringData:  ##평문으로 넣을 경우
  MYSQL_ROOT_PASSWORD: "<PASSWORD>"
  MYSQL_PASSWORD: "<PASSWORD>"
  
  
#########################
#base64
# root 비밀번호 (예: root1234)
echo -n 'root1234' | base64

# 사용자 s5t1 비밀번호 (예: <PASSWORD>)
echo -n '<PASSWORD>' | base64
```

#### 4. mariadb-deployment.yaml

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mariadb
  namespace: mariadb-ns 
  labels:
    app: mariadb
spec:
  replicas: 1 # 일관성을 위해 1로 실행
  selector:
    matchLabels:
      app: mariadb
  template:
    metadata:
      labels:
        app: mariadb
    spec:
      containers:
      - name: mariadb
        image: mariadb:11.4 
        ports:
        - containerPort: 3306
          name: mysql
        env:
        - name: MARIADB_ROOT_PASSWORD
          valueFrom:
            secretKeyRef:
              name: mariadb-secret
              key: MYSQL_ROOT_PASSWORD
        - name: MARIADB_DATABASE
          value: "board_db"
        - name: MARIADB_USER
          value: "board_user"
        - name: MARIADB_PASSWORD
          valueFrom:
            secretKeyRef:
              name: mariadb-secret
              key: MYSQL_PASSWORD
        volumeMounts:
        - name: mariadb-data
          mountPath: /var/lib/mysql 
        - name: init-scripts
          mountPath: /docker-entrypoint-initdb.d 
        - name: config-my-cnf
          mountPath: /etc/mysql/conf.d/my.cnf
          subPath: my.cnf
      volumes:
      - name: mariadb-data
        persistentVolumeClaim:
          claimName: mariadb-pvc # Longhorn PVC 이름
      - name: init-scripts #위에 init-scripts
        configMap:
          name: mariadb-initdb-config # 아까 만든 ConfigMap 이름
      - name: config-my-cnf ##위에 config-my-cnf
        configMap:
          name: mariadb-initdb-config
```

#### 5. mariadb-service.yaml

```yaml
apiVersion: v1
kind: Service
metadata:
  name: mariadb-svc
  namespace: mariadb-ns
spec:
  type: ClusterIP
  ports:
    - port: 3306
      name: tcp
	    targetPort: 3306
  selector:
    app: mariadb
```

#### 파드 접속

```yaml
** docker-entrypoint-initdb.d안에 설정한 init.sql과my.cnf확인 가능
kubectl exec -it mariadb-7cc576c478-d7t7n -n mariadb-ns -- /bin/bash
root@mariadb-7cc576c478-d7t7n:/# ls
bin  bin.usr-is-merged  boot  dev  docker-entrypoint-initdb.d  etc  home  lib  lib.usr-is-merged  lib64  media  mnt  opt  proc  root  run  sbin  sbin.usr-is-merged  srv  sys  tmp  usr  var
root@mariadb-7cc576c478-d7t7n:/# cd docker-entrypoint-initdb.d/
root@mariadb-7cc576c478-d7t7n:/docker-entrypoint-initdb.d# ls
init.sql  my.cnf
root@mariadb-7cc576c478-d7t7n:/docker-entrypoint-initdb.d# cat init.sql
CREATE DATABASE board_db DEFAULT CHARACTER SET utf8mb4;
CREATE USER 'board_user'@'%' IDENTIFIED BY '<PASSWORD>';
GRANT ALL PRIVILEGES ON board_db.* TO 'board_user'@'%';
FLUSH PRIVILEGES;
root@mariadb-7cc576c478-d7t7n:/docker-entrypoint-initdb.d# cat my.cnf
[client]
 default-character-set = utf8mb4

 [mysql]
 default-character-set = utf8mb4

 [mysqld]
 character-set-client-handshake = FALSE
 character-set-server = utf8mb4
 collation-server = utf8mb4_unicode_ci

```
