variable "aws_region" {
  description = "AWS region tạo hạ tầng (Singapore gần Việt Nam nhất)"
  type        = string
  default     = "ap-southeast-1"
}

variable "project_name" {
  description = "Tiền tố đặt tên cho tài nguyên"
  type        = string
  default     = "zomato-devsecops"
}

variable "instance_type" {
  description = "Loại EC2 cho máy CI (Jenkins + SonarQube + Docker cần >= 8GB RAM)"
  type        = string
  default     = "t2.large"
}

variable "root_volume_size" {
  description = "Dung lượng ổ root (GB)"
  type        = number
  default     = 30
}

variable "ssh_cidr" {
  # Nhóm không có IP cố định nên mặc định mở; đăng nhập chỉ bằng SSH key
  description = "IP được phép SSH, nhiều IP cách nhau bằng dấu phẩy. Vd 1.2.3.4/32,5.6.7.8/32"
  type        = string
  default     = "0.0.0.0/0"
}

variable "allowed_cidr" {
  description = "Dải IP được phép truy cập các cổng web (Jenkins, SonarQube, App, Grafana...)"
  type        = string
  default     = "0.0.0.0/0"
}

variable "app_ports" {
  # Jenkins đi qua Caddy HTTPS (80/443). SonarQube (9000) xem qua SSH tunnel.
  # Node Exporter (9100) và Jenkins metrics (8080) chỉ mở nội bộ cho máy K8s.
  description = "Các cổng TCP của máy CI mở ra ngoài (ngoài cổng 22)"
  type        = map(number)
  default = {
    http  = 80  # Caddy: Let's Encrypt xác thực + chuyển hướng sang HTTPS
    https = 443 # Caddy: HTTPS cho Jenkins
  }
}

variable "k8s_instance_type" {
  description = "Loại EC2 cho máy Kubernetes (cần >= 8GB RAM; m7i-flex.large dùng được với tài khoản AWS gói Free)"
  type        = string
  default     = "m7i-flex.large"
}

variable "k8s_app_ports" {
  # Argo CD (30443), Grafana (30301), Prometheus (30909), Alertmanager (30903) xem qua SSH tunnel
  description = "Các cổng TCP của máy Kubernetes mở ra ngoài (ngoài cổng 22)"
  type        = map(number)
  default = {
    http     = 80 # Caddy: Let's Encrypt xác thực + chuyển hướng sang HTTPS
    https    = 443
    app_prod = 30080
    app_dev  = 30081
  }
}

variable "public_key_path" {
  description = "Đường dẫn public key SSH có sẵn. Để trống => Terraform tự sinh key và lưu file .pem trong thư mục terraform/"
  type        = string
  default     = ""
}

variable "repo_url" {
  description = "Repo GitHub của nhóm (user_data sẽ clone về để chạy scripts/)"
  type        = string
  default     = "https://github.com/Nhom7Devops/Zomato-Clone-Secure-Deployment-with-DevSecOps-CI-CD.git"
}

variable "repo_branch" {
  description = "Nhánh dùng để lấy các script cài đặt"
  type        = string
  default     = "master"
}

variable "install_tools" {
  description = "true => user_data tự cài công cụ trên cả 2 máy"
  type        = bool
  default     = true
}

variable "budget_email" {
  description = "Email nhận cảnh báo chi phí AWS Budgets. Để trống => không tạo budget"
  type        = string
  default     = ""
}

variable "budget_limit_usd" {
  description = "Ngưỡng chi phí hàng tháng (USD) để gửi cảnh báo"
  type        = number
  default     = 20
}

variable "domain" {
  description = "Tên miền gốc cho HTTPS (vd zomato.example.com). Để trống => <ip>.sslip.io miễn phí"
  type        = string
  default     = ""
}
