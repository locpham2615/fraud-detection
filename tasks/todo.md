# Todo: Hệ thống phát hiện SMS lừa đảo tiếng Việt — V1

Spec: `spec/SPEC.md` · Plan: `tasks/plan.md`

**Definition of Done cho mọi task:**
- `make lint test` xanh.
- Không còn test bị skip hay xóa để cho qua.
- Không có secret trong diff.
- Commit nhỏ theo Conventional Commits, tham chiếu task (ví dụ `feat(data): ... [T4]`).
- Nếu đổi interface ở spec §6 thì cập nhật spec trước.

Kích thước task: XS = 1 file, S = 1–2 file, M = 3–5 file.

---

## Phase 1: Foundation + dữ liệu (tuần 1)

### T1: Scaffold repo
**Mô tả:** Dựng khung dự án Python 3.11 bằng uv. Cấu hình ruff, mypy, pytest, Makefile, `.gitignore` và pre-commit (ruff + detect-secrets). Tách extras `train` (torch, transformers) và `serve` (fastapi, onnxruntime) để image serving nhẹ.

**Acceptance criteria:**
- [x] `make setup` tạo `.venv` với Python 3.11 và cài pre-commit hook
- [x] `make lint` và `make test` chạy xanh (có 1 smoke test import `fraudsms`)
- [x] `.gitignore` loại trừ `data/`, `models/`, `mlruns*`, `.env`, `.venv`. Có `.secrets.baseline`

**Verification:** `make setup && make lint test`. Thử commit một file chứa chuỗi giống AWS key → pre-commit phải chặn.

**Dependencies:** None
**Files:** `pyproject.toml`, `Makefile`, `.gitignore`, `.pre-commit-config.yaml`, `src/fraudsms/__init__.py`, `tests/test_smoke.py`
**Scope:** M

### T2: CI skeleton (GitHub Actions) — ⚠ Ask first: tạo repo public + push
**Mô tả:** Workflow `ci.yml` chạy trên mỗi push và PR: cài uv, `make lint`, `make test`. Có cache uv.

**Acceptance criteria:**
- [x] Repo GitHub public đã tạo, nhánh `main` đã push
- [x] CI chạy trên push và PR, xanh, thời gian < 5 phút
- [x] Badge CI hiển thị trong `README.md`

**Verification:** Tab Actions trên GitHub có run xanh. Mở một PR thử có lỗi lint → CI phải đỏ.

**Dependencies:** T1
**Files:** `.github/workflows/ci.yml`, `README.md`
**Scope:** S

### T3: Nạp CSV + chuẩn hóa văn bản (TDD)
**Mô tả:** `load.py` đọc được cả CSV 2 cột lẫn 4 cột (xử lý BOM, tin nhiều dòng) và trả về DataFrame `text, label`. `normalize.py` chuẩn hóa: NFC, lowercase, gộp khoảng trắng, giữ nguyên token `[NUMBER]`/`[DATE]`/`[TIME]`/`[MONEY]`.

**Acceptance criteria:**
- [ ] Đọc `train.csv` ra đúng 2.394 dòng, `test.csv` ra đúng 597 dòng, nhãn chỉ thuộc {0, 1}
- [ ] `normalize` là idempotent và không làm mất dấu tiếng Việt. Token ẩn danh giữ nguyên dạng viết hoa
- [ ] Unit test viết trước code (có ca: tin nhiều dòng, BOM, chuỗi tổ hợp dấu NFD → NFC)

**Verification:** `uv run pytest tests/unit/test_load.py tests/unit/test_normalize.py -q`

**Dependencies:** T1
**Files:** `src/fraudsms/data/load.py`, `src/fraudsms/data/normalize.py`, `tests/unit/test_load.py`, `tests/unit/test_normalize.py`
**Scope:** M

### T4: Khử trùng + chia validation + kiểm tra schema (TDD)
**Mô tả:** Cài đặt quy tắc khử trùng ở spec §1:
- Train: giữ một bản cho mỗi văn bản. Bỏ cả nhóm nếu nhãn mâu thuẫn.
- Test: khử trùng nội bộ, rồi bỏ mọi tin đã có trong train.
- Validation: tách 15% từ train, stratified, seed 42.
- Kiểm tra schema Parquet ở spec §6 bằng pandera.
- Hàm khử trùng trả về thống kê trước/sau để dùng cho báo cáo.

**Acceptance criteria:**
- [ ] Bất biến được test: `text_norm` duy nhất trong mỗi split, train, val và test không giao nhau
- [ ] Chạy trên dữ liệu thật: train ≈ 2.061 tin trước khi tách val, test ≈ 537 tin, 1 nhóm mâu thuẫn bị bỏ
- [ ] Cùng seed thì ra cùng kết quả chia (test kiểm tra hash của danh sách id)

**Verification:** `uv run pytest tests/unit/test_split.py tests/unit/test_validate.py -q`

