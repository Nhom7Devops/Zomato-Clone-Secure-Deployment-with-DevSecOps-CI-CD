# 🎬 Kịch bản video demo – Zomato Clone DevSecOps CI/CD

> **Thời lượng mục tiêu:** 15–18 phút (sau khi cắt ghép)
> **Người tham gia:** 4 thành viên, mỗi người dẫn phần mình phụ trách (theo [phancongcongviec.md](../phancongcongviec.md))
> **Ý tưởng xuyên suốt:** quay **một thay đổi code thật**, từ lúc sửa code → Pull Request → merge → Jenkins tự chạy → quét bảo mật → build image → deploy Docker + Kubernetes → Discord báo kết quả → Grafana thấy tải tăng. Người xem thấy được trọn vòng đời của một lần thay đổi.

---

## 0. Chuẩn bị trước khi quay (làm trước 1 ngày và trước 1 giờ)

### 0.1. Hạ tầng
- [ ] Start EC2 (Elastic IP giữ nguyên IP). Kiểm tra đủ dịch vụ chạy:
  ```bash
  sudo systemctl status jenkins prometheus grafana-server node_exporter --no-pager | grep -E "●|Active"
  docker ps                         # sonarqube và zomato phải Up
  kubectl get pods -n zomato        # 2 pod Running
  ```
- [ ] **Chạy trước 1–2 build** để Jenkins có lịch sử (Stage View đẹp, Grafana dashboard Jenkins có số liệu) và **cache NVD của OWASP đã có sẵn**. Lần đầu OWASP mất 10–30 phút; không được để chuyện này xảy ra khi đang quay.
- [ ] Ghi lại build chạy trước mất bao lâu, để biết đoạn chờ cần cắt bao nhiêu.
- [ ] Prometheus `/targets`: cả 3 target **UP**.
- [ ] Grafana: chỉnh time range dashboard về *Last 30 minutes*, refresh *10s*.

### 0.2. Code để demo
- [ ] Trên máy local: `git checkout master && git pull`.
- [ ] Chọn **một thay đổi nhìn thấy được trên giao diện**. Đề xuất sửa dòng tiêu đề trong [src/components/Header/Header.jsx](../src/components/Header/Header.jsx):
  ```jsx
  // trước
  <h3>Discover the best food & drinks in Patna</h3>
  // sau
  <h3>Discover the best food & drinks in Ho Chi Minh City</h3>
  ```
  Chưa sửa vội: sẽ sửa trực tiếp khi quay (Cảnh 3).

### 0.3. Màn hình & tab trình duyệt (mở sẵn theo thứ tự)
| Tab | Địa chỉ |
|---|---|
| 1 | GitHub repo nhóm (trang Pull requests) |
| 2 | Jenkins `http://<IP>:8080/job/zomato/` |
| 3 | SonarQube `http://<IP>:9000/dashboard?id=zomato` |
| 4 | Docker Hub `hub.docker.com/r/iamduy06/zomato/tags` |
| 5 | App Docker `http://<IP>:3000` |
| 6 | App K8s `http://<IP>:30080` |
| 7 | Prometheus `http://<IP>:9090/targets` |
| 8 | Grafana `http://<IP>:3001` → folder *DevSecOps* |
| 9 | Discord (kênh nhận thông báo) |
| 10 | AWS Console → EC2 (region `ap-southeast-1`) |

- [ ] VS Code mở repo, **thu gọn thư mục `terraform/`** và **không bao giờ mở** `terraform.tfvars`, `terraform.tfstate`, `zomato-devsecops-key.pem` khi quay.
- [ ] Terminal: 1 tab local (thư mục repo), 1 tab SSH vào EC2. Tăng cỡ chữ terminal lên 18–20.
- [ ] Trình duyệt zoom 110–125%, ẩn bookmark bar, tắt thông báo hệ điều hành / Zalo / Messenger.

