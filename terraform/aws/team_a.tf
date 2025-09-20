# VPC Setup Team A
resource "aws_vpc" "ccf_demo_vpc_team_a" {
  cidr_block = local.vpc_cidr

  tags = {
    Name = "CCF_demo_VPC_team_a"
  }
}

# Subnet Setup Team A
/**
AWS Subnet Design:

Public: 10.0.1.0/20   # 10.0.0.0 - 10.0.15.255
  AZ-1: 10.0.0.0/22   # 10.0.0.0 - 10.0.3.255
  AZ-2: 10.0.4.0/22   # 10.0.4.0 - 10.0.7.255
  AZ-3: 10.0.8.0/22   # 10.0.8.0 - 10.0.11.255
  Spare: 10.0.12.0/22 # 10.0.12.0 - 10.0.15.255

Private: 10.0.16.0/20 # 10.0.16.0 - 10.0.31.255
  AZ-1: 10.0.16.0/22  # 10.0.16.0 - 10.0.19.255
  AZ-2: 10.0.20.0/22  # 10.0.20.0 - 10.0.23.255
  AZ-3: 10.0.24.0/22  # 10.0.24.0 - 10.0.27.255
  Spare: 10.0.28.0/22 # 10.0.28.0 - 10.0.31.255

Spare: 10.0.32.0/20 # Capable of supporting a bunch more subnets.
 **/


resource "aws_subnet" "public_az_1_team_a" {
  vpc_id                  = aws_vpc.ccf_demo_vpc_team_a.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 6, 0)
  availability_zone       = "eu-west-2a"
  map_public_ip_on_launch = true

  tags = {
    Name = "CCF_demo_public_az_1_team_a"
  }
}

resource "aws_subnet" "public_az_2_team_a" {
  vpc_id                  = aws_vpc.ccf_demo_vpc_team_a.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 6, 1)
  availability_zone       = "eu-west-2b"
  map_public_ip_on_launch = true

  tags = {
    Name = "CCF_demo_public_az_2_team_a"
  }
}

resource "aws_subnet" "public_az_3_team_a" {
  vpc_id                  = aws_vpc.ccf_demo_vpc_team_a.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 6, 2)
  availability_zone       = "eu-west-2c"
  map_public_ip_on_launch = true

  tags = {
    Name = "CCF_demo_public_az_3_team_a"
  }
}

resource "aws_subnet" "public_spare_team_a" {
  vpc_id                  = aws_vpc.ccf_demo_vpc_team_a.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 6, 3)
  map_public_ip_on_launch = true

  tags = {
    Name = "CCF_demo_public_spare_team_a"
  }
}

resource "aws_subnet" "private_az_1_team_a" {
  vpc_id                  = aws_vpc.ccf_demo_vpc_team_a.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 6, 4)
  availability_zone       = "eu-west-2a"
  map_public_ip_on_launch = false

  tags = {
    Name = "CCF_demo_private_az_1_team_a"
  }
}

resource "aws_subnet" "private_az_2_team_a" {
  vpc_id                  = aws_vpc.ccf_demo_vpc_team_a.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 6, 5)
  availability_zone       = "eu-west-2b"
  map_public_ip_on_launch = false

  tags = {
    Name = "CCF_demo_private_az_2_team_a"
  }
}

resource "aws_subnet" "private_az_3_team_a" {
  vpc_id                  = aws_vpc.ccf_demo_vpc_team_a.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 6, 6)
  availability_zone       = "eu-west-2c"
  map_public_ip_on_launch = false

  tags = {
    Name = "CCF_demo_private_az_3_team_a"
  }
}

resource "aws_subnet" "private_spare_team_a" {
  vpc_id                  = aws_vpc.ccf_demo_vpc_team_a.id
  cidr_block              = cidrsubnet(local.vpc_cidr, 6, 7)
  map_public_ip_on_launch = false

  tags = {
    Name = "CCF_demo_private_spare_team_a"
  }
}

# Security Groups
resource "aws_security_group" "bastion_sg_team_a" {
  vpc_id = aws_vpc.ccf_demo_vpc_team_a.id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "CCF_demo_bastion_sg_team_a"
  }
}