**Dependencies:** T3
**Files:** `src/fraudsms/data/split.py`, `src/fraudsms/data/validate.py`, `tests/unit/test_split.py`, `tests/unit/test_validate.py`
**Scope:** M

### T5: DVC stage `prepare` + báo cáo chất lượng dữ liệu
**Mô tả:**
- Chạy `dvc init` và `dvc add dataset/` (chỉ dùng cache local, remote sẽ thêm ở T17).
- Viết entrypoint `python -m fraudsms.data.prepare` để sinh `data/processed/*.parquet` và `reports/data_quality.md`.
- Khai báo stage `prepare` trong `dvc.yaml`, tham số đặt trong `params.yaml`.

**Acceptance criteria:**
- [ ] `make data` sinh đủ 3 file Parquet hợp lệ và `reports/data_quality.md`. Báo cáo gồm: số tin trước/sau khử trùng, nhóm mâu thuẫn, phân phối nhãn, độ dài, tỉ lệ có dấu/không dấu, tỉ lệ có URL
- [ ] Chạy `dvc repro` lần thứ hai thì stage được bỏ qua (cache hit)
- [ ] Đổi `params.yaml: split.seed` → stage chạy lại

**Verification:** `make data && uv run dvc status`

**Dependencies:** T4
**Files:** `src/fraudsms/data/prepare.py`, `dvc.yaml`, `params.yaml`, `dataset.dvc`, `Makefile`
**Scope:** M

### T6: Notebook EDA
**Mô tả:** `notebooks/01_eda.ipynb` đọc dữ liệu Parquet và trình bày các biểu đồ, nhận xét. Logic đặt trong `src/`, notebook chỉ import.

**Acceptance criteria:**
- [ ] Có ít nhất 5 biểu đồ hoặc nhận xét, mỗi cái gắn với một quyết định tiền xử lý hoặc đặc trưng (ví dụ: n-gram ký tự vì có cả tin có dấu và không dấu)
- [ ] Notebook chạy lại từ đầu không lỗi. Output được lưu để xem được trên GitHub
- [ ] Hình quan trọng được lưu vào `reports/figures/`

**Verification:** `uv run jupyter nbconvert --execute --to notebook --inplace notebooks/01_eda.ipynb`

**Dependencies:** T5
**Files:** `notebooks/01_eda.ipynb`, `reports/figures/*`
**Scope:** S

### T7: Spike đo độ trễ PhoBERT ONNX trên CPU (fail fast)
**Mô tả:** Script dùng một lần, không đưa vào `src/`:
- Lấy `vinai/phobert-base-v2` chưa fine-tune, gắn head phân loại.
- Xuất sang ONNX, lượng tử hóa int8.
- Đo p50/p95 thời gian (tách từ underthesea + tokenizer + suy luận) với `max_len` 128, giới hạn 2 thread (`taskset -c 0,1` hoặc docker `--cpus 2`).
- Đo thêm occlusion một lô khoảng 40 câu.

**Acceptance criteria:**
- [ ] Có số liệu p50/p95 cho fp32 và int8, cho một câu và cho lô occlusion, kèm kích thước file model
- [ ] Có kết luận rõ ràng: đạt hoặc không đạt ngân sách 300 ms server-side. Nếu không đạt thì nêu hướng dự phòng
- [ ] Kết quả ghi vào `docs/decisions/0001-phobert-cpu-latency-spike.md`

**Verification:** Đọc ADR, chạy lại script ra số liệu tương đương (±20%).

**Dependencies:** T1
**Files:** `scripts/spike_phobert_latency.py`, `docs/decisions/0001-phobert-cpu-latency-spike.md`
**Scope:** S

## ✅ Checkpoint 1 (cuối tuần 1)
- [ ] `make lint test` xanh ở local và trên CI
- [ ] `make data` chạy được, bất biến khử trùng đã được test
- [ ] Review kết quả spike T7 với người dùng trước khi sang Phase 2

---

## Phase 2: Baseline đầu-cuối ở local (tuần 2)

### T8: Tín hiệu theo luật (TDD)
**Mô tả:** `signals.py` trích các tín hiệu kèm vị trí `start`/`end` trên văn bản gốc:
- URL và tên miền, cả dạng không có scheme như `abc.com`, `vcb-xacthuc.xyz`
- Link rút gọn (bit.ly, tinyurl…)
- Số điện thoại
- Từ khóa khẩn cấp hoặc tiền, cả bản có dấu lẫn không dấu

Danh sách từ khóa và tên miền rút gọn đặt trong `configs/signals.yaml`.

**Acceptance criteria:**
- [ ] Mỗi tín hiệu trả về `Reason(type, text, start, end, weight)`, và `text == original[start:end]`
- [ ] Bắt được URL không có scheme và từ khóa không dấu. Không bắt nhầm `[NUMBER]` thành số điện thoại
- [ ] Có ít nhất 15 ca unit test viết trước code

