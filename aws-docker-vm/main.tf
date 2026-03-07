terraform {
  required_version = ">= 1.3.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# ─── Data Sources ─────────────────────────────────────────────────────────────

data "aws_vpc" "default" {
  default = true
}

# ─── Security Group ───────────────────────────────────────────────────────────

resource "aws_security_group" "docker_vm_sg" {
  name        = "docker-vm-sg"
  description = "Allow SSH and HTTPS only from home IP"
  vpc_id      = data.aws_vpc.default.id

  # SSH — home IP only
  ingress {
    description = "SSH from home"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.home_ip]
  }

  # HTTPS (port 443) for Docker container — home IP only
  ingress {
    description = "HTTPS from home for Docker container"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.home_ip]
  }

  # All outbound allowed (for package installs, pulling Docker images, etc.)
  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "docker-vm-sg"
  }
}

# ─── IAM Role (SSM access + minimal permissions) ──────────────────────────────

resource "aws_iam_role" "docker_vm_role" {
  name = "docker-vm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = { Name = "docker-vm-role" }
}

resource "aws_iam_role_policy_attachment" "ssm_policy" {
  role       = aws_iam_role.docker_vm_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "docker_vm_profile" {
  name = "docker-vm-profile"
  role = aws_iam_role.docker_vm_role.name
}

# ─── EC2 Instance ─────────────────────────────────────────────────────────────

resource "aws_instance" "docker_vm" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  key_name                    = var.key_pair_name
  vpc_security_group_ids      = [aws_security_group.docker_vm_sg.id]
  iam_instance_profile        = aws_iam_instance_profile.docker_vm_profile.name
  associate_public_ip_address = true

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.volume_size_gb
    delete_on_termination = true
    encrypted             = true
  }

  user_data = templatefile("${path.module}/user_data.sh", {
    users = var.users
  })

  metadata_options {
    http_tokens   = "required" # IMDSv2 only (security best practice)
    http_endpoint = "enabled"
  }

  tags = {
    Name = "docker-vm"
  }
}

# ─── Elastic IP (stable public IP across reboots) ─────────────────────────────

resource "aws_eip" "docker_vm_eip" {
  instance = aws_instance.docker_vm.id
  domain   = "vpc"

  tags = { Name = "docker-vm-eip" }
}
