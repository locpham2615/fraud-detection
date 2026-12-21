# Intent: Hệ thống phát hiện SMS lừa đảo tiếng Việt

> Statement of intent đã được xác nhận ngày 2026-12-21. Đây là mốc tham chiếu cho spec, kế hoạch và mọi quyết định phạm vi về sau.

## Bối cảnh dữ liệu

- `dataset/full_dataset.csv`: 2.991 tin SMS tiếng Việt (có dấu và không dấu), cột `message_id, date, message, label`.
- `dataset/train.csv` (2.394 tin) và `dataset/test.csv` (597 tin) đã được chia sẵn, tỉ lệ nhãn tương đồng.
- Nhãn nhị phân: `0` = hợp lệ (~73%), `1` = lừa đảo (~27%).
- Đã ẩn danh hóa bằng các token `[NUMBER]`, `[DATE]`, `[TIME]`, `[MONEY]`.

## Statement of intent

| | |
|---|---|
| **Kết quả** | Hệ thống phân loại SMS lừa đảo tiếng Việt, đi đủ vòng đời ML: EDA → tiền xử lý → đặc trưng → train → đánh giá → lặp lại → deploy. Repo tái lập được toàn bộ bằng vài lệnh. |
| **Người xem** | Nhà tuyển dụng ở cả hai hướng ML Engineer và NLP/Data Scientist. **Phần hệ thống/pipeline là mũi nhọn**, phần mô hình làm đủ chuẩn. |
| **Mục đích** | Dự án portfolio để luyện kỹ năng làm ML chuẩn production và gây ấn tượng khi ứng tuyển. |
| **Thành công (model)** | Trên `test.csv`: **recall lớp lừa đảo ≥ 0,95** và **F1 ≥ 0,93**. So sánh ít nhất baseline TF-IDF + LR/LightGBM với PhoBERT, có phân tích lỗi. Ưu tiên recall hơn precision. |
| **Thành công (demo)** | Link công khai: người xem dán một tin nhắn và nhận lại **xác suất lừa đảo cùng lý do** (làm nổi bật từ hoặc link đáng ngờ) trong **dưới 1 giây**. |
| **Thành công (repo)** | CI xanh trên GitHub Actions, MLflow theo dõi thí nghiệm, DVC quản lý phiên bản dữ liệu và model, Docker, README có sơ đồ kiến trúc, có monitoring (log dự đoán và dashboard). |
| **Ràng buộc** | 6 tuần, làm một mình. Train trên GPU 4GB ở máy, Kaggle hoặc Colab. Deploy bằng credit GitHub Student (DigitalOcean hoặc Azure) và tên miền miễn phí. Không tự bỏ tiền. |
| **Ngoài phạm vi** | Người dùng thật và lưu lượng thật. Thu thập thêm dữ liệu mới. App mobile hoặc extension. Kubernetes hoặc autoscaling. Phát hiện drift trên dữ liệu thật (chỉ mô phỏng). Cố đẩy điểm SOTA. |

## Ghi chú hạ tầng (cần kiểm tra lại vì ưu đãi có thể thay đổi)

- GitHub Student Developer Pack: DigitalOcean (~200 USD credit, 1 năm), Azure for Students (~100 USD), tên miền miễn phí 1 năm, gói sinh viên của Datadog, New Relic, Sentry.
- Google AI Pro: không kèm credit Google Cloud.
- Hướng đề xuất: VPS DigitalOcean chạy API + MLflow + Prometheus/Grafana bằng Docker Compose.

## Bước tiếp theo

1. Viết spec (`spec-driven-development`).
2. Chia việc theo 6 tuần (`planning-and-task-breakdown`).