**Verification:** `uv run pytest tests/unit/test_signals.py -q`

**Dependencies:** T3
**Files:** `src/fraudsms/features/signals.py`, `configs/signals.yaml`, `tests/unit/test_signals.py`
**Scope:** S

### T9: Chọn ngưỡng + train TF-IDF+LR (MLflow)
**Mô tả:**
- `threshold.py`: hàm `pick_threshold` (TDD, theo spec §7), nhận tham số `min_recall`.
- `tfidf.py`: TF-IDF word 1–2-gram + char 2–5-gram.
- `train_baseline.py`:
  - đọc `configs/baseline.yaml`
  - train trên train, chọn ngưỡng trên val (nhắm recall 0,96 để có dư)
  - log lên MLflow: params, metrics trên val, git commit, DVC hash dữ liệu
  - lưu pipeline + ngưỡng vào `models/baseline/`
- Thêm stage `train_baseline` vào `dvc.yaml`.

**Acceptance criteria:**
- [ ] `pick_threshold` có test cho: trường hợp bình thường, không có ngưỡng nào đạt (raise lỗi), nhãn chỉ một lớp
- [ ] `make train-baseline` tạo một run MLflow đầy đủ tag `git_commit` và `data_md5`
- [ ] Chạy 2 lần cùng seed → metric val giống hệt nhau

**Verification:** `uv run pytest tests/unit/test_threshold.py -q && make train-baseline && make mlflow` (xem run trên UI)

**Dependencies:** T5
**Files:** `src/fraudsms/modeling/threshold.py`, `src/fraudsms/features/tfidf.py`, `src/fraudsms/modeling/train_baseline.py`, `configs/baseline.yaml`, `tests/unit/test_threshold.py`
**Scope:** M

### T10: DVC stage `evaluate`
**Mô tả:** `evaluate.py` chấm model trên test khử trùng (chỉ số chính) và test gốc (tham khảo). Các chỉ số: precision, recall, F1 lớp lừa đảo, PR-AUC, bootstrap CI 95% (1.000 lần lấy mẫu, có seed), confusion matrix, đường PR. Kết quả ghi vào `reports/metrics.json` và `reports/figures/`, đồng thời log lên MLflow.

**Acceptance criteria:**
- [ ] `reports/metrics.json` có cấu trúc `{model: {test_dedup: {...,ci95}, test_original: {...}}}`
- [ ] `uv run dvc metrics show` hiển thị được kết quả
- [ ] Integration test chạy `prepare → train → evaluate` trên `tests/fixtures/sample_sms.csv` (khoảng 50 tin tự viết) trong < 60 giây

**Verification:** `make evaluate && uv run dvc metrics show && uv run pytest tests/integration/test_pipeline.py -q`

**Dependencies:** T9
**Files:** `src/fraudsms/modeling/evaluate.py`, `dvc.yaml`, `tests/fixtures/sample_sms.csv`, `tests/integration/test_pipeline.py`
**Scope:** M

### T11: Baseline LightGBM
**Mô tả:** Thêm lựa chọn `model: lightgbm` vào `train_baseline.py`, dùng cùng đặc trưng TF-IDF. Có thể thêm đặc trưng số từ `signals` (đếm URL, số điện thoại…). Log lên MLflow để so sánh với LR.

**Acceptance criteria:**
- [ ] `make train-baseline MODEL=lightgbm` tạo run MLflow riêng
- [ ] `reports/metrics.json` có cả LR lẫn LightGBM
- [ ] Bảng so sánh tạm thời đặt trong `reports/model_comparison.md`

**Verification:** `make train-baseline MODEL=lightgbm && make evaluate`

**Dependencies:** T10, T8
**Files:** `src/fraudsms/modeling/train_baseline.py`, `configs/baseline.yaml`, `reports/model_comparison.md`
**Scope:** S

### T12: Protocol `Predictor` + baseline predictor + giải thích + promote
**Mô tả:**
- `predictor.py`: định nghĩa `Predictor`, `Prediction`, `Reason` theo spec §6, và hàm `load_predictor(path)` đọc `model_card.json` để chọn đúng class.
- `baseline.py`: `SklearnBaselinePredictor`.
- `explain.py`: gộp tín hiệu theo luật (T8) với token đóng góp lấy từ hệ số LR (map về vị trí trong văn bản gốc).
- `make promote`: copy model đã chọn vào `models/production/` và sinh `model_card.json`.

**Acceptance criteria:**
- [ ] `load_predictor("models/production")` trả về predictor. Kết quả `predict` khớp với kết quả lúc evaluate
- [ ] Mọi `Reason` đều có `text == original[start:end]`, kể cả với tin có dấu
- [ ] Tin dự đoán lừa đảo có ít nhất 1 reason

**Verification:** `uv run pytest tests/unit/test_explain.py tests/integration/test_predictor.py -q`