### 0.4. Che thông tin nhạy cảm
- Không quay trang *Credentials* của Jenkins ở chế độ xem giá trị, không quay token SonarQube, URL webhook Discord, NVD API key, mật khẩu Grafana.
- Nếu IP EC2 lộ trên màn hình thì chấp nhận được (đồ án), nhưng **sau khi nộp nhớ `terraform destroy`** hoặc đổi mật khẩu các dịch vụ.
- Lúc dựng video: làm mờ (blur) mọi chỗ lỡ lộ token.

### 0.5. Ghi hình
- OBS Studio, 1920×1080, 30fps, ghi định dạng `.mkv` (đổi sang `.mp4` sau) để không mất file nếu crash.
- Thu âm bằng tai nghe có mic, phòng yên tĩnh. Mỗi người có thể **thu lời thoại riêng** rồi lồng vào sau, dễ hơn nói trực tiếp khi thao tác.
- Quay **từng cảnh riêng**, mỗi cảnh một file. Hỏng cảnh nào quay lại cảnh đó.

---

## 1. Tổng quan các cảnh

| # | Cảnh | Người dẫn | Thời lượng |
|---|---|---|---|
| 1 | Mở đầu & kiến trúc | Cả nhóm / TV2 | 1:00 |
| 2 | Hạ tầng AWS bằng Terraform | TV1 | 2:00 |
| 3 | Quy trình Git: nhánh → PR → merge | TV2 | 1:30 |
| 4 | Jenkins pipeline tự chạy | TV2 | 2:00 |
| 5 | Quét bảo mật: SonarQube, OWASP, Trivy | TV3 | 3:00 |
| 6 | Docker image & Docker Hub | TV4 | 1:30 |
| 7 | Triển khai Docker + Kubernetes, kiểm tra app | TV4 | 2:00 |
| 8 | Thông báo Discord | TV2 | 0:30 |
| 9 | Giám sát Prometheus + Grafana | TV1 | 2:00 |
| 10 | *(Tùy chọn)* Pipeline thất bại → Discord báo lỗi | TV2 | 1:00 |
| 11 | Kết luận | Cả nhóm | 1:00 |

> **Thứ tự quay thực tế khác thứ tự dựng:** Cảnh 3 kích hoạt pipeline. Trong lúc pipeline chạy (vài phút), quay luôn Cảnh 4 (Stage View chạy dần) rồi Cảnh 9 (Grafana thấy CPU tăng). Cảnh 2, 5, 6 có thể quay riêng bất cứ lúc nào.

---

## 2. Kịch bản chi tiết

### 🎬 Cảnh 1 – Mở đầu & kiến trúc (0:00 – 1:00)

**Màn hình:** slide tiêu đề → slide sơ đồ kiến trúc (lấy sơ đồ trong [README.md](../README.md), vẽ lại bằng draw.io cho đẹp).

**Lời thoại:**
> Xin chào thầy/cô và các bạn. Nhóm em gồm 4 thành viên: [tên TV1], [tên TV2], [tên TV3], [tên TV4]. Đề tài của nhóm là **triển khai ứng dụng web Zomato Clone bằng quy trình DevSecOps CI/CD**.
>
> Ứng dụng là một trang web đặt món viết bằng React. Mục tiêu của nhóm không nằm ở ứng dụng mà ở **quy trình đưa code lên môi trường chạy thật một cách tự động và an toàn**.
>
> Về kiến trúc: toàn bộ hệ thống chạy trên một máy AWS EC2 được tạo bằng Terraform. Khi có code mới được merge vào nhánh master trên GitHub, webhook sẽ kích hoạt Jenkins. Jenkins lần lượt phân tích mã nguồn bằng SonarQube, quét thư viện bằng OWASP Dependency-Check và Trivy, build Docker image và đẩy lên Docker Hub, quét lỗ hổng image, rồi triển khai ra cả Docker container và cụm Kubernetes k3s. Kết quả được báo về Discord. Song song đó, Prometheus và Grafana giám sát tài nguyên máy chủ và Jenkins.
>
> Sau đây nhóm em sẽ demo toàn bộ luồng này bằng một thay đổi code thật.

