# ---------------------------------------------------------------------------
# EC2 thứ hai: k3s + Argo CD + ứng dụng + giám sát.
# Tách khỏi máy CI (main.tf) để Jenkins/SonarQube không tranh RAM với cụm,
# và để máy CI không giữ quyền truy cập Kubernetes.
# ---------------------------------------------------------------------------
resource "aws_security_group" "k8s" {
  name        = "${var.project_name}-k8s-sg"
  description = "k3s node: app dev/prod and HTTPS. Admin UIs only via SSH tunnel"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [for c in split(",", var.ssh_cidr) : trimspace(c)]
  }

  dynamic "ingress" {
    for_each = var.k8s_app_ports
    content {
      description = ingress.key
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = [var.allowed_cidr]
    }
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-k8s-sg"
  }
}

resource "aws_instance" "k8s" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.k8s_instance_type
  key_name               = aws_key_pair.this.key_name
  vpc_security_group_ids = [aws_security_group.k8s.id]

  user_data = var.install_tools ? replace(templatefile("${path.module}/user_data_k8s.sh.tftpl", {
    repo_url      = var.repo_url
    repo_branch   = var.repo_branch
    ci_private_ip = aws_instance.this.private_ip
  }), "\r\n", "\n") : null

  root_block_device {
    volume_size           = var.root_volume_size
    volume_type           = "gp3"
    delete_on_termination = true
    encrypted             = true
  }

  metadata_options {
    http_tokens = "required" # IMDSv2
  }

  tags = {
    Name = "${var.project_name}-k8s"
  }

  # user_data chỉ chạy 1 lần lúc tạo máy: sửa script không được làm mất cụm đang chạy.
  # Muốn dựng lại cụm: terraform apply -replace=aws_instance.k8s
  lifecycle {
    ignore_changes = [ami, user_data]
  }
}

resource "aws_eip" "k8s" {
  instance = aws_instance.k8s.id
  domain   = "vpc"

  tags = {
    Name = "${var.project_name}-k8s-eip"
  }
}