**Dependencies:** T8, T10
**Files:** `src/fraudsms/inference/predictor.py`, `src/fraudsms/inference/baseline.py`, `src/fraudsms/inference/explain.py`, `src/fraudsms/modeling/promote.py`, `tests/unit/test_explain.py`
**Scope:** M

### T13: FastAPI `/v1/predict` + `/health`
**Mô tả:**
- `app.py`: nạp predictor một lần lúc khởi động (lifespan).
- `schemas.py`: pydantic v2 theo spec §6. `message` dài 1–2000 ký tự.
- Mã lỗi: 422 khi input sai, 503 khi model chưa nạp xong.
- Response có `latency_ms` và `model_version`.
- Rate limit đơn giản theo IP (đếm trong bộ nhớ).

**Acceptance criteria:**
- [ ] Test qua `TestClient`: trả 200 đúng schema, 422 với chuỗi rỗng hoặc > 2000 ký tự, 503 khi chưa có model
- [ ] `GET /health` trả `model_version` khớp `model_card.json`
- [ ] `make serve` chạy được, curl một tin mẫu ra kết quả hợp lý

**Verification:** `uv run pytest tests/integration/test_api.py -q && make serve` rồi `curl -X POST localhost:8000/v1/predict -H 'content-type: application/json' -d '{"message":"..."}'`

**Dependencies:** T12
**Files:** `src/fraudsms/serving/app.py`, `src/fraudsms/serving/schemas.py`, `configs/serving.yaml`, `tests/integration/test_api.py`
**Scope:** M

### T14: Trang demo tĩnh
**Mô tả:** Trang `static/index.html` (HTML + JS thuần, không build step):
- textarea để dán tin, nút gửi
- hiển thị xác suất (thanh ngang), nhãn, và văn bản với các đoạn `reasons` được tô sáng theo `start`/`end`
- 3–5 tin ví dụ để bấm thử (tự viết, không lấy từ `test.csv`)
- dòng chú thích về giới hạn của model

**Acceptance criteria:**
- [ ] `GET /` trả về trang demo, gửi tin → hiển thị kết quả trong < 1 giây ở local
- [ ] Phần tô sáng đúng vị trí với tin có dấu, tin có URL và tin có nhiều reason chồng lấn
- [ ] Dùng được trên màn hình mobile 375 px, điều khiển được bằng bàn phím

**Verification:** Kiểm tra tay trên trình duyệt (desktop + responsive mode). Có test `GET /` trả 200 và đúng content-type HTML.

**Dependencies:** T13
**Files:** `src/fraudsms/serving/static/index.html`, `src/fraudsms/serving/app.py`, `tests/integration/test_api.py`
**Scope:** S

## ✅ Checkpoint 2 (cuối tuần 2)
- [ ] `make reproduce` (dùng cache local) ra cùng metrics
- [ ] Demo localhost chạy đầu-cuối với baseline
- [ ] Review số liệu baseline so với ngưỡng 0,95/0,93 cùng người dùng

---

## Phase 3: Platform (tuần 3)

### T15: Dockerfile API + compose local
**Mô tả:** Dockerfile multi-stage:
- stage build dùng uv
- stage runtime là python 3.11-slim, chỉ cài extras `serve`, chạy bằng user không phải root, có `HEALTHCHECK`

Model được mount hoặc copy từ `models/production/`. Thêm `deploy/docker-compose.yml` bản local chỉ gồm `api`.

**Acceptance criteria:**
- [ ] `make docker-build` thành công, image < 1,5 GB (baseline thì nhỏ hơn nhiều)
- [ ] `make up` → `/health` trả 200 trong < 30 giây
- [ ] Container chạy bằng user không phải root

**Verification:** `make docker-build && docker images fraudsms-api && make up && curl localhost:8000/health`

**Dependencies:** T14
**Files:** `docker/api.Dockerfile`, `.dockerignore`, `deploy/docker-compose.yml`, `Makefile`
**Scope:** M

### T16: CI đầy đủ
**Mô tả:** Mở rộng `ci.yml`:
- chạy integration test (pipeline trên fixture + API)
- coverage gate ≥ 80% cho `src/`, loại trừ `train_phobert.py` và `export_onnx.py`
- mypy
- chạy pre-commit (bao gồm detect-secrets)
- job build Docker (không push)

**Acceptance criteria:**
- [ ] CI fail nếu coverage < 80%
- [ ] Job Docker build xanh
- [ ] Tổng thời gian CI < 8 phút

**Verification:** PR thử bỏ bớt một test → CI đỏ vì coverage. PR bình thường → xanh.

**Dependencies:** T15, T2
**Files:** `.github/workflows/ci.yml`, `pyproject.toml`
**Scope:** S

