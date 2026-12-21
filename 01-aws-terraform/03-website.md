# AWS 웹사이트 구성(테라폼)

![구성도](images/architecture.drawio.png)

```
리전 : 서울
VPC : 10.1.0.0/16 
가용영역 : ap-northeast-2a / ap-northeast-2c
public-subnet-a1 : 10.1.1.0/24
public-subnet-c1 : 10.1.2.0/24
private-subnet-web01 : 10.1.3.0/24
private-subnet-web02 : 10.1.4.0/24
private-subnet-db01 : 10.1.5.0/24
private-subnet-db02 : 10.1.6.0/24 ##미사용
```

```
##테라폼 실행 경로## 
디렉터리: C:\TEST\terraform\test_terraform_web_test

Mode                 LastWriteTime         Length Name
----                 -------------         ------ ----
d-----      2026-04-07   오후 6:13                ec2_instance
d-----      2026-04-07   오후 6:06                test_alb
d-----      2026-04-07   오후 6:27                test_network
d-----      2026-04-07   오후 6:09                test_rds
d-----      2026-04-07   오후 6:20                test_s3_cf

#aws test-lab 프로파일등록
aws configure --profile test-lab
aws configure list-profiles
테라폼으로 구성시

각 경로 테라폼 실행
terraform plan 
terraform apply

1. 네트워크(vpc,subnet,igw,nat gateway등) 테라폼
2. ec2 인스턴스(bastion ec2,private ec2,s3 연결을  위한 iam) 테라폼
3. ec2 인스턴스 pem연결 및 접속 테스트
- php소스 /var/www/html/board경로에 복사
4. s3 생성 및 cf 생성,연결 테라폼
- config.php cf 주소 수정
5. rds 생성 테라폼
- private ec2 인스턴스에서 rds에 mysql계정 생성,권한,mysql테이블 생성
6. alb 생성 테라폼
- 생성 후 테라폼 ec2 sg alb의 sg로 바라보게 수정
7. 접속 확인

##rds인스턴스 확인
terraform state show aws_db_instance.test_ha_rds
terraform state show aws_db_instance.test_ha_rds| Select-String "endpoint" ##endpoint만 확인
```

### 1. VPC 환경 구성 (test_network 경로)

#### provider.tf

```hcl
provider "aws" {
  region = "ap-northeast-2" 
  profile = "test-lab"
}
```

#### private-nat-gw.tf

```hcl
# NAT GW를 위한 고정 IP 생성
resource "aws_eip" "nat_eip" {
  domain = "vpc"
  tags = {
    Name = "test-lab-nat-eip"
  }
}
# NAT 게이트웨이 생성 (반드시 '퍼블릭' 서브넷 중 하나에 배치)
resource "aws_nat_gateway" "test-lab-nat-gw" {
  allocation_id = aws_eip.nat_eip.id
  # variables.tf와 subnet.tf를 참고 하여 public-subnet-a1으로 배치
  subnet_id     = aws_subnet.public-subnet["a1"].id
  tags = { 
    Name = "test-lab-nat-gw" 
    }

  # 인터넷 게이트웨이가 먼저 있어야 NAT도 작동하므로 의존성 추가
  depends_on = [aws_internet_gateway.test-lab-igw]
}
```

#### public-igw.tf

```hcl
resource "aws_internet_gateway" "test-lab-igw" {
  vpc_id = aws_vpc.test-lab-vpc.id

  tags = {
    Name = "test-lab-igw"
  }
}
```

#### route-table.tf

```hcl
##public 라우팅 생성 및 인터넷 게이트웨이 연결
resource "aws_route_table" "test-lab-public-rt" {
    vpc_id = aws_vpc.test-lab-vpc.id

    route {
        cidr_block = "0.0.0.0/0"
        gateway_id = aws_internet_gateway.test-lab-igw.id
    }

    tags = {
        Name = "test-lab-public-rt"
    }
  
}

resource "aws_route_table_association" "test-lab-public-rt-assoc" {
    for_each       = aws_subnet.public-subnet
    subnet_id      = each.value.id
    route_table_id = aws_route_table.test-lab-public-rt.id
}

##private 라우팅 테이블 생성 및 NAT게이트웨이 연결
resource "aws_route_table" "test-lab-private-rt" {
    vpc_id = aws_vpc.test-lab-vpc.id

    route {
        cidr_block = "0.0.0.0/0"
        nat_gateway_id = aws_nat_gateway.test-lab-nat-gw.id
    }

    tags = {
        Name = "test-lab-private-rt"
    }
}

##private 라우팅 테이블 private 서브넷 연결
resource "aws_route_table_association" "test-lab-private-rt-assoc" {
    for_each       = aws_subnet.private-subnet
    subnet_id      = each.value.id
    route_table_id = aws_route_table.test-lab-private-rt.id
  
}

```

#### subnet.tf

```hcl
#public subnet
resource "aws_subnet" "public-subnet" {
  for_each          = var.public_subnet_map
  vpc_id            = aws_vpc.test-lab-vpc.id
  cidr_block        = each.value.cidr
  availability_zone = each.value.az

  tags = { Name = "test-lab-public-${each.key}" }
}

#private subnet
resource "aws_subnet" "private-subnet" {
  for_each          = var.private_subnet_map
  vpc_id            = aws_vpc.test-lab-vpc.id
  cidr_block        = each.value.cidr
  availability_zone = each.value.az

  tags = { Name = "test-lab-private-${each.key}" }
}
```

