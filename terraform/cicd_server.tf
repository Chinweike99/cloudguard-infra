resource "aws_instance" "cicd_server" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "t3.small"
  subnet_id              = aws_subnet.mgmt_public.id
  vpc_security_group_ids = [aws_security_group.cicd_sg.id]
  key_name               = var.key_name

  # Persistent 30GB EBS Volume (Free Tier allows up to 30GB EBS)
  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
  }

  user_data = <<-EOF
              #!/bin/bash
              # Add 4GB Swap file so Jenkins + SonarQube + Rust never hit OOM on t3.small
              fallocate -l 4G /swapfile
              chmod 600 /swapfile
              mkswap /swapfile
              swapon /swapfile
              echo '/swapfile none swap sw 0 0' >> /etc/fstab

              # Required kernel setting for SonarQube Elasticsearch
              sysctl -w vm.max_map_count=524288
              echo "vm.max_map_count=524288" >> /etc/sysctl.conf

              apt-get update -y
              apt-get install -y docker.io docker-compose-v2
              systemctl enable docker
              systemctl start docker
              usermod -aG docker ubuntu

              mkdir -p /home/ubuntu/cicd
              chown -R ubuntu:ubuntu /home/ubuntu/cicd
              EOF

  tags = { Name = "${var.project_name}-cicd-server" }
}

output "cicd_public_ip" {
  description = "Public IP of the Jenkins + SonarQube server"
  value       = aws_instance.cicd_server.public_ip
}
