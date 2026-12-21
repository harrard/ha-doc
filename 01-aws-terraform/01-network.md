# AWS 테라폼 테스트(네트워크 생성)

```
##vscode
##vpc,subnet,route table,igw 생성
C:\terraform\test_terraform\test_network
Name
----
.terraform
.terraform.lock.hcl
provider.tf
public-igw.tf
route-table.tf
subnet.tf
terraform.tfstate
terraform.tfstate.backup
variables.tf
vpc.tf

```

### #프로바이더(provider.tf)

```
provider "aws" {
  region = "ap-northeast-2" 
}
```

### #변수(variables.tf)

```
variable "vpc_cidr" {
    type = string
    default = "10.0.0.0/16"
    description = "VPC CIDR"
  
}
```

### #VPC(vpc.tf)

```
resource "aws_vpc" "example-vpc" {
    cidr_block = var.vpc_cidr
    enable_dns_hostnames = true
    enable_dns_support = true

    tags = {
        Name = "vpc test"
    }
  
}
```

### #서브넷(subnet.tf)

```
#public subnet
resource "aws_subnet" "public-example-subnet" {
    vpc_id = aws_vpc.example-vpc.id
    cidr_block = "10.0.1.0/24"
    availability_zone = "ap-northeast-2a"

    tags = {
        Name = "public-example-subnet"
    }

}

#private subnet
resource "aws_subnet" "private-example-subnet" {
    vpc_id = aws_vpc.example-vpc.id
    cidr_block = "10.0.2.0/24"
    availability_zone = "ap-northeast-2c"

    tags = {
        Name = "private-example-subnet"
    }
  
}
```

### #인터넷게이트웨이(public-igw.tf)

```
resource "aws_internet_gateway" "example-igw" {
  vpc_id = aws_vpc.example-vpc.id

  tags = {
    Name = "example-igw"
  }
}
```

### #라우팅테이블(route-table.tf)

```
##public 라우팅 생성 및 인터넷 게이트웨이 연결
resource "aws_route_table" "public-example-rt" {
    vpc_id = aws_vpc.example-vpc.id

    route {
        cidr_block = "0.0.0.0/0"
        gateway_id = aws_internet_gateway.example-igw.id
    }

    tags = {
        Name = "public-example-rt"
    }
  
}

##public 라우팅 테이블 public 서브넷 연결
resource "aws_route_table_association" "public-example-rt-assoc" {
    subnet_id = aws_subnet.public-example-subnet.id
    route_table_id = aws_route_table.public-example-rt.id
}

##private 라우팅 테이블 생성
resource "aws_route_table" "private-example-rt" {
    vpc_id = aws_vpc.example-vpc.id

    tags = {
        Name = "private-example-rt"
    }
}

##private 라우팅 테이블 private 서브넷 연결
resource "aws_route_table_association" "private-example-rt-assoc" {
    subnet_id = aws_subnet.private-example-subnet.id
    route_table_id = aws_route_table.private-example-rt.id
  
}

```
