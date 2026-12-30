# Private App EC2 Instance
resource "aws_instance" "app_server" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "t3.small"
  subnet_id              = aws_subnet.app_private_a.id
  vpc_security_group_ids = [aws_security_group.app_ec2_sg.id]
  key_name               = var.key_name

  # Auto-install Docker and Docker Compose on boot via NAT Gateway
  user_data = <<-EOF
              #!/bin/bash
              apt-get update -y
              apt-get install -y docker.io docker-compose-v2
              systemctl enable docker
              systemctl start docker
              usermod -aG docker ubuntu
              mkdir -p /home/ubuntu/cloudguard
              chown -R ubuntu:ubuntu /home/ubuntu/cloudguard
              EOF

  tags = { Name = "${var.project_name}-app-server" }
}

# Application Load Balancer (Public Subnets)
resource "aws_lb" "app_alb" {
  name               = "${var.project_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = [aws_subnet.app_public_a.id, aws_subnet.app_public_b.id]

  tags = { Name = "${var.project_name}-alb" }
}

# ALB Target Group (Checks GET /health on port 8080)
resource "aws_lb_target_group" "app_tg" {
  name     = "${var.project_name}-tg"
  port     = 8080
  protocol = "HTTP"
  vpc_id   = aws_vpc.app.id

  health_check {
    path                = "/health"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_target_group_attachment" "app_ec2_attach" {
  target_group_arn = aws_lb_target_group.app_tg.arn
  target_id        = aws_instance.app_server.id
  port             = 8080
}

resource "aws_lb_listener" "http_listener" {
  load_balancer_arn = aws_lb.app_alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app_tg.arn
  }
}

output "app_private_ip" {
  description = "Private IP of the App EC2 server"
  value       = aws_instance.app_server.private_ip
}

output "alb_dns_name" {
  description = "Public DNS URL of the Application Load Balancer"
  value       = aws_lb.app_alb.dns_name
}