**Ghi chú dựng:** khi nhắc tới từng công cụ, highlight khối tương ứng trên sơ đồ (animation trong PowerPoint/Canva).

---

### 🎬 Cảnh 2 – Hạ tầng AWS bằng Terraform (TV1, 1:00 – 3:00)

**Màn hình 1 – VS Code, thư mục `terraform/`**

| Thao tác | Lời thoại |
|---|---|
| Mở [terraform/main.tf](../terraform/main.tf), cuộn qua `aws_instance`, `aws_security_group` | > Phần hạ tầng em viết bằng Terraform, theo hướng Infrastructure as Code. File `main.tf` tạo máy EC2 Ubuntu 22.04 loại m7i-flex.large (2 vCPU, 8GB RAM), ổ 30GB mã hóa, bật IMDSv2. Ban đầu nhóm định dùng t2.large, nhưng tài khoản AWS gói Free không cho chạy loại này nên nhóm đổi sang m7i-flex.large có cấu hình tương đương, chỉ cần sửa một dòng trong `terraform.tfvars`. |
| Chỉ vào khối `dynamic "ingress"` rồi mở [variables.tf](../terraform/variables.tf) phần `app_ports` | > Security Group mở các cổng cần thiết: 8080 cho Jenkins, 9000 SonarQube, 3000 app, 30080 app trên Kubernetes, 9090 Prometheus, 3001 Grafana. |
| Chỉ vào `aws_key_pair`, `aws_eip`, `aws_budgets_budget` | > Terraform cũng tự sinh key SSH, gắn Elastic IP để IP không đổi khi tắt bật máy, và có sẵn khối AWS Budget gửi email cảnh báo khi chi phí vượt 80%. Khối này chỉ được tạo khi điền `budget_email` trong `terraform.tfvars`; lab demo này để trống nên chưa bật. |
| Mở [user_data.sh.tftpl](../terraform/user_data.sh.tftpl) | > Điểm quan trọng là `user_data`: khi máy khởi động lần đầu, nó tự clone repo và chạy các script cài Jenkins, Docker, SonarQube, Trivy, Prometheus và Grafana. Chỉ một lệnh `terraform apply` là có đủ môi trường. |

**Màn hình 2 – Terminal local**
```bash
cd terraform
terraform output urls
```
> Đây là kết quả sau khi apply, Terraform in ra địa chỉ của tất cả dịch vụ.

*(Không chạy `terraform apply` khi quay vì mất 5–10 phút và có thể thay máy đang chạy. Nếu muốn, chèn đoạn ghi màn hình `terraform plan` / ảnh chụp `apply` đã làm trước, tua nhanh x8.)*

**Màn hình 3 – AWS Console:** EC2 instance `zomato-devsecops-server` đang Running → tab Security → Security Group với danh sách cổng.
> Trên AWS Console có thể thấy máy và Security Group đúng như cấu hình trong code.

---

### 🎬 Cảnh 3 – Quy trình Git: nhánh → Pull Request → merge (TV2, 3:00 – 4:30)

**Màn hình 1 – Tab App Docker `http://<IP>:3000`**
> Đây là ứng dụng đang chạy. Các bạn để ý dòng tiêu đề: "Discover the best food & drinks in **Patna**". Bây giờ em sẽ sửa dòng này và xem thay đổi tự động lên môi trường thật như thế nào.

**Màn hình 2 – Terminal local + VS Code**
```bash
git checkout master && git pull
git checkout -b feature/demo-change-city
```
> Theo quy trình của nhóm, không ai commit thẳng vào master. Em tạo một nhánh mới.

Sửa [Header.jsx](../src/components/Header/Header.jsx): `Patna` → `Ho Chi Minh City`. Lưu file.

