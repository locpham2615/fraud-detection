# Spec: Hệ thống phát hiện SMS lừa đảo tiếng Việt — V1

Status: approved (2026-12-21)
Nguồn: `docs/intent/fraud-sms-detection.md` · Capability map: `spec/capability-map.md`

---

## 1. Objective

Xây hệ thống phân loại SMS tiếng Việt (có dấu và không dấu) thành **hợp lệ (0)** hoặc **lừa đảo (1)**, đi đủ vòng đời ML: EDA → tiền xử lý → đặc trưng → train → đánh giá → lặp lại → deploy → monitoring.

- **Người xem:** nhà tuyển dụng ML Engineer và NLP/Data Scientist. Phần hệ thống/pipeline là điểm nhấn. Phần mô hình cần làm đủ chuẩn, không cần đua SOTA.
- **Mục đích:** dự án portfolio để luyện kỹ năng làm ML theo chuẩn production.

### User stories

1. **Người xem demo:** dán một tin SMS vào trang web công khai và nhận lại xác suất lừa đảo, nhãn, và lý do (từ hoặc link đáng ngờ được tô sáng) trong dưới 1 giây.
2. **Nhà tuyển dụng đọc repo:** clone repo, chạy vài lệnh là tái lập được dữ liệu, model và số liệu đánh giá. Đọc README là hiểu kiến trúc.
3. **Chính tôi (người vận hành):** xem các lần chạy thí nghiệm trên MLflow, xem lượng request, độ trễ và phân phối điểm trên Grafana, chạy được kịch bản mô phỏng drift.

### Dữ liệu (đã kiểm tra 2026-12-21)

| File | Số tin | Cột |
|---|---|---|
| `dataset/full_dataset.csv` | 2.991 | `message_id, date, message, label` |
| `dataset/train.csv` | 2.394 | `message, label` (có BOM UTF-8, có tin nhiều dòng) |
| `dataset/test.csv` | 597 | `message, label` |

- Tỉ lệ nhãn: 0 ≈ 73% (2.193), 1 ≈ 27% (798). Độ dài trung bình ~40 từ, p95 ~77 từ, tối đa 180 từ. Khoảng một nửa số tin có URL hoặc tên miền.
- Dữ liệu đã ẩn danh bằng các token `[NUMBER]`, `[DATE]`, `[TIME]`, `[MONEY]`.
- **Trùng lặp** (đo sau khi chuẩn hóa NFC, lowercase, gộp khoảng trắng): train có 2.394 tin nhưng chỉ 2.061 tin không trùng. Test có 597 tin, 565 tin không trùng, trong đó **28 tin trùng với train**. Có **1 văn bản trong test mang cả hai nhãn**.
- **Quyết định (2026-12-21): lọc bỏ trùng.** Quy tắc khử trùng trong bước `prepare`:
  1. Train: giữ một bản cho mỗi văn bản đã chuẩn hóa. Văn bản có nhãn mâu thuẫn thì bỏ cả nhóm và ghi vào báo cáo.
  2. Test: khử trùng nội bộ theo cùng quy tắc, sau đó **bỏ mọi tin đã xuất hiện trong train**. Dự kiến còn khoảng 537 tin, khoảng 113 tin lừa đảo.
  3. Thư mục `dataset/` giữ nguyên. Khử trùng là một bước có tham số trong pipeline, và số liệu trước/sau được ghi vào `reports/data_quality.md`.
  4. **Chỉ số chính = chỉ số trên test đã khử trùng.** Chỉ số trên test gốc chỉ để tham khảo.
- Hệ quả: test chỉ còn khoảng 113 tin lừa đảo, nên recall ≥ 0,95 đồng nghĩa với **tối đa 5 tin lừa đảo bị bỏ sót**. Vì mẫu nhỏ, spec yêu cầu báo cáo kèm khoảng tin cậy bootstrap 95%.

---

## 2. Assumptions (chưa được xác nhận, sửa ngay nếu sai)

