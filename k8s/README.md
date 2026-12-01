## Cấu trúc

| File | Mô tả |
|---|---|
| `namespace.yaml` | Tạo namespace riêng `zomato` |
| `deployment.yaml` | Triển khai 2 replicas, giới hạn CPU/RAM (`100m/128Mi` – `300m/256Mi`), `livenessProbe` & `readinessProbe` ở cổng `3000` |
| `service.yaml` | Service kiểu `NodePort` mở cổng `30080` |

## 1. Cài đặt k3s trên EC2 (chỉ làm 1 lần)

1. Tạo Swap 2GB phòng tràn RAM khi Jenkins chạy cùng lúc với k3s:
   ```bash
   sudo fallocate -l 2G /swapfile
   sudo chmod 600 /swapfile
   sudo mkswap /swapfile
   sudo swapon /swapfile
   echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
   ```
2. Cài k3s (tắt Traefik để tiết kiệm RAM):
   ```bash
   curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="--disable traefik" sh -
   ```
3. Cấp quyền `kubectl` cho user `ubuntu` và user `jenkins`:
   ```bash
   mkdir -p ~/.kube
   sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
   sudo chown -R ubuntu:ubuntu ~/.kube
   chmod 600 ~/.kube/config
   echo 'export KUBECONFIG="$HOME/.kube/config"' >> ~/.bashrc

   sudo mkdir -p /var/lib/jenkins/.kube
   sudo cp /etc/rancher/k3s/k3s.yaml /var/lib/jenkins/.kube/config
   sudo chown -R jenkins:jenkins /var/lib/jenkins/.kube
   sudo chmod 600 /var/lib/jenkins/.kube/config

   printf '[Service]\nEnvironment="KUBECONFIG=/var/lib/jenkins/.kube/config"\n' | sudo tee /etc/systemd/system/jenkins.service.d/kubeconfig.conf
   sudo systemctl daemon-reload
   sudo systemctl restart jenkins
   ```
4. Mở cổng TCP `30080` trong Security Group AWS (`terraform/variables.tf` hoặc AWS Console).

## 2. Triển khai & Kiểm tra

```bash
kubectl apply -f k8s/
kubectl get pods,svc -n zomato
```

Truy cập ứng dụng: `http://18.141.104.170:30080`
