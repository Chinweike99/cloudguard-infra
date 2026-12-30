# Automatically fetch your current public IP so SSH is locked down to ONLY you
// data "http" "my_ip" {
//  url = "https://amazonaws.com"
// }
/**
 locals {
   my_ip_cidr = "${chomp(data.http.my_ip.response_body)}/32"
 }*/

# ==========================================
# 1. MANAGEMENT VPC (10.0.0.0/16)
# ==========================================
resource "aws_vpc" "mgmt" {
  cidr_block           = var.mgmt_vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = { Name = "${var.project_name}-mgmt-vpc" }
}

resource "aws_internet_gateway" "mgmt_igw" {
  vpc_id = aws_vpc.mgmt.id
  tags   = { Name = "${var.project_name}-mgmt-igw" }
}

resource "aws_subnet" "mgmt_public" {
  vpc_id                  = aws_vpc.mgmt.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "us-east-1a"
  map_public_ip_on_launch = true

  tags = { Name = "${var.project_name}-mgmt-public-subnet" }
}

resource "aws_route_table" "mgmt_public_rt" {
  vpc_id = aws_vpc.mgmt.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.mgmt_igw.id
  }

  # Route traffic destined for Application VPC across the VPC Peering connection
  route {
    cidr_block                = var.app_vpc_cidr
    vpc_peering_connection_id = aws_vpc_peering_connection.mgmt_to_app.id
  }

  tags = { Name = "${var.project_name}-mgmt-public-rt" }
}

resource "aws_route_table_association" "mgmt_public_assoc" {
  subnet_id      = aws_subnet.mgmt_public.id
  route_table_id = aws_route_table.mgmt_public_rt.id
}

# ==========================================
# 2. APPLICATION VPC (10.1.0.0/16)
# ==========================================
resource "aws_vpc" "app" {
  cidr_block           = var.app_vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = { Name = "${var.project_name}-app-vpc" }
}

resource "aws_internet_gateway" "app_igw" {
  vpc_id = aws_vpc.app.id
  tags   = { Name = "${var.project_name}-app-igw" }
}

# Public Subnets (For ALB, NAT Gateway, and Bastion Host)
resource "aws_subnet" "app_public_a" {
  vpc_id                  = aws_vpc.app.id
  cidr_block              = "10.1.1.0/24"
  availability_zone       = "us-east-1a"
  map_public_ip_on_launch = true

  tags = { Name = "${var.project_name}-app-public-a" }
}

resource "aws_subnet" "app_public_b" {
  vpc_id                  = aws_vpc.app.id
  cidr_block              = "10.1.2.0/24"
  availability_zone       = "us-east-1b"
  map_public_ip_on_launch = true

  tags = { Name = "${var.project_name}-app-public-b" }
}

# Private Subnets (For Axum App EC2 and RDS Database)
resource "aws_subnet" "app_private_a" {
  vpc_id            = aws_vpc.app.id
  cidr_block        = "10.1.10.0/24"
  availability_zone = "us-east-1a"

  tags = { Name = "${var.project_name}-app-private-a" }
}

resource "aws_subnet" "app_private_b" {
  vpc_id            = aws_vpc.app.id
  cidr_block        = "10.1.11.0/24"
  availability_zone = "us-east-1b"

  tags = { Name = "${var.project_name}-app-private-b" }
}

# NAT Gateway (Allows Private Subnets to pull Docker images & OS updates)
resource "aws_eip" "nat_eip" {
  domain = "vpc"
  tags   = { Name = "${var.project_name}-nat-eip" }
}

resource "aws_nat_gateway" "app_nat" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.app_public_a.id
  depends_on    = [aws_internet_gateway.app_igw]

  tags = { Name = "${var.project_name}-app-nat" }
}

# Public Route Table (Application VPC)
resource "aws_route_table" "app_public_rt" {
  vpc_id = aws_vpc.app.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.app_igw.id
  }

  tags = { Name = "${var.project_name}-app-public-rt" }
}

resource "aws_route_table_association" "app_public_a_assoc" {
  subnet_id      = aws_subnet.app_public_a.id
  route_table_id = aws_route_table.app_public_rt.id
}

resource "aws_route_table_association" "app_public_b_assoc" {
  subnet_id      = aws_subnet.app_public_b.id
  route_table_id = aws_route_table.app_public_rt.id
}

# Private Route Table (Application VPC -> NAT Gateway + VPC Peering)
resource "aws_route_table" "app_private_rt" {
  vpc_id = aws_vpc.app.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.app_nat.id
  }

  # Allow return traffic to Management VPC (Jenkins) over VPC Peering
  route {
    cidr_block                = var.mgmt_vpc_cidr
    vpc_peering_connection_id = aws_vpc_peering_connection.mgmt_to_app.id
  }

  tags = { Name = "${var.project_name}-app-private-rt" }
}

resource "aws_route_table_association" "app_private_a_assoc" {
  subnet_id      = aws_subnet.app_private_a.id
  route_table_id = aws_route_table.app_private_rt.id
}

resource "aws_route_table_association" "app_private_b_assoc" {
  subnet_id      = aws_subnet.app_private_b.id
  route_table_id = aws_route_table.app_private_rt.id
}

# ==========================================
# 3. VPC PEERING (Management <-> Application)
# ==========================================
resource "aws_vpc_peering_connection" "mgmt_to_app" {
  vpc_id      = aws_vpc.mgmt.id
  peer_vpc_id = aws_vpc.app.id
  auto_accept = true

  tags = { Name = "${var.project_name}-mgmt-to-app-peering" }
}