#### vpc.tf

```hcl
resource "aws_vpc" "test-lab-vpc" {
    cidr_block = var.vpc_cidr
    enable_dns_hostnames = true
    enable_dns_support = true

    tags = {
        Name = "test-lab-vpc"
    }
  
}
```

#### variables.tf

```hcl
variable "vpc_cidr" {
    type = string
    default = "10.1.0.0/16"
    description = "VPC CIDR"
  
}

variable "public_subnet_map" {
  default = {
    "a1" = { cidr = "10.1.1.0/24", az = "ap-northeast-2a" }
    "c1" = { cidr = "10.1.2.0/24", az = "ap-northeast-2c" }
  }
}

variable "private_subnet_map" {
  default = {
    "web-01" = { cidr = "10.1.3.0/24", az = "ap-northeast-2a" }
    "web-02" = { cidr = "10.1.4.0/24", az = "ap-northeast-2c" }
    "db-01"  = { cidr = "10.1.5.0/24", az = "ap-northeast-2a" }
    "db-02"  = { cidr = "10.1.6.0/24", az = "ap-northeast-2c" }
  }
}
```

### 2. ec2 인스턴스 생성  (ec2_instance 경로)

#### provider.tf

```hcl
provider "aws" {
  region = "ap-northeast-2" 
  profile = "test-lab"
}
```

#### ami.tf

```hcl
# 최신 Amazon Linux 2023 AMI 정보 가져오기
data "aws_ami" "amazon2023-ami" {
  most_recent = true
  owners      = ["amazon"] #ami 소유자

  filter {
    name   = "name"
    # Amazon Linux 2023의 표준 이름 패턴
    values = ["al2023-ami-2023*-x86_64"] 
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}
```

#### bastion-ec2.tf

```hcl
#베스천 ec2 data 소스(값 동적 작동을 위함)
data "aws_subnet" "bastion_public" {
  filter {
    name   = "tag:Name"
    # 변수를 조합해 "test-lab-public-a1"이라는 이름을 동적으로 생성해 검색
    values = ["test-lab-public-a1"]
  }
}

##베스천 ec2 생성
resource "aws_instance" "bastion-ec2" {
    ami = data.aws_ami.amazon2023-ami.id
    instance_type = "t3.micro"
    subnet_id = data.aws_subnet.bastion_public.id
    vpc_security_group_ids = [ aws_security_group.bastion-sg.id ]
    key_name = "test-lab-key"

    user_data = <<-EOF
    #!/bin/bash
    echo "bastion install" >> /tmp/test.txt
    EOF

    tags = {
        Name = "bastion-ec2"
    }
}

##베스천 ec2 연결 EIP
resource "aws_eip" "bastion-ec2-eip" {
    instance = aws_instance.bastion-ec2.id ##위에 생성하는ec2 인스턴스
    domain = "vpc"

    tags = {
        Name = "bastion-ec2-eip"
    }
  
}
```

#### bastion-sg.tf

```hcl
data "aws_vpc" "aws_vpc_value" {
  filter {
    name   = "tag:Name"
    values = ["test-lab-vpc"] 
  }
}

resource "aws_security_group" "bastion-sg" {
    name = "bastion-sg"
    vpc_id = data.aws_vpc.aws_vpc_value.id

   ingress {
    from_port = 22
    to_port = 22
    protocol = "tcp"
    cidr_blocks = ["203.0.113.12/32"]
   }

   egress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
   }

   tags = {
    Name = "bastion-sg"
   }
}
```

#### outputs.tf

```hcl
##베스천 IP확인
output "bastion-ec2-eip" {
    value = aws_eip.bastion-ec2-eip.public_ip
}

##사설ec2 IP
output "private_ec2_web01_ip" {
   value = aws_instance.private-ec2-web01.private_ip
}

output "private_ec2_web02_ip" {
   value = aws_instance.private-ec2-web02.private_ip
}
```

#### private-ec2-sg.tf

```
##alb sg 연결을 위한 data,alb생성 후 주석 해제 후 apply
#data "aws_security_group" "example_alb_sg" {
#  filter {
#    name   = "tag:Name"
#    values = ["example-alb-sg"]
#  }
#}

resource "aws_security_group" "private-sg" {
    name = "private-sg" 
    vpc_id = data.aws_vpc.aws_vpc_value.id
##베스천 SSH
    ingress {
        from_port = 22
        to_port = 22
        protocol = "tcp"
        security_groups = [aws_security_group.bastion-sg.id]
    }
##HTTP 허용
    ingress {
        from_port = 80
        to_port = 80
        protocol = "tcp"
        cidr_blocks = ["0.0.0.0/0"] ##임시 허용,alb 생성 후 alb만 접근 허용
        #security_groups = [aws_security_group.test-lab-alb-sg.id] ##alb만 접근하기 위한 sg 위해 alb생성 후 any 주석처리후 주석해제
    }
    egress {
        from_port = 0
        to_port = 0
        protocol = "-1"
        cidr_blocks = ["0.0.0.0/0"]
    }
    tags = {
        Name = "private-sg"
    }
}
```

#### private-ec2.tf