```bash
git add src/components/Header/Header.jsx
git commit -m "feat: doi thanh pho tren header"
git push -u origin feature/demo-change-city
```

**Màn hình 3 – GitHub**
- Bấm *Compare & pull request* → tiêu đề "Đổi thành phố trên header" → gán reviewer → *Create pull request*.
> Em mở Pull Request vào master. Nhánh master đã được bảo vệ bằng ruleset nên bắt buộc phải có người review.
- **Chuyển sang tài khoản TV khác** (hoặc cắt sang cảnh TV khác bấm): tab *Files changed* → *Review changes* → *Approve*.
> [Tên reviewer] xem thay đổi và approve.
- Bấm *Merge pull request* → *Confirm merge*.
> Ngay khi merge, GitHub gửi webhook tới Jenkins.

**Ghi chú:** nếu muốn khoe cấu hình webhook, mở *Settings → Webhooks* → webhook `http://<IP>:8080/github-webhook/` → tab *Recent Deliveries* thấy dấu tick xanh, response 200.

---

### 🎬 Cảnh 4 – Jenkins pipeline tự chạy (TV2, 4:30 – 6:30)

**Màn hình 1 – Jenkins job `zomato`**
> Không cần bấm Build Now, Jenkins đã tự bắt đầu một build mới. Dòng đầu tiên trong log ghi "Started by GitHub push".

Bấm vào build mới → *Console Output* → cuộn lên đầu, chỉ vào dòng *Started by GitHub push by ...*. Quay lại trang job, cho thấy **Stage View** đang chạy dần qua các stage.

**Màn hình 2 – VS Code, [Jenkinsfile](../Jenkinsfile)** (thu nhỏ để thấy toàn bộ `stages`)
> Pipeline được định nghĩa dưới dạng code trong Jenkinsfile, nằm ngay trong repo. Gồm các bước:
> - Checkout code từ Git.
> - SonarQube Analysis và Quality Gate: phân tích chất lượng và bảo mật mã nguồn.
> - Cài thư viện, sau đó quét bằng OWASP Dependency-Check và Trivy.
> - Build Docker image, gắn tag theo số build và tag `latest`, đẩy lên Docker Hub.
> - Trivy quét lỗ hổng trên image vừa build.
> - Triển khai ra container ở cổng 3000 và ra Kubernetes ở cổng 30080.
> - Cuối cùng, khối `post` lưu báo cáo quét và gửi thông báo Discord.
>
> Các thông tin nhạy cảm như token SonarQube, tài khoản Docker Hub hay webhook Discord đều lưu trong Jenkins Credentials, không nằm trong code.

**Màn hình 3 – Stage View hoàn tất** (sau khi cắt đoạn chờ)
> Build đã chạy xong, tất cả các stage đều xanh. Toàn bộ mất khoảng [x] phút.

**Ghi chú dựng:** đoạn chờ build tua nhanh x10–x20 kèm đồng hồ góc màn hình, hoặc cắt và chèn chữ "~ 6 phút sau".

---

### 🎬 Cảnh 5 – Quét bảo mật (TV3, 6:30 – 9:30)

**Màn hình 1 – SonarQube project `zomato`**
> Bước đầu tiên của phần "Sec" trong DevSecOps là SonarQube. Project đạt **Quality Gate Passed**: 0 lỗ hổng, Security Hotspots hạng A, Reliability hạng A, 0 bug.

Bấm *Quality Gates* trên thanh menu → mở Quality Gate của nhóm, chỉ vào các điều kiện.
> Nhóm tạo Quality Gate riêng, yêu cầu không có lỗi Blocker và Critical. Jenkins chờ SonarQube trả kết quả Quality Gate qua webhook. Nếu không đạt, pipeline dừng ngay tại stage Quality Gate, code lỗi không được build và triển khai.

Kể chuyện trước/sau:
> Lần quét đầu, SonarQube báo một bug mức Major: thuộc tính `color` bị khai báo lặp trong `Footer.scss`. Em đã sửa và Reliability tăng từ hạng C lên hạng A.