1. **Giữ nguyên split chính thức** `train.csv`/`test.csv` (sau khi khử trùng như trên). Validation tách 15% từ train đã khử trùng (stratified, seed 42). **Test chỉ dùng để báo cáo cuối**, không dùng để chọn model hay chọn ngưỡng.
2. **Ngưỡng phân loại** chọn trên validation để recall lớp lừa đảo ≥ 0,95. Không dùng mặc định 0,5.
3. **Python 3.11 + uv** để quản lý môi trường (máy đã có uv). Python 3.13 trên máy chỉ dùng để chạy uv, vì PyTorch/ONNX/underthesea ổn định hơn trên 3.11.
4. **PhoBERT-base** (`vinai/phobert-base-v2`), `max_len=128`, tách từ bằng **underthesea** (thuần Python, không cần Java như VnCoreNLP). Fine-tune trên GPU 4GB với fp16 và batch nhỏ, hoặc trên Kaggle/Colab.
5. **Serving chạy CPU** trên droplet DigitalOcean 2 vCPU / 4GB RAM (khoảng 24 USD/tháng, trừ vào credit). PhoBERT được xuất sang **ONNX Runtime** (lượng tử hóa int8 nếu cần) để đạt độ trễ.
6. **Model nào được deploy** sẽ do số liệu quyết định: chọn model nhỏ nhất đạt cả ngưỡng chất lượng lẫn ngưỡng độ trễ. Baseline được deploy trước, PhoBERT thay vào khi đạt yêu cầu.
7. **Demo** là một trang HTML tĩnh do chính FastAPI phục vụ (không dùng Gradio/Streamlit), để image nhẹ và tôn phần API.
8. **Giải thích** (đã chốt) gồm hai lớp:
   - (a) Tín hiệu theo luật (URL, tên miền lạ hoặc link rút gọn, số điện thoại, từ khóa khẩn cấp hoặc tiền): **luôn trả về**.
   - (b) Mức đóng góp theo từ: nếu model là LR thì lấy từ hệ số. Nếu là PhoBERT thì chạy occlusion theo lô, **chỉ khi `probability ≥ threshold`**, để tin hợp lệ vẫn nhanh.
9. **Hạ tầng:** một VPS chạy Docker Compose gồm `api`, `caddy` (HTTPS tự động), `mlflow`, `prometheus`, `grafana`.
10. **DVC remote** (đã chốt): DigitalOcean Spaces, khoảng 5 USD/tháng, trừ vào credit.
    - Remote `storage` (S3, cần key) dùng để push từ máy cá nhân và CI.
    - Remote `public` (HTTP, chỉ đọc) trỏ tới cùng bucket đã bật public-read, để người xem chạy `dvc pull -r public` mà không cần key.
    - Lý do không chọn Google Drive: xác thực service account trong CI hay lỗi, và người ngoài không pull được.
11. **Tên miền** (đã chốt): `.me` miễn phí 1 năm của Namecheap qua GitHub Student Pack. Cần kiểm tra ưu đãi khi đăng ký; nếu ưu đãi không còn, dùng `.tech` hoặc subdomain miễn phí (DuckDNS) thay thế. DNS trỏ về droplet. Caddy tự cấp chứng chỉ Let's Encrypt.
12. **Repo GitHub công khai ngay từ đầu** (đã chốt). Lý do: GitHub Actions không giới hạn phút và GHCR miễn phí cho repo public, và lịch sử commit đều đặn trong 6 tuần cũng là bằng chứng cho nhà tuyển dụng. Bắt buộc có `.gitignore` + pre-commit `detect-secrets` trước commit đầu tiên có cấu hình cloud.
13. Image Docker được push lên **GHCR**. Deploy qua SSH bằng GitHub Actions khi push tag `v*`.
14. **Ngôn ngữ:** README, docstring, ADR và `reports/` viết **tiếng Anh**. README có thêm một đoạn tóm tắt tiếng Việt. Spec và tài liệu nội bộ trong `docs/intent/` vẫn viết tiếng Việt.