```hcl
# ec2 web01 tag
data "aws_subnet" "private_ec2-web" {
  filter {
    name   = "tag:Name"
    # private subnet web01
    values = ["test-lab-private-web-01"]
  }
}
##ec2 private web01
resource "aws_instance" "private-ec2-web01" {
    ami = data.aws_ami.amazon2023-ami.id
    instance_type = "t3.micro"
    subnet_id = data.aws_subnet.private_ec2-web.id
    vpc_security_group_ids = [ aws_security_group.private-sg.id ]
    key_name = "test-lab-key"

##생성한 s3연결 iam role 프로파일
    iam_instance_profile = aws_iam_instance_profile.ec2_s3_test_ha_profile.name

    user_data = <<-EOF
    #!/bin/bash
    sudo dnf install -y httpd php php-mysqlnd php-mbstring php-xml mariadb105
    sudo mkdir /var/www/html/board
    sudo wget https://github.com/aws/aws-sdk-php/releases/download/3.376.0/aws.zip -P /var/www/html/board/
    sudo unzip /var/www/html/board/aws.zip -d /var/www/html/board/aws
    sudo systemctl start httpd
    sudo systemctl enable httpd
    EOF

    tags = {
        Name = "private-ec2-web01"
    }
}

## ec2 web02 tag
data "aws_subnet" "private_ec2-web2" {
  filter {
    name   = "tag:Name"
    # private subnet web02
    values = ["test-lab-private-web-02"]
  }
}
##ec2 private web02
resource "aws_instance" "private-ec2-web02" {
    ami = data.aws_ami.amazon2023-ami.id
    instance_type = "t3.micro"
    subnet_id = data.aws_subnet.private_ec2-web2.id
    vpc_security_group_ids = [ aws_security_group.private-sg.id ]
    key_name = "test-lab-key"

##생성한 s3연결 iam role 프로파일
    iam_instance_profile = aws_iam_instance_profile.ec2_s3_test_ha_profile.name
    
    user_data = <<-EOF
    #!/bin/bash
    sudo dnf install -y httpd php php-mysqlnd php-mbstring php-xml mariadb105
    sudo mkdir /var/www/html/board
    sudo wget https://github.com/aws/aws-sdk-php/releases/download/3.376.0/aws.zip -P /var/www/html/board/
    sudo unzip /var/www/html/board/aws.zip -d /var/www/html/board/aws
    sudo systemctl start httpd
    sudo systemctl enable httpd
    EOF

    tags = {
        Name = "private-ec2-web02"
    }
}
```

#### s3-iam.tf

```hcl
#IAM role 생성
resource "aws_iam_role" "ec2_s3_example_role" {
  name = "ec2-s3-example-access-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

# IAM policy 정책 설정
resource "aws_iam_policy" "s3_example_access_policy" {
  name        = "example-s3-1234-access-policy"
  description = "example-s3-1234-access-policy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # s3 모든 권한 허용,특정 s3버킷만
        Action   = "s3:*"
        Effect   = "Allow"
        Resource = [
          "arn:aws:s3:::example-s3-1234",      # 생성한 s3 버킷만 권한
          "arn:aws:s3:::example-s3-1234/*"    # 생성한 s3 버킷 내부의 모든 파일에 대한 권한
        ]
      }
    ]
  })
}

# 생성한 정책을 Role에 연결
resource "aws_iam_role_policy_attachment" "s3_example_attach" {
  role       = aws_iam_role.ec2_s3_example_role.name
  policy_arn = aws_iam_policy.s3_example_access_policy.arn
}

# IAM Instance Profile 생성 
resource "aws_iam_instance_profile" "ec2_s3_test_ha_profile" {
  name = "ec2-s3-example-profile"
  role = aws_iam_role.ec2_s3_example_role.name
}
```

#웹 사이트 내용(/var/www/html/board/)

#### index.php

```php
<?php
require_once 'config.php';

// 게시글 목록 조회
$stmt = $pdo->query("SELECT * FROM posts ORDER BY id DESC");
$posts = $stmt->fetchAll(PDO::FETCH_ASSOC);
?>
<!DOCTYPE html>
<html lang="ko">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>간단 게시판</title>
    <link rel="stylesheet" href="style.css">
</head>
<body>
    <div class="container">
        <h1>📋 간단 게시판</h1>
        
        <div class="btn-wrap">
            <a href="write.php" class="btn btn-primary">✏️ 글쓰기</a>
        </div>

        <table>
            <thead>
                <tr>
                    <th width="60">번호</th>
                    <th>제목</th>
                    <th width="100">작성자</th>
                    <th width="120">작성일</th>
                    <th width="60">조회</th>
                </tr>
            </thead>
            <tbody>
                <?php if (count($posts) > 0): ?>
                    <?php foreach ($posts as $post): ?>
                    <tr>
                        <td><?= $post['id'] ?></td>
                        <td class="title">
                            <a href="view.php?id=<?= $post['id'] ?>">
                                <?= htmlspecialchars($post['title']) ?>
                            </a>
                        </td>
                        <td><?= htmlspecialchars($post['author']) ?></td>
                        <td><?= date('Y-m-d', strtotime($post['created_at'])) ?></td>
                        <td><?= $post['views'] ?></td>
                    </tr>
                    <?php endforeach; ?>
                <?php else: ?>
                    <tr>
                        <td colspan="5" class="empty">게시글이 없습니다.</td>
                    </tr>
                <?php endif; ?>
            </tbody>
        </table>
    </div>
</body>
</html>
```

#### config.php