**Màn hình 2 – Jenkins → build vừa chạy → *Dependency-Check***
> OWASP Dependency-Check đối chiếu toàn bộ thư viện npm với cơ sở dữ liệu lỗ hổng NVD. Đây là bảng kết quả theo mức độ.

Bấm vào 1 lỗ hổng để thấy mã CVE, điểm CVSS, mô tả.

**Màn hình 3 – Jenkins → build → *Build Artifacts***
Mở `trivyfs.txt` rồi `trivy.txt`.
> Trivy quét hai lần: lần một quét mã nguồn và `package-lock.json`, lần hai quét Docker image vừa build. Chỉ lấy mức HIGH và CRITICAL. Báo cáo được lưu lại ở dạng text và JSON trong mỗi build.

**Màn hình 4 – [security-report.md](../security-report.md), mục 6 "So sánh trước / sau"** (mở bản preview trong VS Code hoặc slide)

> Đây là kết quả quan trọng nhất của phần bảo mật. Trước khi sửa:
> - Trivy quét mã nguồn ra 89 lỗi Critical và High.
> - Trivy quét image ra 42 lỗi, chủ yếu vì base image `node:16-alpine` dùng Alpine 3.18 đã hết hỗ trợ.
> - OWASP ra 46 lỗi Critical và High.
>
> Nhóm đã xử lý bằng cách chạy `npm audit fix` để nâng các thư viện lỗi như lodash, shell-quote, loader-utils, sha.js, và đổi base image sang `node:20-alpine` có cập nhật gói hệ điều hành. Kết quả: Trivy mã nguồn còn 9, **Trivy image còn 0**, OWASP còn 5.
>
> 5 lỗi còn lại chủ yếu nằm trong công cụ build `react-scripts`, không chạy ở môi trường production. Trong đó có `ejs` mà nhóm đánh giá là false positive. Hướng xử lý tiếp theo là thay `react-scripts` bằng công cụ build mới hơn.

**Ghi chú:** nên làm bảng trước/sau thành slide có biểu đồ cột để người xem dễ thấy mức giảm.

---

### 🎬 Cảnh 6 – Docker image & Docker Hub (TV4, 9:30 – 11:00)

**Màn hình 1 – VS Code, [Dockerfile](../Dockerfile)**
> Dockerfile được viết theo kiểu multi-stage. Stage `builder` cài thư viện và build React ra file tĩnh. Stage thứ hai chỉ chép thư mục `build` sang, nên image cuối không chứa mã nguồn và `node_modules`.
>
> Một số điểm bảo mật: chạy bằng user `node` thay vì root, gỡ npm và yarn khỏi image cuối vì không cần dùng khi chạy, chạy `apk upgrade` để vá gói hệ điều hành, và có `HEALTHCHECK` để Docker tự kiểm tra container còn sống.

**Màn hình 2 – Terminal SSH vào EC2**
```bash
docker images iamduy06/zomato
docker ps --filter name=zomato
```
> Image có hai tag: số build và `latest`. Container `zomato` đang chạy, trạng thái `healthy`.

**Màn hình 3 – Docker Hub, tab Tags**
> Trên Docker Hub có tag số [BUILD_NUMBER] vừa được Jenkins đẩy lên vài phút trước. Gắn tag theo số build giúp truy ngược image về đúng build, và có thể rollback về bản cũ khi cần.

---

### 🎬 Cảnh 7 – Triển khai Docker + Kubernetes (TV4, 11:00 – 13:00)

**Màn hình 1 – VS Code, [k8s/deployment.yaml](../k8s/deployment.yaml) và [k8s/service.yaml](../k8s/service.yaml)**
> Ngoài container đơn, nhóm triển khai thêm lên Kubernetes bằng k3s. Deployment chạy 2 replicas, giới hạn CPU và RAM cho mỗi pod, có `livenessProbe` và `readinessProbe` để Kubernetes biết khi nào pod sẵn sàng nhận request và khi nào cần khởi động lại. Service kiểu NodePort mở cổng 30080.