---

## 3. Tech Stack

| Mảng | Lựa chọn |
|---|---|
| Ngôn ngữ / môi trường | Python 3.11, uv (`pyproject.toml` + `uv.lock`) |
| Dữ liệu | pandas, pyarrow, pandera (kiểm tra schema) |
| NLP | underthesea (tách từ), regex cho URL và số điện thoại |
| Baseline | scikit-learn (TF-IDF word + char n-gram, LogisticRegression), LightGBM |
| Deep learning | PyTorch, transformers (`vinai/phobert-base-v2`), optimum/onnxruntime |
| Thí nghiệm | MLflow (tracking + model registry) |
| Phiên bản dữ liệu/model | DVC (`dvc.yaml` pipeline, remote S3-compatible) |
| Cấu hình | YAML trong `configs/` + pydantic-settings |
| Serving | FastAPI, uvicorn, pydantic v2 |
| Monitoring | prometheus-client, Prometheus, Grafana, log JSON Lines; Evidently cho báo cáo drift mô phỏng |
| Chất lượng code | ruff (lint + format), mypy (cho `src/`), pytest, pytest-cov |
| Đóng gói / deploy | Docker (multi-stage), Docker Compose, Caddy, GitHub Actions, GHCR |

Phiên bản cụ thể được ghim trong `uv.lock`. Thêm dependency nằm ngoài bảng này thuộc nhóm **Ask first**.

---

## 4. Commands

Mọi lệnh gom vào `Makefile` để người xem chỉ cần nhớ `make <target>`:

```bash
# Môi trường
make setup              # uv sync --all-extras && pre-commit install
make lint               # uv run ruff check . && uv run ruff format --check . && uv run mypy src
make format             # uv run ruff check --fix . && uv run ruff format .
make test               # uv run pytest -q --cov=src --cov-report=term-missing
make test-fast          # uv run pytest -q -m "not slow"

# Dữ liệu và model (DVC pipeline)
make data               # uv run dvc repro prepare        → khử trùng + data/processed/*.parquet + báo cáo chất lượng dữ liệu
make train-baseline     # uv run dvc repro train_baseline → models/baseline/, log lên MLflow
make train-phobert      # uv run python -m fraudsms.modeling.train_phobert --config configs/phobert.yaml (GPU/Kaggle)
make evaluate           # uv run dvc repro evaluate       → reports/metrics.json, reports/error_analysis.md
make reproduce          # uv run dvc pull -r public && uv run dvc repro   (tái lập toàn bộ, không cần key)
make export-onnx        # uv run python -m fraudsms.modeling.export_onnx --run-id <id>
make promote            # copy model đã chọn vào models/production/ + model_card.json

# Serving và hạ tầng
make serve              # uv run uvicorn fraudsms.serving.app:app --reload --port 8000
make docker-build       # docker build -t fraudsms-api:dev -f docker/api.Dockerfile .
make up                 # docker compose -f deploy/docker-compose.yml up -d
make mlflow             # uv run mlflow ui --backend-store-uri sqlite:///mlruns.db --port 5000
make loadtest           # uv run python scripts/latency_bench.py --url http://localhost:8000 --n 500
make simulate-drift     # uv run python scripts/simulate_drift.py --url http://localhost:8000
```

---

## 5. Project Structure

