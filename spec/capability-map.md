# Capability Map: Hệ thống phát hiện SMS lừa đảo tiếng Việt

> Nguồn: `docs/intent/fraud-sms-detection.md` (xác nhận 2026-12-21). Spec chi tiết: `spec/SPEC.md`.
> Module id cố định, không đổi tên trong suốt dự án. Plan, task và commit tham chiếu theo id.

| Module id | Trách nhiệm | Phụ thuộc |
|---|---|---|
| `data` | Nạp và kiểm tra dữ liệu, chuẩn hóa văn bản, chia validation, EDA, DVC pipeline cho dữ liệu | — |
| `modeling` | Baseline TF-IDF + LR/LightGBM, fine-tune PhoBERT, chọn ngưỡng, đánh giá, phân tích lỗi, MLflow, xuất artifact model | `data` |
| `serving` | Thư viện suy luận + giải thích, FastAPI (`/predict`, `/health`, `/metrics`), trang demo | `modeling` (định dạng artifact) |
| `platform` | Docker, Docker Compose, CI/CD GitHub Actions, VPS, HTTPS + tên miền, MLflow server, DVC remote | `serving` |
| `monitoring` | Log dự đoán, metric Prometheus, dashboard Grafana, mô phỏng drift | `serving`, `platform` |

Thứ tự build: `data` → `modeling` (baseline) → `serving` → `platform` → `monitoring` → `modeling` (PhoBERT, lặp lại)

Lý do: theo intent, **hệ thống/pipeline là mũi nhọn**. Vì vậy ta đi đầu-cuối với baseline trước (có link demo sớm), rồi mới thay model bằng PhoBERT qua cùng một interface artifact.

Hợp đồng giữa các module (chi tiết trong `spec/SPEC.md` §Interfaces):
- `data` → `modeling`: các file Parquet `data/processed/{train,val,test}.parquet` theo schema cố định.
- `modeling` → `serving`: thư mục `models/production/` gồm `model_card.json` + artifact. `serving` chỉ đọc qua interface `Predictor`.
- `serving` → `monitoring`: metric Prometheus tại `/metrics` + log dự đoán dạng JSON Lines.