**Màn hình 2 – Terminal SSH**
```bash
kubectl get pods,svc -n zomato -o wide
kubectl rollout history deployment/zomato-deployment -n zomato
kubectl describe deployment zomato-deployment -n zomato | grep Image
```
> Có 2 pod đang Running. Image của deployment là tag số build mới nhất, Jenkins cập nhật bằng `kubectl set image` và chờ `rollout status` hoàn tất. Kiểu rolling update này giúp app không bị gián đoạn khi cập nhật.

**Demo tự phục hồi (self-healing):**
```bash
kubectl delete pod -n zomato $(kubectl get pod -n zomato -o jsonpath='{.items[0].metadata.name}')
kubectl get pods -n zomato -w
```
> Em thử xóa một pod. Kubernetes lập tức tạo pod mới để giữ đủ 2 replicas. *(Ctrl+C khi pod mới Running)*

**Màn hình 3 – Trình duyệt, 2 tab app**
Refresh `http://<IP>:3000` → rồi `http://<IP>:30080`.
> Quay lại ứng dụng. Dòng tiêu đề đã đổi thành "**Ho Chi Minh City**", cả trên bản Docker lẫn bản Kubernetes. Từ lúc merge Pull Request đến khi thay đổi lên môi trường thật, không ai phải đăng nhập máy chủ hay chạy lệnh tay nào.

**Ghi chú dựng:** đặt ảnh chụp "trước" (Patna, từ Cảnh 3) và "sau" cạnh nhau trong 3 giây.

---

### 🎬 Cảnh 8 – Thông báo Discord (TV2, 13:00 – 13:30)

**Màn hình – Discord, kênh của nhóm**
> Khi pipeline xong, Jenkins gửi tin nhắn vào kênh Discord của nhóm: "THANH CONG", tên job, số build và đường dẫn tới build. Cả nhóm biết kết quả ngay mà không cần mở Jenkins.

Bấm vào link trong tin nhắn → mở đúng trang build trên Jenkins.

---

### 🎬 Cảnh 9 – Giám sát Prometheus + Grafana (TV1, 13:30 – 15:30)

> **Quay cảnh này lúc pipeline ở Cảnh 4 đang chạy** để thấy biểu đồ tăng.

**Màn hình 1 – Prometheus `/targets`**
> Prometheus thu thập số liệu mỗi 15 giây từ 3 nguồn: chính nó, Node Exporter (thông số máy EC2) và Jenkins qua plugin Prometheus metrics. Cả 3 đều UP.

**Màn hình 2 – Prometheus *Graph***, gõ:
```promql
100 - avg(rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100
```
> Đây là truy vấn PromQL tính phần trăm CPU đang dùng.

**Màn hình 3 – Grafana → folder *DevSecOps* → Node Exporter Full**
> Grafana được cài sẵn datasource và dashboard bằng provisioning, không phải cấu hình tay. Trên dashboard Node Exporter Full, các bạn thấy CPU và RAM tăng vọt đúng lúc pipeline đang build Docker image và quét OWASP. Số liệu này giúp nhóm quyết định chọn máy 8GB RAM (m7i-flex.large) và thêm swap 2GB, vì Jenkins, SonarQube và k3s cùng chạy trên một máy rất tốn RAM.

Chỉ vào panel CPU Busy, RAM Used, Disk.

**Màn hình 4 – Grafana → dashboard Jenkins**
> Dashboard Jenkins cho thấy số build thành công, thất bại, thời gian build và số executor đang bận.

---

### 🎬 Cảnh 10 – *(Tùy chọn)* Pipeline thất bại (TV2, 1:00)

Làm cảnh này nếu còn thời lượng: nó cho thấy pipeline biết dừng khi có lỗi.