```
fraud-detection/
├── dataset/                 → Dữ liệu gốc, chỉ đọc (do DVC theo dõi)
├── data/                    → Dữ liệu sinh ra: processed/ (DVC output, gitignore)
├── configs/                 → YAML: data.yaml, baseline.yaml, phobert.yaml, serving.yaml
├── src/fraudsms/
│   ├── data/                → load.py, validate.py, normalize.py, split.py
│   ├── features/            → tfidf.py, signals.py (URL, số điện thoại, từ khóa)
│   ├── modeling/            → train_baseline.py, train_phobert.py, threshold.py, evaluate.py, export_onnx.py
│   ├── inference/           → predictor.py (Protocol Predictor), baseline.py, onnx_phobert.py, explain.py
│   └── serving/             → app.py, schemas.py, metrics.py, logging.py, static/index.html
├── notebooks/               → 01_eda.ipynb, 02_error_analysis.ipynb (chỉ trình bày, logic nằm trong src/)
├── tests/
│   ├── unit/                → test từng hàm (normalize, signals, threshold, schemas)
│   ├── integration/         → pipeline nhỏ trên fixture, API qua TestClient
│   └── fixtures/            → sample_sms.csv (~50 tin, tự viết, không lấy từ test.csv)
├── scripts/                 → latency_bench.py, simulate_drift.py
├── models/                  → baseline/, phobert/, production/ (DVC theo dõi, gitignore)
├── reports/                 → metrics.json, error_analysis.md, figures/ (commit vào git)
├── docker/                  → api.Dockerfile
├── deploy/                  → docker-compose.yml, Caddyfile, prometheus.yml, grafana/ (provisioning + dashboard JSON)
├── .github/workflows/       → ci.yml, deploy.yml
├── docs/                    → intent/, architecture.md (sơ đồ Mermaid), decisions/ (ADR)
├── spec/                    → capability-map.md, SPEC.md
├── dvc.yaml, params.yaml, pyproject.toml, uv.lock, Makefile, README.md
```

---

## 6. Interfaces (hợp đồng giữa các module)

### `data` → `modeling`: `data/processed/{train,val,test}.parquet`

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `id` | str | Hash ổn định của văn bản gốc |
| `text` | str | Văn bản gốc (đã strip) |
| `text_norm` | str | Chuẩn hóa: Unicode NFC, lowercase, gộp khoảng trắng, giữ nguyên token `[NUMBER]`… |
| `label` | int8 | 0 hoặc 1 |

Bất biến (được test kiểm tra): `text_norm` là duy nhất trong mỗi file, và train, val, test không chia sẻ `text_norm` nào với nhau.

### `modeling` → `serving`: `models/production/`

```json
// model_card.json
{
  "model_name": "phobert-onnx-int8",
  "model_type": "onnx_phobert",        // hoặc "sklearn_baseline"
  "version": "2026-12-21-abc1234",
  "threshold": 0.31,
  "mlflow_run_id": "…",
  "metrics_test": {"recall_fraud": 0.96, "f1_fraud": 0.94, "precision_fraud": 0.92},
  "trained_on": "data/processed/train.parquet@<dvc-md5>"
}
```

```python
class Predictor(Protocol):
    def predict(self, texts: list[str]) -> list[Prediction]: ...

@dataclass(frozen=True)
class Prediction:
    probability: float            # P(lừa đảo), trong [0, 1]
    label: Literal[0, 1]          # probability >= threshold
    reasons: list[Reason]         # sắp xếp giảm dần theo weight
```

### HTTP API (`serving`)

```
POST /v1/predict
  request:  {"message": "str (1..2000 ký tự)"}
  response: {
    "probability": 0.97,
    "label": "fraud" | "legit",
    "threshold": 0.31,
    "reasons": [
      {"type": "url" | "phone" | "keyword" | "token", "text": "bit.ly/abc", "start": 42, "end": 52, "weight": 0.41}
    ],
    "model_version": "2026-12-21-abc1234",
    "latency_ms": 85
  }
  lỗi: 422 khi input không hợp lệ, 503 khi model chưa nạp xong

GET  /health      → {"status": "ok", "model_version": "..."}
GET  /metrics     → định dạng Prometheus
GET  /            → trang demo
```

Có `start` và `end` để trang demo tô sáng đúng vị trí trên văn bản gốc.

---

## 7. Code Style

