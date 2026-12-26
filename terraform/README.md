# 🏗 Terraform – Hạ tầng AWS (TV1)

Tạo **2 EC2 Ubuntu 22.04** trong VPC mặc định, kèm Security Group, Elastic IP, Key pair và `user_data` tự cài công cụ.

| | Máy CI (`main.tf`) | Máy Kubernetes (`k8s.tf`) |
|---|---|---|
| Chạy gì | Jenkins, SonarQube, Docker, Trivy, Node Exporter | k3s, Argo CD, app dev/prod, Kyverno, Prometheus, Grafana, Loki |
| Cổng mở ra ngoài | `22`, `8080`, `9000` | `22`, `80`, `443`, `30080` (prod), `30081` (dev) |
| Chỉ mở nội bộ | `8080`, `9100` cho Prometheus của máy Kubernetes | – |
| Script cài đặt | `jenkins.sh`, `docker-sonar.sh`, `trivy.sh`, `install-monitoring.sh` | `k3s.sh`, `argocd.sh` |

Vì sao tách 2 máy: Jenkins và SonarQube rất tốn RAM khi build, tách ra thì build không làm app bị chậm hoặc bị tắt. Máy CI cũng không còn giữ kubeconfig của cụm.

Argo CD, Grafana, Prometheus, Alertmanager không mở cổng, xem bằng `terraform output -raw admin_tunnel_command`.

Cả hai ổ đĩa đều mã hóa và bắt buộc IMDSv2. Ngoài ra có `aws_budgets_budget.monthly` (tùy chọn) gửi email khi chi phí vượt ngưỡng.

## Yêu cầu

- Terraform ≥ 1.5, AWS CLI
- IAM user có quyền EC2 (và Budgets nếu dùng cảnh báo chi phí)

```bash
aws configure          # nhập Access Key, Secret Key, region ap-southeast-1
```

## Cách dùng

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # sửa ssh_cidr, budget_email...
terraform init
terraform fmt -check && terraform validate
terraform plan
terraform apply                                 # gõ yes
terraform output                                # in Public IP, lệnh SSH, URL các dịch vụ
```

Cài đặt mất khoảng **10–15 phút** sau khi `apply` xong. Kiểm tra:

```bash
ssh -i zomato-devsecops-key.pem ubuntu@<PUBLIC_IP>
sudo tail -f /var/log/user-data.log            # chờ dòng "user_data hoàn tất" (máy K8s: "kết thúc")
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```

> Trên Windows, nếu SSH báo *bad permissions* với file `.pem`:
> `icacls zomato-devsecops-key.pem /inheritance:r /grant:r "%USERNAME%:R"`

## Quản lý chi phí 💰

Chi phí gồm 2 EC2, 2 ổ gp3, 2 địa chỉ IPv4 công khai, nên khoảng **gấp đôi** bản 1 máy. Tính giá hiện hành bằng [AWS Pricing Calculator](https://calculator.aws/). Tài khoản gói Free không chạy được `t2.large`, dùng `m7i-flex.large` cho cả hai máy; credit sẽ hết nhanh gấp đôi nếu quên tắt.

| Khi nào | Lệnh |
|---|---|
| Cuối mỗi buổi làm việc | `aws ec2 stop-instances --instance-ids $(terraform output -json instance_ids \| jq -r '.[]')` |
| Bắt đầu buổi mới | `aws ec2 start-instances --instance-ids $(terraform output -json instance_ids \| jq -r '.[]')` (Elastic IP giữ nguyên địa chỉ) |
| Kết thúc đồ án | `terraform destroy` |

Đặt `budget_email` trong `terraform.tfvars` để nhận email khi chi phí tháng vượt 80% ngưỡng `budget_limit_usd`.

## Bảo mật

- **Không commit** `terraform.tfstate`, `*.tfvars`, `*.pem` (đã có trong `.gitignore`). State chứa private key khi dùng chế độ tự sinh key.
- `ssh_cidr` mặc định là `0.0.0.0/0` vì nhóm không có IP cố định. Nếu có, nên giới hạn, ví dụ `"1.2.3.4/32,5.6.7.8/32"`. Không chia sẻ file `.pem` qua kênh công khai.
- Chỉ 1 người (TV1) giữ state và chạy `apply`/`destroy`, tránh tạo trùng tài nguyên.