```php
<?php
// 1. AWS SDK 로드 (경로가 맞는지 확인하세요)
require_once 'aws/aws-autoloader.php';

use Aws\S3\S3Client;

// cf 주소 (맞는 경로로 수정)
define('CF_URL', 'https://d12345678abcde.cloudfront.net/');
// 2. DB 설정
define('DB_HOST', 'test-rds.xxxxxxxxxxxx.ap-northeast-2.rds.amazonaws.com');
define('DB_NAME', 'board_db');
define('DB_USER', 'board_user');
define('DB_PASS', '<PASSWORD>');

// 3. S3 설정
$bucketName = 'example-s3-1234'; // 본인의 버킷명
$region = 'ap-northeast-2';    // 본인의 리전

// 4. S3 클라이언트 초기화 (IAM Role 사용 시 credentials 생략)
try {
    $s3Client = new S3Client([
        'region'  => $region,
        'version' => 'latest'
    ]);
} catch (Exception $e) {
    die("S3 클라이언트 초기화 실패: " . $e->getMessage());
}

// 5. PDO 연결
try {
    $pdo = new PDO(
        "mysql:host=" . DB_HOST . ";dbname=" . DB_NAME . ";charset=utf8mb4",
        DB_USER,
        DB_PASS,
        [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]
    );
} catch (PDOException $e) {
    die("DB 연결 실패: " . $e->getMessage());
}
?>

```

#### edit.php

```php
<?php
require_once 'config.php';

$id = (int)($_GET['id'] ?? 0);
if (!$id) {
    header("Location: index.php");
    exit;
}

// 기존 게시글 정보 조회
$stmt = $pdo->prepare("SELECT * FROM posts WHERE id = ?");
$stmt->execute([$id]);
$post = $stmt->fetch();

if (!$post) {
    echo "<script>alert('존재하지 않는 글입니다.'); location.href='index.php';</script>";
    exit;
}

$error = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $title = trim($_POST['title'] ?? '');
    $author = trim($_POST['author'] ?? '');
    $content = trim($_POST['content'] ?? '');
    $imageName = $post['image']; // 기본값은 기존 이미지 유지

    // 새로운 이미지 업로드 처리
    if (isset($_FILES['image']) && $_FILES['image']['error'] === UPLOAD_ERR_OK) {
        $file = $_FILES['image'];
        $allowedTypes = ['image/jpeg', 'image/png', 'image/gif', 'image/webp'];
        
        if (!in_array($file['type'], $allowedTypes)) {
            $error = "이미지 파일만 가능합니다.";
        } else {
            $ext = pathinfo($file['name'], PATHINFO_EXTENSION);
            $newImageKey = 'posts/' . time() . '_' . uniqid() . '.' . $ext;

            try {
                // 1. 새 이미지를 S3에 업로드
                $s3Client->putObject([
                    'Bucket'      => $bucketName,
                    'Key'         => $newImageKey,
                    'SourceFile'  => $file['tmp_name'],
                    'ContentType' => $file['type']
                ]);

                // 2. 기존 이미지가 S3에 있었다면 삭제
                if ($post['image']) {
                    $s3Client->deleteObject([
                        'Bucket' => $bucketName,
                        'Key'    => $post['image'],
                    ]);
                }
                
                $imageName = $newImageKey; // DB에 저장할 변수 업데이트
            } catch (Exception $e) {
                $error = "S3 작업 실패: " . $e->getMessage();
            }
        }
    }

    // DB 업데이트
    if (!$error && $title && $author && $content) {
        $stmt = $pdo->prepare("UPDATE posts SET title = ?, author = ?, content = ?, image = ? WHERE id = ?");
        $stmt->execute([$title, $author, $content, $imageName, $id]);
        header("Location: view.php?id=" . $id);
        exit;
    }
}
?>
<!DOCTYPE html>
<html lang="ko">
<head>
    <meta charset="UTF-8">
    <title>글 수정 - 간단 게시판</title>
    <link rel="stylesheet" href="style.css">
</head>
<body>
    <div class="container">
        <h1>📝 글 수정</h1>
        <?php if ($error): ?><p class="error"><?= $error ?></p><?php endif; ?>

        <form method="POST" enctype="multipart/form-data" class="form">
            <div class="form-group">
                <label>제목</label>
                <input type="text" name="title" value="<?= htmlspecialchars($post['title']) ?>" required>
            </div>
            <div class="form-group">
                <label>작성자</label>
                <input type="text" name="author" value="<?= htmlspecialchars($post['author']) ?>" required>
            </div>
            <div class="form-group">
                <label>이미지 수정 (선택)</label>
                <?php if ($post['image']): ?>
                    <div style="margin-bottom:10px;">
					<img src="<?= CF_URL . htmlspecialchars($post['image']) ?>" style="max-width:150px; border-radius:5px;">
                    <br><small>현재 파일: <?= htmlspecialchars($post['image']) ?></small>
                    </div>
                <?php endif; ?>
                <input type="file" name="image" accept="image/*">
            </div>
            <div class="form-group">
                <label>내용</label>
                <textarea name="content" rows="10" required><?= htmlspecialchars($post['content']) ?></textarea>
            </div>
            <div class="btn-wrap">
                <button type="submit" class="btn btn-primary">수정완료</button>
                <a href="view.php?id=<?= $id ?>" class="btn">취소</a>
            </div>
        </form>
    </div>
</body>
</html>

```

#### view.php

