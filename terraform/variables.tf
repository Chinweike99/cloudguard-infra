variable "my_ip" {
  description = "Your public IPv4 address (run: curl -s ifconfig.me)"
  type        = string
}


variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefix for all AWS resources"
  type        = string
  default     = "cloudguard"
}

variable "mgmt_vpc_cidr" {
  description = "CIDR block for Management VPC (Jenkins & SonarQube)"
  type        = string
  default     = "10.0.0.0/16"
}

variable "app_vpc_cidr" {
  description = "CIDR block for Application VPC (ALB, App EC2, RDS)"
  type        = string
  default     = "10.1.0.0/16"
}

variable "key_name" {
  description = "Existing AWS EC2 Key Pair name"
  type        = string
  default     = "cloudguard-key"
}


variable "db_username" {
  description = "Master username for RDS PostgreSQL"
  type        = string
  default     = "cloudguard_admin"
}

variable "db_password" {
  description = "Master password for RDS PostgreSQL (min 8 chars)"
  type        = string
  sensitive   = true
}