- ruff (format kiểu black, dòng 100 ký tự, các nhóm rule `E,F,I,B,UP,SIM`), type hint đầy đủ trong `src/`, mypy không báo lỗi.
- Tên module, hàm, biến: `snake_case`. Class: `PascalCase`. Hằng số: `UPPER_SNAKE`.
- Logic đặt trong `src/`. Notebook chỉ import và trình bày.
- Không hard-code đường dẫn hoặc siêu tham số: tất cả lấy từ `configs/*.yaml` hoặc `params.yaml`.
- Mọi hàm có tính ngẫu nhiên đều nhận `seed`.
- Docstring ngắn bằng tiếng Anh. Comment giải thích *tại sao*, không giải thích *cái gì*.

```python
# src/fraudsms/modeling/threshold.py
import numpy as np
from sklearn.metrics import precision_recall_curve


def pick_threshold(y_true: np.ndarray, y_prob: np.ndarray, min_recall: float = 0.95) -> float:
    """Return the highest threshold whose fraud recall is still >= min_recall.

    Highest, not lowest: among thresholds meeting the recall floor we keep the one
    with the best precision, since recall is the hard constraint and precision the tiebreaker.
    """
    precision, recall, thresholds = precision_recall_curve(y_true, y_prob)
    ok = recall[:-1] >= min_recall
    if not ok.any():
        raise ValueError(f"No threshold reaches recall >= {min_recall}")
    return float(thresholds[ok].max())
```

---

## 8. Testing Strategy

| Cấp | Phạm vi | Công cụ | Chạy trong CI |
|---|---|---|---|
| Unit | normalize, signals (URL/số điện thoại/từ khóa), pick_threshold, pydantic schemas, explain (vị trí start/end khớp văn bản) | pytest | Có |
| Data | Schema pandera, không có nhãn ngoài {0,1}, không có tin rỗng, val không giao với train | pytest + pandera | Có |
| Integration | Pipeline `prepare → train_baseline → evaluate` chạy trên fixture 50 tin trong vòng 60 giây; API qua `TestClient` với model baseline nhỏ | pytest | Có |
| Model (behavioral) | Bộ ca kiểm tra cố định: các cặp có dấu/không dấu cho cùng kết quả; tin OTP ngân hàng hợp lệ → legit; tin "bị khóa tài khoản + link lạ" → fraud | pytest, `@pytest.mark.slow` | Không (chạy tay trước khi promote) |
| Performance | p95 độ trễ `/v1/predict` trên container cục bộ | `scripts/latency_bench.py` | Không (chạy trước khi deploy) |
| Smoke | Sau deploy: `GET /health` 200 và `POST /v1/predict` một tin mẫu | curl trong `deploy.yml` | Có (job deploy) |

- **Coverage `src/` ≥ 80%** (không tính `train_phobert.py` và `export_onnx.py` vì cần GPU hoặc model thật).
- Fixture do tự viết. **Không đưa tin từ `test.csv` vào test code**, để test set không bị nhìn thấy.
- Viết test trước (TDD) cho logic thuần: normalize, signals, threshold, schemas, explain.

---

## 9. Boundaries

**Always do**
- Chạy `make lint test` trước mỗi commit (cài sẵn pre-commit hook).
- Log mọi lần train lên MLflow: params, metrics, commit hash, DVC hash của dữ liệu, artifact.
- Chọn ngưỡng và chọn model trên validation. Test chỉ dùng cho báo cáo cuối.
- Cố định seed. Cập nhật `reports/metrics.json` qua `dvc repro`, không sửa tay.
- Validate input API (độ dài, kiểu). Không log nguyên văn tin nhắn vượt quá 2000 ký tự.
- Cập nhật spec trước khi đổi interface ở §6.

**Ask first**
- Thêm dependency ngoài bảng Tech Stack.
- Đổi split dữ liệu, sửa file trong `dataset/`, hoặc thay đổi quy tắc khử trùng hay quy tắc chuẩn hóa dùng để so trùng.
- Đổi metric hoặc ngưỡng thành công.
- Tạo hoặc thay đổi tài nguyên cloud có tốn credit (droplet, Spaces, tên miền).
- Sửa workflow CI/CD, hoặc deploy/promote model mới lên production.
- Push lên remote, tạo tag release.

