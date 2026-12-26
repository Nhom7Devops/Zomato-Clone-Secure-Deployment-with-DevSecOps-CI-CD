# Terraform - Hạ tầng AWS

Tạo 2 EC2 Ubuntu 22.04 trong VPC mặc định, kèm Security Group, Elastic IP, Key pair và `user_data` tự cài công cụ.

| | Máy CI (`main.tf`) | Máy Kubernetes (`k8s.tf`) |
|---|---|---|
| Chạy gì | Jenkins (HTTPS Caddy), SonarQube, Docker, Trivy, Cosign, Node Exporter | k3s, Argo CD, app dev/prod, Kyverno, Falco, ESO, Prometheus, Grafana, Loki, Tempo |
| Cổng mở ra ngoài | `22`, `80`, `443` (Jenkins HTTPS) | `22`, `80`, `443`, `30080` (prod), `30081` (dev) |
| Chỉ mở nội bộ | `8080`, `9100` cho Prometheus của máy Kubernetes (`9000` qua SSH tunnel) | - |
| Script cài đặt | `jenkins.sh`, `docker-sonar.sh`, `trivy.sh`, `cosign.sh`, `install-monitoring.sh`, `https-ci.sh`, `jenkins-casc.sh` | `k3s.sh`, `argocd.sh`, `https.sh` |

Vì sao tách 2 máy: Jenkins và SonarQube tốn RAM khi build, tách riêng giúp app không bị chậm hoặc thiếu bộ nhớ, đồng thời máy CI không giữ kubeconfig của cụm.

Argo CD, Grafana, Prometheus, Alertmanager (máy K8s) và SonarQube (máy CI) đều không mở cổng ra Internet, xem qua `terraform output -raw admin_tunnel_command` và `terraform output -raw ci_admin_tunnel_command`.

Cả hai ổ đĩa đều mã hóa và bắt buộc IMDSv2. Biến `budget_email` (tùy chọn) tạo `aws_budgets_budget.monthly` gửi email khi chi phí vượt ngưỡng.

## Yêu cầu

- Terraform ≥ 1.5, AWS CLI
- IAM user có quyền EC2 (và Budgets nếu dùng cảnh báo chi phí)

```bash
aws configure          # nhập Access Key, Secret Key, region ap-southeast-1
```

## Remote State (S3 mã hóa SSE-S3 AES256 và DynamoDB lock)

Khởi tạo hạ tầng lưu state một lần ở `terraform/bootstrap/`:

```bash
cd terraform/bootstrap
terraform init && terraform apply
terraform output
```

Quay lại `terraform/`, chép `backend.hcl.example` sang `backend.hcl`, điền `state_bucket_name` và `lock_table_name` rồi chạy init:

```bash
cd ..
cp backend.hcl.example backend.hcl   # sửa tên bucket/table (không commit file này)
terraform init -backend-config=backend.hcl
# Nếu đang có state local cũ, thêm -migrate-state
```

## Cách dùng

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # sửa ssh_cidr, budget_email...
terraform init -backend-config=backend.hcl     # hoặc terraform init -backend=false khi chỉ validate
terraform fmt -check -recursive && terraform validate
terraform plan
terraform apply                                 # gõ yes
terraform output                                # in Public IP, lệnh SSH, SSH tunnel, URL các dịch vụ
```

Cài đặt mất khoảng 10-15 phút sau khi `apply` xong. Kiểm tra:

```bash
ssh -i zomato-devsecops-key.pem ubuntu@<PUBLIC_IP>
sudo tail -f /var/log/user-data.log            # chờ dòng "user_data hoàn tất" (máy K8s: "kết thúc")
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```

> Trên Windows, nếu SSH báo *bad permissions* với file `.pem`:
> `icacls zomato-devsecops-key.pem /inheritance:r /grant:r "%USERNAME%:R"`

## Quản lý chi phí

Chi phí gồm 2 EC2, 2 ổ gp3, 2 địa chỉ IPv4 công khai nên khoảng gấp đôi bản 1 máy. Tính giá hiện hành bằng [AWS Pricing Calculator](https://calculator.aws/). Tài khoản gói Free không chạy được `t2.large`, nên dùng `m7i-flex.large` cho cả hai máy; credit sẽ hết nhanh nếu quên tắt.

| Khi nào | Lệnh |
|---|---|
| Cuối mỗi buổi làm việc | `aws ec2 stop-instances --instance-ids $(terraform output -json instance_ids \| jq -r '.[]')` |
| Bắt đầu buổi mới | `aws ec2 start-instances --instance-ids $(terraform output -json instance_ids \| jq -r '.[]')` (Elastic IP giữ nguyên địa chỉ) |
| Kết thúc đồ án | `terraform destroy` |

Đặt `budget_email` trong `terraform.tfvars` để nhận email khi chi phí tháng vượt 80% ngưỡng `budget_limit_usd`.

## Nạp secret vào AWS SSM Parameter Store (Standard Tier)

External Secrets Operator (ESO) đọc 3 tham số `SecureString` JSON bằng EC2 Instance Profile (không lưu AWS access key tĩnh):

```bash
aws ssm put-parameter --name /zomato-devsecops/platform --type SecureString --tier Standard \
  --value '{"grafana_admin_password":"<MAT_KHAU>","discord_webhook_url":"<WEBHOOK_URL>"}' --overwrite

aws ssm put-parameter --name /zomato-devsecops/dev-app --type SecureString --tier Standard \
  --value '{"postgres_db":"zomato","postgres_user":"zomato","postgres_password":"<DB_PASS_DEV>","database_url":"postgres://zomato:<DB_PASS_DEV>@zomato-db:5432/zomato","jwt_secret":"<JWT_DEV>"}' --overwrite

aws ssm put-parameter --name /zomato-devsecops/prod-app --type SecureString --tier Standard \
  --value '{"postgres_db":"zomato","postgres_user":"zomato","postgres_password":"<DB_PASS_PROD>","database_url":"postgres://zomato:<DB_PASS_PROD>@zomato-db:5432/zomato","jwt_secret":"<JWT_PROD>"}' --overwrite
```

## Bảo mật

- Không commit `terraform.tfstate`, `*.tfvars`, `backend.hcl`, `*.pem` (đã có trong `.gitignore`). S3 mã hóa state bằng SSE-S3 (`AES256`) và DynamoDB khóa state với mã hóa mặc định AWS-owned key.
- `ssh_cidr` mặc định là `0.0.0.0/0` vì nhóm chưa có IP cố định. Nếu có, nên giới hạn dạng `"1.2.3.4/32,5.6.7.8/32"`. Không chia sẻ file `.pem` qua kênh công khai.