**Cách tạo lỗi an toàn:** trên một nhánh mới, cố ý làm hỏng cú pháp JSX (ví dụ xóa thẻ đóng `</h3>` trong `Header.jsx`) → PR → merge.

> Lần này em cố ý đẩy một đoạn code bị lỗi cú pháp. Stage Docker Build thất bại vì `npm run build` báo lỗi, các stage triển khai phía sau bị bỏ qua, nên **phiên bản đang chạy không bị ảnh hưởng**. Discord nhận tin "THAT BAI" kèm link tới log lỗi.

Cho thấy: Stage View có ô đỏ → app ở `:3000` vẫn chạy bản cũ → Discord tin THAT BAI.

**Sau khi quay:** revert ngay (`git revert` qua PR) để master xanh trở lại.

---

### 🎬 Cảnh 11 – Kết luận (cả nhóm, 1:00)

**Màn hình:** slide tổng kết (hoặc từng thành viên xuất hiện qua webcam, mỗi người 1 câu).

> **TV1:** Toàn bộ hạ tầng được tạo bằng code, dựng lại trong vài phút, có giám sát và cảnh báo chi phí.
>
> **TV2:** Mỗi thay đổi đi qua Pull Request, review, rồi pipeline tự động từ build tới deploy, có thông báo kết quả.
>
> **TV3:** Bảo mật được đưa vào ngay trong pipeline. Nhờ quét liên tục, nhóm giảm lỗi Critical và High của image từ 42 xuống 0 và của thư viện từ 89 xuống 9.
>
> **TV4:** Ứng dụng được đóng gói thành image an toàn, chạy trên Kubernetes với 2 bản sao, tự phục hồi khi pod lỗi.
>
> **Hướng phát triển:** thay `react-scripts` để xử lý các lỗ hổng còn lại, dùng Helm hoặc ArgoCD cho phần Kubernetes, tách Jenkins và cụm Kubernetes ra các máy riêng, thêm môi trường staging trước production.
>
> Cảm ơn thầy/cô và các bạn đã theo dõi.

---

## 3. Sau khi quay

- [ ] Revert các thay đổi demo nếu không muốn giữ (đổi lại `Patna` hoặc giữ luôn cũng được).
- [ ] **Stop EC2** (hoặc `terraform destroy` nếu đã nộp xong).
- [ ] Dựng video: cắt đoạn chờ, thêm phụ đề tên người nói và tên cảnh ở góc dưới, nhạc nền nhỏ ở cảnh 1 và 11.
- [ ] Xem lại toàn bộ video một lượt **chỉ để tìm token/mật khẩu bị lộ**.
- [ ] Xuất MP4 1080p, đặt tên `Nhom_xx_Zomato_DevSecOps_Demo.mp4`.

## 4. Phương án dự phòng

| Sự cố khi quay | Xử lý |
|---|---|
| Webhook không kích hoạt build | Bấm *Build Now* trên Jenkins, quay tiếp; trong lời thoại nói "bình thường webhook sẽ tự chạy". Kiểm tra lại *Recent Deliveries* trên GitHub sau. |
| OWASP chạy quá lâu / lỗi NVD | Dùng build đã chạy trước đó để quay Cảnh 5. |
| Quality Gate treo | Kiểm tra webhook SonarQube `http://<IP>:8080/sonarqube-webhook/`; tạm quay bằng build cũ. |
| Stage Kubernetes lỗi | `kubectl get nodes`; nếu k3s chết: `sudo systemctl restart k3s`. Xem [k8s/README.md](../k8s/README.md). |
| Grafana "No data" | Đổi time range *Last 15 minutes*, chọn đúng datasource Prometheus. |
| Máy EC2 hết RAM, Jenkins chậm | `free -h`; tạm `docker stop` các container không cần, hoặc quay phần monitoring riêng. |
| App không thấy thay đổi | Trình duyệt cache: Ctrl+Shift+R hoặc mở tab ẩn danh. |
