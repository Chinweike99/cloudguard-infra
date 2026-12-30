# CloudGuard Infra — End-to-End AWS DevSecOps & Cloud Infrastructure Platform

**CloudGuard** is a production-grade DevSecOps and Cloud Infrastructure portfolio project. It pairs a high-performance **Rust (Axum + SQLx)** infrastructure telemetry API with fully automated **Terraform** infrastructure across segmented AWS VPCs, **VPC Peering**, **Jenkins**, **SonarQube Quality Gates**, **Docker**, **RDS PostgreSQL**, **S3**, and event-driven **AWS Lambda** log alerting.

---

## Architecture Overview

```text
                       ┌──────────────────────────────────────────┐
                       │                 GitHub                   │
                       └────────────────────┬─────────────────────┘
                                            │ (Webhook / SCM Poll)
                                            ▼
┌────────────────────────────────────────────────────────┐
│              Management VPC (10.0.0.0/16)              │
│  ┌──────────────────────────────────────────────────┐  │
│  │ Public Subnet (10.0.1.0/24)                      │  │
│  │  • EC2 (t3.small + 30GB EBS)                     │  │
│  │  • Jenkins CI/CD + Cargo Clippy/Test             │  │
│  │  • SonarQube Static Analysis & Quality Gate      │  │
│  └────────────────────────┬─────────────────────────┘  │
└───────────────────────────┼────────────────────────────┘
                            │
                   [ VPC Peering + SSH ]
                            │
┌───────────────────────────▼────────────────────────────┐
│              Application VPC (10.1.0.0/16)             │
│  ┌──────────────────────────────────────────────────┐  │
│  │ Public Subnets (10.1.1.0/24, 10.1.2.0/24)        │  │
│  │  • Application Load Balancer (ALB)               │  │
│  │  • NAT Gateway + Internet Gateway (IGW)          │  │
│  │  • Bastion Host (Admin SSH Jump)                 │  │
│  └────────────────────────┬─────────────────────────┘  │
│                           │                            │
│  ┌────────────────────────▼─────────────────────────┐  │
│  │ Private Subnets (10.1.10.0/24, 10.1.11.0/24)     │  │
│  │  • App EC2 (Docker Compose + Rust Axum API)      │  │
│  │  • Amazon RDS (PostgreSQL 16)                    │  │
│  └────────────────────────┬─────────────────────────┘  │
└───────────────────────────┼────────────────────────────┘
                            │ (IAM Instance Profile)
                            ▼
                ┌───────────────────────┐
                │   Amazon S3 Bucket    │
                └───────────┬───────────┘
                            │ (s3:ObjectCreated:*.log)
                            ▼
                ┌───────────────────────┐
                │   AWS Lambda Parser   │──► POST /alerts (via ALB)
                └───────────────────────┘
```

---

## Tech Stack & AWS Concepts Demonstrated

* **Infrastructure as Code (IaC):** Terraform (modular VPCs, Subnets, Route Tables, Internet Gateway, NAT Gateway, VPC Peering, Security Groups, IAM Roles/Instance Profiles).
* **Networking & Security:** Multi-AZ Public/Private subnet isolation, SSH jump access via Bastion Host, least-privilege Security Group chaining (ALB -> App EC2 -> RDS).
* **CI/CD & DevSecOps:** Jenkins pipeline executing `cargo clippy -- -D warnings`, `cargo test`, **SonarQube** static analysis with enforced Quality Gates, and multi-stage Docker builds.
* **Application & Data Layer:** Rust (`Axum`, `Tokio`, `SQLx`) REST API backed by **Amazon RDS (PostgreSQL 16)** behind an **Application Load Balancer (ALB)**.
* **Event-Driven Observability:** **Amazon S3** log archiving triggering a Python **AWS Lambda** function to detect `ERROR`/`PANIC` events and post real-time alerts back to the API.

---

## API Endpoints

| Method | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/health` | ALB target health check verifying API and RDS PostgreSQL connectivity |
| `POST` | `/deployments` | Invoked by Jenkins to record build metadata, commit hashes, and image tags |
| `POST` | `/alerts` | Invoked by AWS Lambda when `ERROR` or `PANIC` patterns appear in S3 logs |
| `GET` | `/dashboard` | Returns a JSON summary of recent deployments, alerts, and database status |

---

## Quick Start

### 1. Run Locally with Docker Compose
```bash
docker compose -f deploy/docker-compose.local.yml up --build -d
curl http://localhost:8090/health
```

### 2. Provision AWS Infrastructure with Terraform
```bash
cd terraform
terraform init
terraform apply -var="my_ip=\$(curl -s ifconfig.me)" -var='db_password=<STRONG_PASSWORD>'
```

### 3. Tear Down Infrastructure
```bash
cd terraform
terraform destroy -var="my_ip=\$(curl -s ifconfig.me)" -var='db_password=<STRONG_PASSWORD>'
```