### T17: Dựng hạ tầng cloud — ⚠ Ask first: tốn credit
**Mô tả:**
- Kích hoạt GitHub Student Pack.
- Tạo droplet 2 vCPU/4GB (Ubuntu LTS, cài Docker, firewall chỉ mở 22/80/443, SSH bằng key).
- Tạo Spaces bucket, cấu hình 2 DVC remote: `storage` (S3, có key) và `public` (HTTP, chỉ đọc).
- Đăng ký tên miền `.me` (dự phòng `.tech`/DuckDNS), trỏ DNS về droplet.
- Ghi runbook vào `docs/infra.md`.

**Acceptance criteria:**
- [ ] `dvc push -r storage` thành công. Ở một thư mục clone khác, `dvc pull -r public` chạy được mà không cần key
- [ ] Tên miền resolve về IP của droplet
- [ ] `docs/infra.md` ghi đủ các bước để dựng lại hạ tầng. Không có secret nào trong repo

**Verification:** `dig +short <domain>`, `dvc pull -r public` trong thư mục `/tmp` clone mới, `git grep -i secret` sạch

**Dependencies:** T5, T2
**Files:** `.dvc/config`, `docs/infra.md`, `Makefile`
**Scope:** S (chủ yếu là thao tác tay)

### T18: Compose production + deploy tay
**Mô tả:** Compose production gồm `api`, `caddy` (HTTPS tự động, reverse proxy), `mlflow` (sqlite + lưu artifact). MLflow và Grafana (sau này) nằm sau basic auth của Caddy. Secret lấy từ `.env` trên VPS. Deploy tay lần đầu.

**Acceptance criteria:**
- [ ] `https://<domain>/` mở được demo với chứng chỉ hợp lệ
- [ ] `https://<domain>/mlflow` yêu cầu basic auth
- [ ] Có `.env.example` (không chứa giá trị thật), còn `.env` đã được gitignore

**Verification:** `curl -I https://<domain>/health`, `curl -I https://<domain>/mlflow` (phải trả 401)

**Dependencies:** T15, T17
**Files:** `deploy/docker-compose.prod.yml`, `deploy/Caddyfile`, `deploy/.env.example`, `docs/infra.md`
**Scope:** M

### T19: CD `deploy.yml`
**Mô tả:** Khi push tag `v*`:
1. build và push image lên GHCR (tag theo version và sha)
2. SSH vào VPS chạy `docker compose pull && up -d`
3. smoke test: `/health` trả 200 và một request `/v1/predict` mẫu

Secret lưu trong GitHub Secrets. Model đi kèm image hoặc được `dvc pull` trong lúc build. Cách nào được chọn thì ghi lý do trong `docs/infra.md`.

**Acceptance criteria:**
- [ ] Push tag `v0.1.0` → deploy tự động, smoke test xanh
- [ ] `/health` trên production trả `model_version` mới
- [ ] Deploy lỗi thì job đỏ, và có hướng dẫn rollback (chạy lại tag cũ) trong `docs/infra.md`

**Verification:** Tab Actions có run deploy xanh. `curl https://<domain>/health`

**Dependencies:** T18, T16
**Files:** `.github/workflows/deploy.yml`, `docs/infra.md`
**Scope:** S

### T20: Script đo độ trễ + đo trên production
**Mô tả:** `scripts/latency_bench.py` gửi N request tuần tự (có warm-up), lấy mẫu tin từ fixture. Báo cáo p50/p95/p99 cho độ trễ server-side (trường `latency_ms`) và end-to-end. Chạy trên production từ máy cá nhân.

**Acceptance criteria:**
- [ ] Script in bảng thống kê và lưu kết quả JSON vào `reports/latency/`
- [ ] Trên production với baseline: p95 server < 300 ms, p95 end-to-end < 1 giây
- [ ] Số liệu được ghi vào `reports/model_comparison.md`

**Verification:** `make loadtest URL=https://<domain>`

**Dependencies:** T19
**Files:** `scripts/latency_bench.py`, `reports/latency/*.json`, `reports/model_comparison.md`
**Scope:** S

## ✅ Checkpoint 3 (cuối tuần 3): Demo công khai
- [ ] Link HTTPS công khai chạy, độ trễ đạt chỉ tiêu
- [ ] Push tag → deploy tự động, smoke test xanh
- [ ] Review với người dùng (demo trực tiếp)

---

## Phase 4: Monitoring + train PhoBERT song song (tuần 4)

### T21: Log dự đoán + metric Prometheus
**Mô tả:**
- `logging.py`: mỗi request ghi một dòng JSONL gồm timestamp, request_id, model_version, probability, label, latency_ms, text_len, text_sha256. Mặc định không lưu văn bản gốc. File log được xoay vòng theo kích thước.
- `metrics.py`: `requests_total`, `request_latency_seconds` (histogram), `prediction_probability` (histogram), `predictions_total{label}`.
- Thêm endpoint `/metrics`.