```php
<?php
require_once 'config.php';
// * [추가] S3 버킷 경로 구성을 위해 설정 (SDK까지는 필요 없으나 버킷명 관리를 위해 추가)
//$bucketName = 'example-s3-1234';
//$region = 'ap-northeast-2';

// cf주소

$id = (int)($_GET['id'] ?? 0);

if (!$id) {
    header("Location: index.php");
    exit;
}

// 조회수 증가
$pdo->prepare("UPDATE posts SET views = views + 1 WHERE id = ?")->execute([$id]);

// 게시글 조회
$stmt = $pdo->prepare("SELECT * FROM posts WHERE id = ?");
$stmt->execute([$id]);
$post = $stmt->fetch(PDO::FETCH_ASSOC);

if (!$post) {
    echo "<script>alert('존재하지 않는 글입니다.'); location.href='index.php';</script>";
    exit;
}
?>
<!DOCTYPE html>
<html lang="ko">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title><?= htmlspecialchars($post['title']) ?> - 간단 게시판</title>
    <link rel="stylesheet" href="style.css">
</head>
<body>
    <div class="container">
        <div class="post-view">
            <h1><?= htmlspecialchars($post['title']) ?></h1>
            <div class="post-info">
                <span>👤 <?= htmlspecialchars($post['author']) ?></span>
                <span>📅 <?= $post['created_at'] ?></span>
                <span>👁️ <?= $post['views'] ?></span>
            </div>

            <?php if ($post['image']): ?>
            <div class="post-image">
				<img src="<?= CF_URL . htmlspecialchars($post['image']) ?>" alt="첨부 이미지" style="max-width: 100%;">
            </div>
            <?php endif; ?>

            <div class="post-content">
                <?= nl2br(htmlspecialchars($post['content'])) ?>
            </div>
        </div>

        <div class="btn-wrap">
            <a href="index.php" class="btn">목록</a>
            <a href="edit.php?id=<?= $post['id'] ?>" class="btn btn-primary">수정</a>
            <a href="delete.php?id=<?= $post['id'] ?>" class="btn btn-danger"
               onclick="return confirm('정말 삭제하시겠습니까?')">삭제</a>
        </div>
    </div>
</body>
</html>

```

#### delete.php

```php
<?php
require_once 'config.php';

$id = (int)($_GET['id'] ?? 0);

if (!$id) {
    header("Location: index.php");
    exit;
}

try {
    // 1. 삭제 전, 해당 글의 이미지 경로 먼저 조회
    $stmt = $pdo->prepare("SELECT image FROM posts WHERE id = ?");
    $stmt->execute([$id]);
    $post = $stmt->fetch();

    if ($post) {
        // 2. S3에서 이미지 파일 삭제
        if ($post['image']) {
            try {
                $s3Client->deleteObject([
                    'Bucket' => $bucketName,
                    'Key'    => $post['image']
                ]);
            } catch (Exception $e) {
                // 삭제 실패 시 로그를 남기거나 무시 (DB는 지워야 하므로)
            }
        }

        // 3. DB에서 데이터 삭제
        $stmt = $pdo->prepare("DELETE FROM posts WHERE id = ?");
        $stmt->execute([$id]);
    }

    header("Location: index.php");
    exit;

} catch (PDOException $e) {
    die("삭제 처리 중 오류 발생: " . $e->getMessage());
}

```

#### write.php

```php
<?php
require_once 'config.php';
require_once 'aws/aws-autoloader.php'; // * [추가] 수동 다운로드한 SDK 로더 호출

use Aws\S3\S3Client;
use Aws\Exception\S3Exception;

// * [설정] S3 클라이언트 초기화
$s3Client = new S3Client([
    'region'      => 'ap-northeast-2',
    'version'     => 'latest',
//    'credentials' => [
//        'key'    => 'YOUR_ACCESS_KEY',    // * 실제 발급받은 Access Key 입력
//        'secret' => 'YOUR_SECRET_KEY', // * 실제 발급받은 Secret Key 입력
//    ],
]);

$bucketName = 'example-s3-1234'; // * [변경] 생성하신 버킷 이름

$error = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $title = trim($_POST['title'] ?? '');
    $author = trim($_POST['author'] ?? '');
    $content = trim($_POST['content'] ?? '');
    $imageName = null;

    // 이미지 업로드 처리
    if (isset($_FILES['image']) && $_FILES['image']['error'] === UPLOAD_ERR_OK) {
        $file = $_FILES['image'];

        // 허용 확장자
        $allowedTypes = ['image/jpeg', 'image/png', 'image/gif', 'image/webp'];
        $maxSize = 5 * 1024 * 1024; // 5MB

        if (!in_array($file['type'], $allowedTypes)) {
            $error = "이미지 파일만 업로드 가능합니다. (JPG, PNG, GIF, WEBP)";
        } elseif ($file['size'] > $maxSize) {
            $error = "파일 크기는 5MB 이하만 가능합니다.";
        } else {
            // 고유 파일명 생성
            $ext = pathinfo($file['name'], PATHINFO_EXTENSION);
            // * [변경] S3 내 'posts' 폴더에 저장되도록 설정
            $imageName = 'posts/' . time() . '_' . uniqid() . '.' . $ext;

            try {
                // * [변경] move_uploaded_file 대신 S3 putObject 사용
                $s3Client->putObject([
                    'Bucket'      => $bucketName,    // * test_buket123 버킷 사용
                    'Key'         => $imageName,     // * S3 내 저장될 전체 경로/파일명
                    'SourceFile'  => $file['tmp_name'],
                    'ContentType' => $file['type']    // * 브라우저 뷰어 호환성 유지
                ]);
            } catch (S3Exception $e) {
                // * [추가] 업로드 에러 처리
                $error = "S3 업로드 실패: " . $e->getAwsErrorMessage();
                $imageName = null;
            }
        }
    }

    // DB 저장
    if (!$error && $title && $author && $content) {
        // * DB에는 'posts/파일명.ext' 형태로 경로 문자열이 저장됨
        $stmt = $pdo->prepare("INSERT INTO posts (title, author, content, image) VALUES (?, ?, ?, ?)");
        $stmt->execute([$title, $author, $content, $imageName]);

        header("Location: index.php");
        exit;
    } elseif (!$error) {
        $error = "모든 항목을 입력해주세요.";
    }
}
?>
<!DOCTYPE html>
<html lang="ko">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>글쓰기 - 간단 게시판</title>
    <link rel="stylesheet" href="style.css">
</head>
<body>
    <div class="container">
        <h1>✏️ 글쓰기</h1>

        <?php if ($error): ?>
            <p class="error"><?= htmlspecialchars($error) ?></p>
        <?php endif; ?>

        <form method="POST" enctype="multipart/form-data" class="form">
            <div class="form-group">
                <label>제목</label>
                <input type="text" name="title" required>
            </div>
            <div class="form-group">
                <label>작성자</label>
                <input type="text" name="author" required>
            </div>
            <div class="form-group">
                <label>이미지 (선택)</label>
                <input type="file" name="image" accept="image/*" onchange="previewImage(this)">
                <div id="preview"></div>
            </div>
            <div class="form-group">
                <label>내용</label>
                <textarea name="content" rows="10" required></textarea>
            </div>
            <div class="btn-wrap">
                <button type="submit" class="btn btn-primary">등록</button>
                <a href="index.php" class="btn">취소</a>
            </div>
        </form>
    </div>

    <script>
    function previewImage(input) {
        const preview = document.getElementById('preview');
        if (input.files && input.files[0]) {
            const reader = new FileReader();
            reader.onload = function(e) {
                preview.innerHTML = '<img src="' + e.target.result + '" style="max-width:300px; margin-top:10px; border-radius:5px;">';
            }
            reader.readAsDataURL(input.files[0]);
        }
    }
    </script>
</body>
</html>

```

