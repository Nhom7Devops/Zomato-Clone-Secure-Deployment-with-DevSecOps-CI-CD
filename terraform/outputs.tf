locals {
  ssh       = local.generate_key ? "ssh -i ${var.project_name}-key.pem" : "ssh"
  domain    = var.domain != "" ? var.domain : "${replace(aws_eip.k8s.public_ip, ".", "-")}.sslip.io"
  ci_domain = var.domain != "" ? var.domain : "${replace(aws_eip.this.public_ip, ".", "-")}.sslip.io"
}

output "instance_ids" {
  description = "ID của 2 EC2 (dùng cho aws ec2 stop-instances / start-instances)"
  value       = [aws_instance.this.id, aws_instance.k8s.id]
}

output "public_ip" {
  description = "Public IP của máy CI (Elastic IP, cố định khi Stop/Start)"
  value       = aws_eip.this.public_ip
}

output "k8s_public_ip" {
  description = "Public IP của máy Kubernetes"
  value       = aws_eip.k8s.public_ip
}

output "ci_private_ip" {
  description = "IP nội bộ của máy CI, tham số cho scripts/argocd.sh"
  value       = aws_instance.this.private_ip
}

output "ssh_command" {
  description = "Lệnh SSH vào từng máy"
  value = {
    ci  = "${local.ssh} ubuntu@${aws_eip.this.public_ip}"
    k8s = "${local.ssh} ubuntu@${aws_eip.k8s.public_ip}"
  }
}

output "admin_tunnel_command" {
  description = "Các trang quản trị trong cụm không mở cổng: chạy lệnh này rồi mở admin_urls"
  value       = "${local.ssh} -N -L 30443:localhost:30443 -L 30301:localhost:30301 -L 30909:localhost:30909 -L 30903:localhost:30903 ubuntu@${aws_eip.k8s.public_ip}"
}

output "admin_urls" {
  description = "Địa chỉ trang quản trị cụm Kubernetes khi đang mở SSH tunnel"
  value = {
    argocd       = "https://localhost:30443"
    grafana      = "http://localhost:30301"
    prometheus   = "http://localhost:30909"
    alertmanager = "http://localhost:30903"
  }
}

output "ci_admin_tunnel_command" {
  description = "SonarQube (9000) và Jenkins nội bộ (8080) trên máy CI qua SSH tunnel"
  value       = "${local.ssh} -N -L 9000:localhost:9000 -L 8080:localhost:8080 ubuntu@${aws_eip.this.public_ip}"
}

output "ci_admin_urls" {
  description = "Địa chỉ quản trị máy CI khi đang mở SSH tunnel"
  value = {
    sonarqube     = "http://localhost:9000"
    jenkins_local = "http://localhost:8080"
  }
}

output "ci_https_url" {
  description = "Địa chỉ HTTPS của Jenkins qua Caddy (chạy scripts/https-ci.sh trên máy CI để bật)"
  value       = "https://ci.${local.ci_domain}"
}

output "urls" {
  description = "Địa chỉ các dịch vụ mở ra ngoài"
  value = {
    jenkins  = "https://ci.${local.ci_domain}"
    app_prod = "http://${aws_eip.k8s.public_ip}:30080"
    app_dev  = "http://${aws_eip.k8s.public_ip}:30081"
  }
}

output "https_urls" {
  description = "Địa chỉ HTTPS qua Caddy (chạy scripts/https.sh trên máy Kubernetes để bật)"
  value = {
    app_prod = "https://zomato.${local.domain}"
    app_dev  = "https://dev.${local.domain}"
  }
}

output "ssm_parameter_paths" {
  description = "Đường dẫn SSM Parameter Store (Standard Tier - miễn phí) để nạp SecureString JSON cho ESO"
  value       = local.ssm_parameter_paths
}