**Acceptance criteria:**
- [ ] Test: một request sinh đúng một dòng log hợp lệ và không chứa văn bản gốc
- [ ] `GET /metrics` có đủ 4 metric. Counter tăng đúng sau mỗi request
- [ ] Overhead do log và metric < 5 ms mỗi request

**Verification:** `uv run pytest tests/integration/test_monitoring.py -q && curl localhost:8000/metrics`

**Dependencies:** T13
**Files:** `src/fraudsms/serving/logging.py`, `src/fraudsms/serving/metrics.py`, `src/fraudsms/serving/app.py`, `tests/integration/test_monitoring.py`
**Scope:** M

### T22: Prometheus + Grafana provisioning + dashboard
**Mô tả:** Thêm `prometheus` và `grafana` vào compose production. Datasource và dashboard được provision từ JSON trong repo. Dashboard gồm: QPS, độ trễ p50/p95, tỉ lệ dự đoán lừa đảo, phân phối xác suất, tỉ lệ lỗi 4xx/5xx. Grafana nằm sau basic auth.

**Acceptance criteria:**
- [ ] `docker compose up` → Grafana tự có dashboard, không cần click tay
- [ ] Sau khi chạy `latency_bench`, dashboard hiển thị dữ liệu
- [ ] Deploy lên production qua tag mới

**Verification:** Mở `https://<domain>/grafana`, chụp ảnh dashboard lưu vào `docs/images/`

**Dependencies:** T21, T19
**Files:** `deploy/prometheus.yml`, `deploy/grafana/provisioning/*.yml`, `deploy/grafana/dashboards/fraudsms.json`, `deploy/docker-compose.prod.yml`, `deploy/Caddyfile`
**Scope:** M

### T23: Mô phỏng drift + báo cáo Evidently
**Mô tả:** `scripts/simulate_drift.py` gửi 3 luồng tin:
1. tin bình thường
2. tin đã bị biến đổi: bỏ dấu, chèn kiểu tên miền lạ mới, đổi tỉ lệ lừa đảo
3. tin dài bất thường

Sau đó sinh báo cáo Evidently so sánh log dự đoán với phân phối tham chiếu (val). Đặc trưng dùng để so: probability, text_len, tỉ lệ có URL.

**Acceptance criteria:**
- [ ] `make simulate-drift` chạy được với cả local lẫn production
- [ ] Báo cáo HTML trong `reports/drift/` phát hiện được drift ở luồng 2 và 3, không báo drift ở luồng 1
- [ ] Thay đổi nhìn thấy được trên dashboard Grafana (có ảnh chụp)

**Verification:** `make simulate-drift URL=http://localhost:8000`, mở báo cáo HTML

**Dependencies:** T21, T22
**Files:** `scripts/simulate_drift.py`, `reports/drift/`, `Makefile`
**Scope:** S

### T24: Tách từ + chuẩn bị dữ liệu cho PhoBERT (TDD)
**Mô tả:** `segment.py` bọc underthesea `word_tokenize(format="text")`, giữ nguyên token `[NUMBER]`… và URL (không được tách URL ra). Hàm tạo dataset HuggingFace từ Parquet. Đặt chung code cho cả train lẫn serving để tránh lệch xử lý giữa hai bên.

**Acceptance criteria:**
- [ ] Token ẩn danh và URL đi qua bước tách từ mà không bị biến đổi
- [ ] Có test cho cả tin có dấu và không dấu. Số token sau tokenizer ≤ 128 với p95 dữ liệu
- [ ] Đo thời gian tách từ một tin (ghi vào docstring hoặc ADR 0001)

**Verification:** `uv run pytest tests/unit/test_segment.py -q`

**Dependencies:** T5, T7
**Files:** `src/fraudsms/features/segment.py`, `src/fraudsms/modeling/phobert_data.py`, `tests/unit/test_segment.py`
**Scope:** S

### T25: Script fine-tune PhoBERT + chạy train
**Mô tả:** `train_phobert.py` dùng `Trainer` của transformers:
- fp16, batch nhỏ + gradient accumulation (vừa GPU 4GB)
- early stopping theo PR-AUC trên val
- class weight hoặc loss có trọng số để ưu tiên recall
- chọn ngưỡng trên val
- log lên MLflow (tracking server trên VPS hoặc file local rồi import lên)

Kèm notebook Kaggle mỏng, chỉ gọi script. Thử ít nhất 2 cấu hình (learning rate, có hay không class weight).

**Acceptance criteria:**
- [ ] Train chạy được trên GPU 4GB local hoặc trên Kaggle với cùng một lệnh và config
- [ ] Có ít nhất 2 run trên MLflow, có metric trên val, model tốt nhất được lưu vào `models/phobert/`
- [ ] Seed cố định, config được lưu kèm run

**Verification:** `make train-phobert`, xem run trên MLflow UI

**Dependencies:** T24, T9
**Files:** `src/fraudsms/modeling/train_phobert.py`, `configs/phobert.yaml`, `notebooks/kaggle_train_phobert.ipynb`
**Scope:** M

