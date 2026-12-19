output "instance_id" {
  description = "ID của EC2 (dùng cho aws ec2 stop-instances / start-instances)"
  value       = aws_instance.this.id
}

output "public_ip" {
  description = "Public IP của EC2 (Elastic IP, cố định khi Stop/Start)"
  value       = aws_eip.this.public_ip
}

output "ssh_command" {
  description = "Lệnh SSH vào máy"
  value       = local.generate_key ? "ssh -i ${var.project_name}-key.pem ubuntu@${aws_eip.this.public_ip}" : "ssh ubuntu@${aws_eip.this.public_ip}"
}

output "urls" {
  description = "Địa chỉ các dịch vụ"
  value = {
    jenkins       = "http://${aws_eip.this.public_ip}:8080"
    sonarqube     = "http://${aws_eip.this.public_ip}:9000"
    app           = "http://${aws_eip.this.public_ip}:3000"
    prometheus    = "http://${aws_eip.this.public_ip}:9090"
    grafana       = "http://${aws_eip.this.public_ip}:3001"
    node_exporter = "http://${aws_eip.this.public_ip}:9100/metrics"
    k8s_app       = "http://${aws_eip.this.public_ip}:30080"
  }
}

locals {
  domain = var.domain != "" ? var.domain : "${replace(aws_eip.this.public_ip, ".", "-")}.sslip.io"
}

output "https_urls" {
  description = "Địa chỉ HTTPS của 2 bản web Zomato qua Caddy (chạy scripts/https.sh trên EC2 để bật)"
  value = {
    app     = "https://zomato.${local.domain}"
    k8s_app = "https://k8s.${local.domain}"
  }
}