resource "aws_security_group" "app_sg_team_a" {
  vpc_id = aws_vpc.ccf_demo_vpc_team_a.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "CCF_demo_App_SG_team_a"
  }
}

resource "aws_security_group" "db_sg_team_a" {
  vpc_id = aws_vpc.ccf_demo_vpc_team_a.id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.app_sg_team_a.id]
  }

  tags = {
    Name = "CCF_demo_DB_SG_team_a"
  }
}

resource "aws_security_group" "violating_sg_team_a" {
  name        = "violating_sg_team_a"
  description = "Security group with multiple violations for testing - omit rules while running CCF and watch the Findings/Observations drop off"

  # Rule: _deny_icmp_access
  ingress {
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allows ICMP from anywhere (violation)"
  }

  # Rule: _deny_open_database_ports
  ingress {
    from_port   = 3306
    to_port     = 3306
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allows MySQL from anywhere (violation)"
  }

  ingress {
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allows PostgreSQL from anywhere (violation)"
  }

  ingress {
    from_port   = 1433
    to_port     = 1433
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allows MSSQL from anywhere (violation)"
  }

  # Rule: _deny_open_rdp
  ingress {
    from_port   = 3389
    to_port     = 3389
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allows RDP from anywhere (violation)"
  }

  # Rule: _deny_open_ssh
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allows SSH from anywhere (violation)"
  }

  # Rule: _deny_permissive_cidr
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allows HTTP from anywhere (violation)"
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/1"]
    description = "Allows HTTPS from a broad range (violation)"
  }

  ingress {
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/2"]
    description = "Allows HTTP-alt from a broad range (violation)"
  }

  # Rule: _deny_unrestricted_egress
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allows all outbound traffic (violation)"
  }

  tags = {
    Name = "CCF_violating_SG_team_a"
  }
}

# EC2 Instances
resource "aws_instance" "bastion_team_a" {
  ami             = "ami-0e56583ebfdfc098f"
  instance_type   = "t2.micro"
  subnet_id       = aws_subnet.public_az_1_team_a.id
  security_groups = [aws_security_group.bastion_sg_team_a.id]

  tags = {
    Name = "CCF_demo_Bastion_team_a"
  }
}

resource "aws_instance" "app_team_a" {
  ami             = "ami-0e56583ebfdfc098f"
  instance_type   = "t2.micro"
  subnet_id       = aws_subnet.private_az_1_team_a.id
  security_groups = [aws_security_group.app_sg_team_a.id]

  tags = {
    Name = "CCF_demo_App_team_a"
  }
}

# Generate a Secure Random Password that is allowed by RDS
resource "random_password" "db_master_password_team_a" {
  length           = 16
  special          = false
  upper            = true
  lower            = true
  numeric          = true
}

# Create a KMS Key for Encryption
resource "aws_kms_key" "db_key_team_a" {
  description             = "CCF_demo_team_a KMS key for encrypting RDS password"
  deletion_window_in_days = 10

  tags = {
    Name = "CCF_demo_KMS_Key_team_a"
  }
}

resource "aws_db_subnet_group" "database_team_a" {
  name = "database_team_a"
  subnet_ids = [
    aws_subnet.private_az_1_team_a.id,
    aws_subnet.private_az_2_team_a.id,
    aws_subnet.private_az_3_team_a.id,
  ]

  tags = {
    Name = "CCF_demo_RDS_subnet_group_team_a"
  }
}


## RDS Aurora PostgreSQL Cluster
#resource "aws_rds_cluster" "aurora_team_a" {
#  cluster_identifier     = "ccf-demo-aurora-team-a-cluster"
#  engine                 = "aurora-postgresql"
#  master_username        = "administrator"
#  master_password        = random_password.db_master_password_team_a.result
#  storage_encrypted      = true
#  kms_key_id             = aws_kms_key.db_key_team_a.arn
#  skip_final_snapshot    = true
#  vpc_security_group_ids = [aws_security_group.db_sg_team_a.id]
#  db_subnet_group_name   = aws_db_subnet_group.database_team_a.name
#
#  tags = {
#    Name = "CCF_demo_RDS_Cluster_team_a"
#  }
#}