## ✅ Checkpoint 4 (cuối tuần 4)
- [ ] Dashboard + mô phỏng drift hoạt động trên production
- [ ] PhoBERT có metric trên val trên MLflow
- [ ] Review: PhoBERT có hứa hẹn hơn baseline không, và có nên tiếp tục Phase 5 không

---

## Phase 5: PhoBERT vào production (tuần 5)

### T26: Xuất ONNX int8 + test parity
**Mô tả:** `export_onnx.py` lấy run MLflow, xuất sang ONNX qua optimum rồi lượng tử hóa int8 động. So sánh xác suất giữa PyTorch và ONNX trên tập val. Artifact được `dvc add`.

**Acceptance criteria:**
- [ ] |p_onnx − p_torch| trung bình < 0,01 với fp32. Với int8, F1 trên val giảm ≤ 0,005
- [ ] Artifact `models/phobert/onnx-int8/` gồm model, tokenizer và ngưỡng, đã được DVC theo dõi và push
- [ ] Kích thước model và độ trễ CPU được ghi vào `reports/model_comparison.md`

**Verification:** `make export-onnx RUN_ID=<id>` (script tự in báo cáo parity), `uv run dvc push -r storage`

**Dependencies:** T25
**Files:** `src/fraudsms/modeling/export_onnx.py`, `models/phobert.dvc`, `reports/model_comparison.md`
**Scope:** S

### T27: `OnnxPhobertPredictor` + giải thích bằng occlusion
**Mô tả:** Predictor dùng onnxruntime (giới hạn số thread theo cấu hình) và `segment.py`.
- Giải thích: tín hiệu theo luật luôn có. Occlusion theo từ chạy thành một lô, **chỉ khi `probability ≥ threshold`**.
- Map từ đã tách về vị trí `start`/`end` trên văn bản gốc.
- `load_predictor` nhận thêm `model_type="onnx_phobert"`.

**Acceptance criteria:**
- [ ] Đạt cùng bộ test hợp đồng như baseline predictor: reasons khớp vị trí, tin lừa đảo có ít nhất 1 reason
- [ ] Tin hợp lệ không chạy occlusion (test bằng mock hoặc đếm số lần gọi)
- [ ] p95 server-side < 300 ms trong container giới hạn `--cpus 2`

**Verification:** `uv run pytest tests/integration/test_predictor.py -q` (tham số hóa cho cả 2 predictor), `make up` + `make loadtest`

**Dependencies:** T26, T12
**Files:** `src/fraudsms/inference/onnx_phobert.py`, `src/fraudsms/inference/explain.py`, `src/fraudsms/inference/predictor.py`, `tests/integration/test_predictor.py`
**Scope:** M

### T28: So sánh model + ADR chọn model + deploy
**Mô tả:** Chạy `evaluate` cho PhoBERT. Hoàn thiện bảng so sánh 3 model: P/R/F1, PR-AUC, CI, độ trễ, kích thước. Chọn model nhỏ nhất đạt cả ngưỡng chất lượng lẫn ngưỡng độ trễ (spec §2.6), ghi lý do vào ADR. Promote, push tag, deploy và đo lại độ trễ trên production.

**Acceptance criteria:**
- [ ] `docs/decisions/0002-production-model-choice.md` có bảng số liệu và lý do
- [ ] Model production đạt recall ≥ 0,95 và F1 ≥ 0,93 trên test khử trùng. Nếu không model nào đạt, ADR ghi rõ khoảng cách và hướng xử lý
- [ ] Production chạy model đã chọn, p95 server < 300 ms (đo bằng `latency_bench`)

**Verification:** `make evaluate && uv run dvc metrics show`, `curl https://<domain>/health`, `make loadtest URL=https://<domain>`

**Dependencies:** T27, T20
**Files:** `reports/metrics.json`, `reports/model_comparison.md`, `docs/decisions/0002-production-model-choice.md`, `models/production/model_card.json`
**Scope:** S

## ✅ Checkpoint 5 (cuối tuần 5)
- [ ] Model production đã chốt, đạt chỉ tiêu (hoặc có ADR giải thích)
- [ ] Review với người dùng

---

## Phase 6: Lặp lại + hoàn thiện (tuần 6)

### T29: Phân tích lỗi
**Mô tả:** `notebooks/02_error_analysis.ipynb` + `reports/error_analysis.md` (tiếng Anh). Phân nhóm các tin FN và FP của model production trên **validation** (để không tune trên test), ví dụ: không dấu, không có URL, giả danh ngân hàng, tin khuyến mãi hợp lệ bị nhầm. Mỗi nhóm có số lượng, ví dụ và giả thuyết nguyên nhân. Thêm phần so sánh lỗi giữa baseline và PhoBERT.