**Never do**
- Commit secret (`.env`, key DigitalOcean, token GHCR, mật khẩu Grafana): tất cả đặt trong GitHub Secrets hoặc `.env` đã gitignore.
- Commit file model hoặc dữ liệu lớn vào git (dùng DVC).
- Train hoặc tune trên `test.csv`.
- Xóa hoặc skip test đang fail để CI xanh.
- Bỏ tiền thật ngoài credit sinh viên.

---

## 10. Success Criteria

### `data`
- [ ] `make data` sinh `data/processed/{train,val,test}.parquet` đúng schema §6. Schema được pandera kiểm tra và test pass.
- [ ] Khử trùng đúng quy tắc §1. Bất biến không giao nhau giữa train/val/test được test tự động kiểm tra.
- [ ] Báo cáo chất lượng dữ liệu (`reports/data_quality.md`): số tin trước/sau khử trùng của từng split, số nhóm nhãn mâu thuẫn bị bỏ, phân phối nhãn sau khử trùng, độ dài, tỉ lệ có dấu/không dấu, tỉ lệ có URL.
- [ ] Notebook EDA có ít nhất 5 biểu đồ hoặc nhận xét dẫn tới quyết định tiền xử lý.

### `modeling`
- [ ] Có ít nhất 3 model so sánh trên cùng split: TF-IDF + LR, TF-IDF + LightGBM, PhoBERT. Tất cả có run trên MLflow.
- [ ] **Model production trên test đã khử trùng: recall lớp lừa đảo ≥ 0,95 và F1 lớp lừa đảo ≥ 0,93** (point estimate), với ngưỡng đã chọn trên validation. Báo cáo kèm khoảng tin cậy bootstrap 95% (1.000 lần lấy mẫu) và chỉ số trên test gốc để tham khảo.
- [ ] Bảng so sánh trong README và `reports/metrics.json`: precision, recall, F1, PR-AUC, độ trễ CPU, kích thước model.
- [ ] `reports/error_analysis.md`: phân loại các tin FN và FP theo nhóm (ví dụ không dấu, không có URL, giả danh ngân hàng…), mỗi nhóm có ví dụ, kèm ít nhất một vòng cải tiến dựa trên phân tích này (có run MLflow trước và sau).
- [ ] `make reproduce` trên máy sạch (sau `dvc pull`) tái tạo được metrics của baseline, sai khác ≤ 0,005.

### `serving`
- [ ] `POST /v1/predict` trả đúng schema §6. Mỗi tin dự đoán lừa đảo có ít nhất 1 `reason` với `start`/`end` khớp văn bản gốc.
- [ ] **p95 độ trễ server-side < 300 ms** và **p95 end-to-end từ trình duyệt < 1 giây** trên droplet production (đo bằng `latency_bench.py`, 500 request tuần tự, có warm-up).
- [ ] Trang demo: dán tin → hiển thị xác suất, nhãn, và văn bản với các đoạn đáng ngờ được tô sáng. Có sẵn 3–5 tin ví dụ để bấm thử.
- [ ] Image API < 1,5 GB, khởi động và sẵn sàng (`/health` 200) trong < 30 giây.

### `platform`
- [ ] CI (`ci.yml`) chạy trên mỗi push và PR: lint, mypy, unit + integration test, build Docker. Badge xanh trên README.
- [ ] CD (`deploy.yml`) khi push tag `v*`: build và push image lên GHCR, SSH vào VPS chạy `docker compose pull && up -d`, rồi smoke test.
- [ ] Demo truy cập công khai qua HTTPS tại tên miền miễn phí. MLflow và Grafana được bảo vệ bằng basic auth.
- [ ] `docs/architecture.md` có sơ đồ Mermaid (luồng dữ liệu → train → registry → serving → monitoring), được nhúng vào README.
- [ ] Có ít nhất 3 ADR trong `docs/decisions/` (ví dụ: chọn model deploy, ONNX vs PyTorch, VPS + Compose thay vì K8s).