#### style.css

```php
* {
    margin: 0;
    padding: 0;
    box-sizing: border-box;
}

body {
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    background: #f5f5f5;
    color: #333;
    line-height: 1.6;
}

.container {
    max-width: 900px;
    margin: 30px auto;
    padding: 20px;
    background: #fff;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
}

h1 {
    margin-bottom: 20px;
    padding-bottom: 15px;
    border-bottom: 2px solid #eee;
    color: #333;
}

/* 테이블 */
table {
    width: 100%;
    border-collapse: collapse;
}

th, td {
    padding: 12px;
    text-align: center;
    border-bottom: 1px solid #eee;
}

th {
    background: #f8f9fa;
    font-weight: 600;
}

td.title {
    text-align: left;
}

td.title a {
    color: #333;
    text-decoration: none;
}

td.title a:hover {
    color: #007bff;
}

.empty {
    padding: 40px;
    color: #999;
}

/* 버튼 */
.btn-wrap {
    margin: 20px 0;
    text-align: right;
}

.btn {
    display: inline-block;
    padding: 10px 20px;
    background: #6c757d;
    color: #fff;
    text-decoration: none;
    border-radius: 5px;
    border: none;
    cursor: pointer;
    font-size: 14px;
}

.btn-primary {
    background: #007bff;
}

.btn-danger {
    background: #dc3545;
}

.btn:hover {
    opacity: 0.9;
}

/* 폼 */
.form-group {
    margin-bottom: 15px;
}

.form-group label {
    display: block;
    margin-bottom: 5px;
    font-weight: 600;
}

.form-group input,
.form-group textarea {
    width: 100%;
    padding: 10px;
    border: 1px solid #ddd;
    border-radius: 5px;
    font-size: 14px;
}

.form-group textarea {
    resize: vertical;
}

.error {
    background: #ffe6e6;
    color: #dc3545;
    padding: 10px;
    border-radius: 5px;
    margin-bottom: 15px;
}

/* 글 보기 */
.post-view h1 {
    border-bottom: none;
    margin-bottom: 10px;
}

.post-info {
    color: #666;
    font-size: 14px;
    padding-bottom: 15px;
    border-bottom: 1px solid #eee;
    margin-bottom: 20px;
}

.post-info span {
    margin-right: 15px;
}

.post-content {
    min-height: 200px;
    padding: 20px 0;
    line-height: 1.8;
}

/* 이미지 스타일 */
.post-image {
    margin: 20px 0;
    text-align: center;
}

.post-image img {
    max-width: 100%;
    max-height: 500px;
    border-radius: 10px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
}

.current-image {
    padding: 15px;
    background: #f8f9fa;
    border-radius: 5px;
    margin-bottom: 10px;
}

input[type="file"] {
    padding: 10px;
    border: 2px dashed #ddd;
    border-radius: 5px;
    width: 100%;
    cursor: pointer;
}

input[type="file"]:hover {
    border-color: #007bff;
}

#preview img {
    max-width: 300px;
    margin-top: 10px;
    border-radius: 5px;
    box-shadow: 0 2px 5px rgba(0,0,0,0.1);
}
```

### 2-1. 생성한 ec2 접속 확인