**Acceptance criteria:**
- [ ] Có ít nhất 4 nhóm lỗi, mỗi nhóm có ví dụ và giả thuyết nguyên nhân
- [ ] Đề xuất ít nhất 2 hướng cải tiến, xếp theo chi phí và lợi ích
- [ ] Có phần phân tích lỗi trên test, chỉ để báo cáo, không dùng để quyết định cải tiến

**Verification:** Notebook chạy lại không lỗi. Đọc report.

**Dependencies:** T28
**Files:** `notebooks/02_error_analysis.ipynb`, `reports/error_analysis.md`
**Scope:** S

### T30: Một vòng cải tiến dựa trên phân tích lỗi
**Mô tả:** Cài đặt hướng cải tiến được ưu tiên nhất từ T29. Ví dụ: thêm từ khóa hoặc tín hiệu, chuẩn hóa bỏ dấu làm đặc trưng phụ, điều chỉnh class weight, tăng `max_len`. Có run MLflow trước và sau. Chỉ promote nếu tốt hơn trên val.

**Acceptance criteria:**
- [ ] Có 2 run MLflow để so sánh (trước/sau), cùng split và cùng seed
- [ ] `reports/error_analysis.md` có mục "Iteration 1": thay đổi gì, kết quả ra sao (kể cả khi không cải thiện)
- [ ] Nếu promote: deploy qua tag và cập nhật ADR 0002

**Verification:** `make train-baseline` hoặc `make train-phobert`, rồi `make evaluate`. So sánh hai run trên MLflow UI.

**Dependencies:** T29
**Files:** tùy hướng cải tiến (≤ 4 file trong `src/` + `configs/`), `reports/error_analysis.md`
**Scope:** M

### T31: Bộ behavioral tests
**Mô tả:** Bộ test `@pytest.mark.slow` chạy trên model production:
- invariance: cặp có dấu và không dấu cho cùng nhãn
- directional: thêm link lạ vào tin → xác suất tăng
- ca tối thiểu: OTP ngân hàng hợp lệ → legit, "tài khoản bị khóa + link lạ" → fraud

Tin trong test tự viết.

**Acceptance criteria:**
- [ ] Có ít nhất 20 ca kiểm tra. `make test-fast` không chạy bộ này
- [ ] Ca nào fail thì ghi vào `reports/error_analysis.md`. Không xóa test để cho qua
- [ ] Có target `make test-behavioral` để chạy trước mỗi lần promote

**Verification:** `uv run pytest -m slow tests/behavioral -q`

**Dependencies:** T28
**Files:** `tests/behavioral/test_model_behavior.py`, `pyproject.toml`, `Makefile`
**Scope:** S

### T32: Sơ đồ kiến trúc + ADR
**Mô tả:** `docs/architecture.md` có sơ đồ Mermaid gồm luồng dữ liệu → DVC → train → MLflow → promote → image → VPS → monitoring, và luồng request. Bổ sung ADR để có tổng cộng ít nhất 3, ví dụ: 0003 VPS + Compose thay vì K8s, 0004 ONNX thay vì PyTorch serving, 0005 quy tắc khử trùng.

**Acceptance criteria:**
- [ ] Sơ đồ Mermaid hiển thị đúng trên GitHub
- [ ] Có ít nhất 3 ADR theo cùng một format (Context, Decision, Consequences)
- [ ] Viết bằng tiếng Anh

**Verification:** Xem trên GitHub (preview Mermaid)

**Dependencies:** T28
**Files:** `docs/architecture.md`, `docs/decisions/0003-*.md`, `docs/decisions/0004-*.md`, `docs/decisions/0005-*.md`
**Scope:** M

### T33: README tiếng Anh + kiểm tra tái lập trên máy sạch
**Mô tả:** README gồm: mục đích, link demo, badge CI, sơ đồ kiến trúc, bảng kết quả (test khử trùng kèm CI, test gốc để tham khảo), ảnh chụp demo và Grafana, hướng dẫn tái lập ≤ 5 lệnh, giới hạn đã biết, tóm tắt tiếng Việt. Kiểm tra tái lập trên máy sạch (container `python:3.11` mới hoặc Codespace).

**Acceptance criteria:**
- [ ] Trên máy sạch: `git clone` → `make setup` → `make reproduce` ra metrics baseline lệch ≤ 0,005 so với `reports/metrics.json`
- [ ] README có đủ các mục ở spec §10 "Toàn dự án"
- [ ] Mọi mục trong spec §10 đã được tick (rà theo checklist)

**Verification:** Chạy tái lập trong `docker run -it python:3.11` mới, rà lại spec §10.

**Dependencies:** T29–T32
**Files:** `README.md`, `docs/images/*`
**Scope:** S

## ✅ Checkpoint cuối: Complete
- [ ] Mọi tiêu chí trong spec §10 đã đạt
- [ ] CI xanh, demo công khai chạy, dashboard có dữ liệu
- [ ] Tag `v1.0.0` → review cuối với người dùng