### `monitoring`
- [ ] Mỗi dự đoán được ghi một dòng JSON Lines: timestamp, request id, model_version, probability, label, latency_ms, độ dài văn bản, hash văn bản. Không lưu văn bản gốc mặc định.
- [ ] Prometheus thu `requests_total`, `request_latency_seconds` (histogram), `prediction_probability` (histogram), `predictions_total{label}`.
- [ ] Dashboard Grafana được provision từ JSON trong repo: QPS, p50/p95 độ trễ, tỉ lệ dự đoán lừa đảo, phân phối xác suất, tỉ lệ lỗi.
- [ ] `make simulate-drift` gửi một luồng tin bị biến đổi (bỏ dấu, chèn kiểu link mới, đổi phân phối nhãn), sau đó sinh báo cáo Evidently so với phân phối tham chiếu. Thay đổi phải nhìn thấy được trên dashboard. README có ảnh chụp minh họa.

### Toàn dự án
- [ ] README: mục đích, link demo, sơ đồ kiến trúc, bảng kết quả, hướng dẫn tái lập trong ≤ 5 lệnh, giới hạn đã biết.
- [ ] Hoàn thành trong 6 tuần, không phát sinh chi phí ngoài credit.

---

## 11. Out of Scope (Deferred)

- Người dùng thật, lưu lượng thật, xác thực người dùng hoặc rate limit nâng cao: intent loại trừ. Chỉ giữ một rate limit đơn giản theo IP để chống lạm dụng demo.
- Thu thập thêm dữ liệu hoặc gán nhãn mới: intent loại trừ.
- App mobile, browser extension: intent loại trừ.
- Kubernetes, autoscaling, multi-region: intent loại trừ. Docker Compose là đủ.
- Phát hiện drift trên dữ liệu thật hoặc tự động retrain: chỉ mô phỏng (V2 nếu có thời gian).
- Đẩy điểm SOTA, ensemble phức tạp, LLM-based classifier: không phục vụ mục tiêu hệ thống.
- Data augmentation bằng LLM hoặc back-translation: để V2, sau khi có phân tích lỗi.
- A/B test hoặc shadow deployment giữa hai model: để V2.
- Tích hợp Sentry/Datadog/New Relic: để V2. Prometheus + Grafana đã đáp ứng tiêu chí monitoring.
- Vòng phản hồi người dùng (nút "dự đoán sai"): để V2.

---

## 12. Decisions Log

| # | Câu hỏi | Quyết định (2026-12-21) |
|---|---|---|
| 1 | Giải thích cho PhoBERT | Lý do theo luật luôn có. Occlusion theo từ chỉ chạy khi `probability ≥ threshold` (§2.8) |
| 2 | DVC remote | DigitalOcean Spaces, thêm remote HTTP public chỉ đọc (§2.10) |
| 3 | Tên miền | Namecheap `.me` qua Student Pack. Dự phòng: `.tech` hoặc DuckDNS (§2.11) |
| 4 | Tin test trùng train | Lọc bỏ trùng. Chỉ số chính tính trên test đã khử trùng (§1) |
| 5 | Ngôn ngữ README | Tiếng Anh, kèm tóm tắt tiếng Việt (§2.14) |
| 6 | Repo public | Public từ đầu, bắt buộc có detect-secrets (§2.12) |

## 13. Open Questions

Không còn câu hỏi chặn. Các điểm cần kiểm tra khi tới bước tương ứng:
- Ưu đãi tên miền và credit DigitalOcean hiện tại (kiểm tra khi tạo tài nguyên, thuộc nhóm Ask first).
- Nếu PhoBERT ONNX int8 trên droplet 2 vCPU không đạt p95 < 300 ms, sẽ ghi ADR và chọn một trong hai hướng: deploy baseline, hoặc nâng droplet trong giới hạn credit.