```
#생성한 테스트 ec2 IP
bastion-ec2-eip = "203.0.113.13"
private_ec2_web01_ip = "10.1.3.209"
private_ec2_web02_ip = "10.1.4.91"
```

#베스천 ec2 putty 설정 및 접속

![image.png](images/image-20.png)

#private  ec2(web01,web02) putty 접속

![image.png](images/image-21.png)

### 3. s3  생성 및 cloudfront 연결

#### provider.tf

```hcl
provider "aws" {
  region = "ap-northeast-2" 
  profile = "test-lab"
}
```

#### s3.tf

```hcl
#s3 버킷 생성
resource "aws_s3_bucket" "example" {
    bucket = "example-s3-1234" ##중복안되게 설정
    force_destroy = true ##삭제 시 폴더안에 파일도 함께 제거
}

#퍼블릭 액세스 비활성화
resource "aws_s3_bucket_public_access_block" "example" {
    bucket = aws_s3_bucket.example.id

    block_public_acls = true
    block_public_policy = true
    ignore_public_acls = true
    restrict_public_buckets = true
}
#CloudFront OAC 접근 허용
resource "aws_s3_bucket_policy" "example" {
    bucket = aws_s3_bucket.example.id
    
    policy = jsonencode({
        Version = "2012-10-17"
        Statement = [
        {
            Sid       = "AllowCloudFrontServicePrincipal"
            Effect    = "Allow"
            Principal = {
                Service = "cloudfront.amazonaws.com"
            }
            Action   = "s3:GetObject"
            Resource = "${aws_s3_bucket.example.arn}/*"
            Condition = {
                StringEquals = {
                    "AWS:SourceArn" = aws_cloudfront_distribution.example.arn
          }
        }
      }
    ]
  })
}
  
```

#### cloudfront.tf

```hcl
##OAC생성
resource "aws_cloudfront_origin_access_control" "example" {
  name                              = "s3-example-oac"
  description                       = "S3-example-oac"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "example" {
  enabled             = true
  default_root_object = "index.php"

  origin {
    domain_name              = aws_s3_bucket.example.bucket_regional_domain_name
    origin_id                = "s3-origin"
    origin_access_control_id = aws_cloudfront_origin_access_control.example.id
  }

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "s3-origin"

    viewer_protocol_policy = "redirect-to-https"

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
```

### 4. rds 생성

#### provider.tf

```hcl
provider "aws" {
  region = "ap-northeast-2" 
  profile = "test-lab"
}
```

#### rds-instance.tf

```hcl
# RDS MySQL 인스턴스 생성
resource "aws_db_instance" "test_ha_rds" {
  allocated_storage    = 20
  engine               = "mysql"
  engine_version       = "8.4"     
  instance_class       = "db.t3.micro" 
  db_name              = "example" 
  username             = "admin"
  password             = "<PASSWORD>"     
  parameter_group_name = "default.mysql8.4"
  identifier           = "test-lab-rds"
  
  db_subnet_group_name   = aws_db_subnet_group.rds_example_subnet_group.name
  vpc_security_group_ids = [aws_security_group.example_rds_sg.id]
  
  skip_final_snapshot  = true       # TEST 생성으로 삭제 시 스냅샷 생성 안함
  publicly_accessible  = false      # VPC안에서만 접근
  multi_az             = false      # TEST로 단일 가용 영역 사용

  tags = { 
    Name = "test-lab-rds" 
    }
}
```

#### rds-sg.tf

```hcl
data "aws_vpc" "aws_vpc_value" {
  filter {
    name   = "tag:Name"
    values = ["test-lab-vpc"] 
  }
}

##private sg data 소스
data "aws_security_group" "private_sg_data" {
  filter {
    name   = "group-name"
    values = ["private-sg"]
  }
}

resource "aws_security_group" "example_rds_sg" {
    name = "example-rds-sg"
    vpc_id = data.aws_vpc.aws_vpc_value.id

   ingress {
    from_port = 3306
    to_port = 3306
    protocol = "tcp"
    security_groups = [data.aws_security_group.private_sg_data.id]
   }

   egress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
   }

   tags = {
    Name = "test-lab-rds-sg"
   }
}
```

#### rds-subnet.tf

```hcl
#기존 생성 subnet db-01,db-02 서브넷 그룹
data "aws_subnets" "private_subnet_db" {
  filter {
    name   = "tag:Name"
    # private subnet web01
    values = ["test-lab-private-db-01", "test-lab-private-db-02"]
  }
}

#rds 서브넷 그룹 생성
resource "aws_db_subnet_group" "rds_example_subnet_group" {
  name       = "rds-private-subnet-group"
  subnet_ids = data.aws_subnets.private_subnet_db.ids

  tags = { 
    Name = "example rds subnet group" 
    }
}

```

### 5. ec2 웹서버 소스 복사 및 수정

#베스천 ec2에 소스 복사(소스파일이 로컬pc에 있어 sftp로 복사함)

![image.png](images/image-22.png)

#private ec2 web01,02 복사(베스천 ec2 → 각 private ec2로 전달)

![image.png](images/image-23.png)

#private ec2 web,01,02 소스파일 /var/www/html/board로 복사

```
sudo -i
cp -rp /home/ec2-user/{*.php,*.css} /var/www/html/board/
chown -R apache.apache /var/www/html/board
```

![image.png](images/image-24.png)

#rds db,계정,테이블 생성

