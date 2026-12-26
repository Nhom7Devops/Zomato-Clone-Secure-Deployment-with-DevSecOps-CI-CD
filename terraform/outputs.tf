locals {
  ssh    = local.generate_key ? "ssh -i ${var.project_name}-key.pem" : "ssh"
  domain = var.domain != "" ? var.domain : "${replace(aws_eip.k8s.public_ip, ".", "-")}.sslip.io"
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
  description = "Địa chỉ trang quản trị khi đang mở SSH tunnel"
  value = {
    argocd       = "https://localhost:30443"
    grafana      = "http://localhost:30301"
    prometheus   = "http://localhost:30909"
    alertmanager = "http://localhost:30903"
  }
}

output "urls" {
  description = "Địa chỉ các dịch vụ mở ra ngoài"
  value = {
    jenkins   = "http://${aws_eip.this.public_ip}:8080"
    sonarqube = "http://${aws_eip.this.public_ip}:9000"
    app_prod  = "http://${aws_eip.k8s.public_ip}:30080"
    app_dev   = "http://${aws_eip.k8s.public_ip}:30081"
  }
}

output "https_urls" {
  description = "Địa chỉ HTTPS qua Caddy (chạy scripts/https.sh trên máy Kubernetes để bật)"
  value = {
    app_prod = "https://zomato.${local.domain}"
    app_dev  = "https://dev.${local.domain}"
  }
}
