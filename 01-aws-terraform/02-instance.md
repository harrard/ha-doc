# AWS 테라폼 테스트(인스턴스 생성)

```
##vscode
##sg,ec2,eip 생성
C:\terraform\test_terraform\ec2_instance
Name
----
.terraform
.terraform.lock.hcl
bastion-ec2.tf
bastion-sg.tf
outputs.tf
private-ec2-sg.tf
private-ec2.tf
provider.tf
terraform.tfstate
terraform.tfvars
variables.tf

```

### #프로바이더(provider.tf)

```
provider "aws" {
  region = "ap-northeast-2" 
}
```

### #베스천SG생성(bastion-sg.tf)

```
resource "aws_security_group" "bastion-sg" {
    name = "bastion-sg"
    vpc_id = var.example-vpc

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

### #프라이빗영역 sg생성 (private-ec2-sg.tf)

```
resource "aws_security_group" "private-sg" {
    name = "private-sg" 
    vpc_id = var.example-vpc

    ingress {
        from_port = 22
        to_port = 22
        protocol = "tcp"
        security_groups = [aws_security_group.bastion-sg.id]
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

### #베스천ec2 인스턴스 생성(bastion-ec2.tf)

```
##베스천 ec2
resource "aws_instance" "bastion-ec2" {
    ami = "ami-0092e0c93f74c293a"
    instance_type = "t3.micro"
    subnet_id = var.public-example-subnet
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

### #프라이빗ec2 인스턴스 생성(private-ec2.tf)

```
resource "aws_instance" "private-ec2" {
    ami = "ami-0092e0c93f74c293a"
    instance_type = "t3.micro"
    subnet_id = var.private-example-subnet
    vpc_security_group_ids = [ aws_security_group.private-sg.id ]
    key_name = "test-lab-key"

    tags = {
        Name = "private-ec2"
    }
}
```

### #변수(variables.tf)

```
variable "example-vpc" {
    type = string    
}

variable "public-example-subnet" {
    type = string    
}

variable "private-example-subnet" {
    type = string    
}
```

### #변수값 정의(terraform.tfvars)

```
example-vpc = "vpc-0f23621db97993fe7"
public-example-subnet = "subnet-0a5e0cae190e6ffcf"
private-example-subnet = "subnet-00f26d4851839e793"
```

### #실행후 결과값 확인(outputs.tf)

```
##베스천 IP확인
output "bastion-ec2-eip" {
    value = aws_eip.bastion-ec2-eip.public_ip
}
```