```php
#테라폼으로 rds endpoint 확인
 > terraform state show aws_db_instance.test_ha_rds| Select-String "endpoint"
endpoint = "test-lab-rds.xxxxxxxxxxxx.ap-northeast-2.rds.amazonaws.com:3306"

#private ec2인스턴스 접속
#rds 접속(위에 endpoint값으로)
mysql -h test-lab-rds.xxxxxxxxxxxx.ap-northeast-2.rds.amazonaws.com -u admin -p
#DB및 계정 생성
CREATE DATABASE board_db DEFAULT CHARACTER SET utf8mb4;
CREATE USER 'board_user'@'%' IDENTIFIED BY '<PASSWORD>';
GRANT ALL PRIVILEGES ON board_db.* TO 'board_user'@'%';
FLUSH PRIVILEGES;
#테이블 생성
USE board_db;
CREATE DATABASE IF NOT EXISTS board_db DEFAULT CHARACTER SET utf8mb4;

-- 게시판 테이블 생성
CREATE TABLE posts (
    id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(200) NOT NULL,
    author VARCHAR(50) NOT NULL,
    content TEXT NOT NULL,
    image VARCHAR(255) DEFAULT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    views INT DEFAULT 0
);
```

![image.png](images/image-25.png)

#웹소스 수정(각각 private-ec2-web01,private-ec2-web02 config.php수정)

```php
#테라폼으로 cloudfront domain명 확인
terraform state show aws_cloudfront_distribution.example|Select-String "domain_name"

    domain_name                     = "dxxxxxxxxxxxxx.cloudfront.net"
    domain_name                 = "example-s3-1234.s3.ap-northeast-2.amazonaws.com"
        
#config.php 수정 내용
define('CF_URL', 'https://dxxxxxxxxxxxxx.cloudfront.net/'); //생성한 cloudfront값으로 변경(위에 확인값)
// 2. DB 설정
define('DB_HOST', 'test-lab-rds.xxxxxxxxxxxx.ap-northeast-2.rds.amazonaws.com'); //생성한 rds값으로 변경
define('DB_NAME', 'board_db');
define('DB_USER', 'board_user');
define('DB_PASS', '<PASSWORD>');

// 3. S3 설정
$bucketName = 'example-s3-1234'; // 생성한 s3 버킷으로 변경
//s3버킷은 테라폼으로 생성시 example-s3-1234로 만들어서 따로 설정필요X ,다른 이름으로 생성할경우 각각 .php파일들 $bucketName 수정 필요

#아파치 재시작
systemctl restart httpd
```

#ec2 로컬에서 접속확인

![image.png](images/image-26.png)

### 6. alb 생성 및 EC2 연결

```
#테라폼 alb 생성 dns 확인
test_terraform_web_test\test_alb> terraform state show aws_lb.example_alb |Select-String "dns_name" 

    dns_name  = "example-alb-0000000000.ap-northeast-2.elb.amazonaws.com"
```

#브라우저에서 접속확인

![image.png](images/image-27.png)

#### provider.tf

```hcl
provider "aws" {
  region = "ap-northeast-2" 
  profile = "test-lab"
}
```

#### test-alb.tf

```hcl
data "aws_vpc" "aws_vpc_value" {
  filter {
    name   = "tag:Name"
    values = ["test-lab-vpc"] 
  }
}

# alb sg 생성 (80포트 허용)
resource "aws_security_group" "example_alb_sg" {
  name        = "example-alb-sg"
  vpc_id      = data.aws_vpc.aws_vpc_value.id
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# alb 서브넷 data source
data "aws_subnets" "public_subnet_alb" {
  filter {
    name   = "tag:Name"
    # public subnet
    values = ["test-lab-public-a1", "test-lab-public-c1"]
  }
}

# alb 생성
resource "aws_lb" "example_alb" {
  name               = "example-alb"
  internal           = false # 외부 노출
  load_balancer_type = "application"
  security_groups    = [aws_security_group.example_alb_sg.id]
  # ALB는 반드시 가용영역 2개 이상
  subnets            = data.aws_subnets.public_subnet_alb.ids
  tags = { 
    Name = "example-alb" 
    }
}

```

#### test-tg.tf

```hcl
# 3. 대상 그룹 (Target Group) 생성
resource "aws_lb_target_group" "example_tg" {
  name     = "example-target-group"
  port     = 80
  protocol = "HTTP"
  vpc_id   = data.aws_vpc.aws_vpc_value.id

  # 헬스체크
  health_check {
    path                = "/board" # index.php가 있는 경로
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

data "aws_instances" "private_web" {
  filter {
    name   = "tag:Name"
    values = ["private-ec2-web01", "private-ec2-web02"]
  }
}

# 4. 대상 그룹에 EC2 인스턴스 등록
resource "aws_lb_target_group_attachment" "example_tg_attach" {
  # 인스턴스 for_each 반복해서 alb연결
  for_each         = toset(data.aws_instances.private_web.ids)
  target_group_arn = aws_lb_target_group.example_tg.arn
  target_id        = each.value # for_each로 반복해서 출력한 인스턴스ID
  port             = 80
}

# 5. 리스너 (Listener) 설정
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.example_alb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.example_tg.arn
  }
}
```

### 7. 환경 테스트

```
이미지 추가하여 글 생성시 해당 이미지는 외부사용자에게 cloundfront로 노출 확인
s3 버킷 -> posts/안에 저장 확인
```

![image.png](images/image-28.png)

![image.png](images/image-29.png)
