# Implementation Plan: Hệ thống phát hiện SMS lừa đảo tiếng Việt — V1

Source spec: `spec/SPEC.md` (approved 2026-12-21) · Capability map: `spec/capability-map.md`
Status: approved (2026-12-21)
Task list chi tiết: `tasks/todo.md`

## Overview

Dự án làm trong 6 tuần, một người. Thứ tự làm là **một lát cắt đầu-cuối với baseline trước**: dữ liệu → TF-IDF+LR → API → Docker → VPS có HTTPS. Mục tiêu là **có link demo công khai vào cuối tuần 3**. Sau đó lần lượt thêm monitoring, rồi thay model bằng PhoBERT qua cùng interface `Predictor`. Tuần cuối dành cho phân tích lỗi, một vòng cải tiến và hoàn thiện README.

Làm theo thứ tự này thì phần hệ thống (điểm nhấn theo intent) luôn chạy được. Nếu PhoBERT gặp trục trặc, ta vẫn có sản phẩm hoàn chỉnh với baseline.

## Architecture Decisions

- **Đầu-cuối trước, tối ưu sau.** Baseline LR là model production đầu tiên. PhoBERT chỉ thay vào khi đạt cả ngưỡng chất lượng lẫn ngưỡng độ trễ (spec §2.6).
- **Spike độ trễ PhoBERT ngay tuần 1** (Task 7): xuất PhoBERT chưa fine-tune sang ONNX int8 và đo trên CPU 2 nhân. Mục đích là biết sớm hướng PhoBERT có khả thi trên droplet hay không, tránh phát hiện ra ở tuần 5.
- **Interface là ranh giới giữa các module.** Schema Parquet, `model_card.json`, Protocol `Predictor` và schema API (spec §6) được code ngay trong task đầu tiên chạm tới chúng. Các task sau chỉ dùng lại, không tự định nghĩa lại.
- **DVC pipeline gồm 3 stage `prepare → train_baseline → evaluate`.** PhoBERT train ngoài DVC (trên GPU hoặc Kaggle), log lên MLflow. Artifact ONNX được `dvc add` vào `models/phobert/`.
- **Hạ tầng dựng tay một lần rồi mới tự động hóa.** Deploy tay lên VPS (Task 17) trước, sau đó mới viết CD (Task 18). Như vậy lỗi hạ tầng và lỗi pipeline không bị lẫn vào nhau.
- **Thời gian GPU chạy song song với việc khác.** Trong lúc PhoBERT train trên Kaggle/Colab (tuần 4), ta làm monitoring.

## Dependency Graph

```
T1 scaffold ──┬── T2 CI skeleton
              └── T3 load+normalize ── T4 dedup+split+validate ── T5 prepare stage (DVC)
                                                                     │
        T7 spike latency PhoBERT (độc lập, chỉ cần T1)               ├── T6 EDA
                                                                     │
T8 signals ─────────────────────────────┐                            │
T9 threshold+train LR (MLflow) ─────────┼── T10 evaluate stage ──┬── T11 LightGBM
                                        │                        │
                                        └── T12 Predictor+explain+promote ── T13 API ── T14 demo page
                                                                                   │
                                     T15 Docker ── T16 CI đầy đủ                   │
                                         │                                         │
                    T17 hạ tầng cloud ── T18 deploy tay prod ── T19 CD ── T20 latency bench
                                                                   │
                                  T21 log+metrics ── T22 Prometheus/Grafana ── T23 drift sim
                                                                   │
        T24 tách từ ── T25 train PhoBERT ── T26 ONNX export ── T27 ONNX predictor+occlusion ── T28 chọn model+deploy
                                                                                                    │
                          T29 error analysis ── T30 vòng cải tiến ── T31 behavioral tests ── T32 docs/ADR ── T33 README+reproduce
```

## Timeline (6 tuần, bắt đầu 2026-12-22)

| Tuần | Phase | Tasks | Kết quả cuối tuần |
|---|---|---|---|
| 1 (22–28/12) | 1. Foundation + dữ liệu | T1–T7 | `make data` chạy được, CI xanh, có số liệu spike độ trễ |
| 2 (29/12–04/01) | 2. Baseline đầu-cuối (local) | T8–T14 | Demo baseline chạy ở localhost, metrics baseline nằm trên MLflow |
| 3 (05–11/01) | 3. Platform | T15–T20 | **Link HTTPS công khai** với baseline, CD khi push tag |
| 4 (12–18/01) | 4. Monitoring (∥ bắt đầu train PhoBERT) | T21–T25 | Dashboard Grafana, mô phỏng drift, PhoBERT đã fine-tune xong |
| 5 (19–25/01) | 5. PhoBERT vào production | T26–T28 | ONNX predictor, ADR chọn model, deploy model đã chọn |
| 6 (26/01–01/02) | 6. Lặp lại + hoàn thiện | T29–T33 | Error analysis, một vòng cải tiến, README hoàn chỉnh, tái lập trên máy sạch |

Phần dự phòng: tuần 6 có khoảng 1,5 ngày trống. Nếu trễ, cắt theo thứ tự sau: T31 → giảm T30 → T11 chỉ chạy một cấu hình mặc định.

## Task List

### Phase 1: Foundation + dữ liệu (tuần 1)
- [x] T1: Scaffold repo (uv, ruff, mypy, pytest, Makefile, pre-commit + detect-secrets)
- [x] T2: CI skeleton trên GitHub Actions (lint + test). Cần **Ask first**: tạo repo public và push
- [ ] T3: Nạp CSV và chuẩn hóa văn bản (TDD)
- [ ] T4: Khử trùng, chia validation, kiểm tra schema (TDD)
- [ ] T5: DVC stage `prepare` + báo cáo chất lượng dữ liệu
- [ ] T6: Notebook EDA
- [ ] T7: Spike đo độ trễ PhoBERT ONNX int8 trên CPU

### Checkpoint 1: Foundation
- [ ] `make lint test` xanh ở local và trên CI
- [ ] `make data` sinh 3 file Parquet, các bất biến khử trùng đã được test
- [ ] Spike T7 có số liệu và kết luận hướng PhoBERT khả thi hay không → review với người dùng

### Phase 2: Baseline đầu-cuối ở local (tuần 2)
- [ ] T8: Trích tín hiệu theo luật (URL, số điện thoại, từ khóa) (TDD)
- [ ] T9: Chọn ngưỡng + train TF-IDF+LR, log lên MLflow
- [ ] T10: DVC stage `evaluate` (metrics.json, bootstrap CI, test khử trùng và test gốc)
- [ ] T11: Baseline LightGBM
- [ ] T12: Protocol `Predictor` + baseline predictor + giải thích + `make promote`
- [ ] T13: FastAPI `/v1/predict`, `/health`
- [ ] T14: Trang demo tĩnh

### Checkpoint 2: Baseline đầu-cuối
- [ ] `make reproduce` (dùng cache local) ra cùng metrics
- [ ] Dán tin vào demo ở localhost → thấy xác suất, nhãn và phần tô sáng
- [ ] So số liệu baseline với ngưỡng 0,95/0,93 → review với người dùng

### Phase 3: Platform (tuần 3)
- [ ] T15: Dockerfile API + compose local
- [ ] T16: CI đầy đủ (integration test, coverage ≥ 80%, build Docker)
- [ ] T17: Dựng hạ tầng cloud (droplet, Spaces, tên miền, DVC remotes). Cần **Ask first**: tốn credit
- [ ] T18: Compose production (Caddy, MLflow có basic auth), deploy tay
- [ ] T19: CD `deploy.yml` (GHCR + SSH + smoke test)
- [ ] T20: Script đo độ trễ + đo trên production

### Checkpoint 3: Demo công khai
- [ ] Link HTTPS công khai trả kết quả. p95 end-to-end < 1 giây
- [ ] Push tag `v0.1.0` → deploy tự động, smoke test xanh
- [ ] `dvc pull -r public` chạy được mà không cần key → review với người dùng

### Phase 4: Monitoring (tuần 4, song song với T24–T25)
- [ ] T21: Log dự đoán JSONL + metric Prometheus trong API
- [ ] T22: Prometheus + Grafana provisioning + dashboard
- [ ] T23: Mô phỏng drift + báo cáo Evidently
- [ ] T24: Tách từ + chuẩn bị dữ liệu cho PhoBERT (TDD)
- [ ] T25: Script fine-tune PhoBERT + chạy train

### Checkpoint 4: Monitoring + PhoBERT đã train
- [ ] Dashboard hiển thị QPS, độ trễ, phân phối xác suất. Drift mô phỏng nhìn thấy được trên dashboard
- [ ] Run PhoBERT có trên MLflow, có metric trên validation → review

### Phase 5: PhoBERT vào production (tuần 5)
- [ ] T26: Xuất ONNX int8 + test parity với PyTorch
- [ ] T27: `OnnxPhobertPredictor` + giải thích bằng occlusion (chỉ khi dự đoán lừa đảo)
- [ ] T28: So sánh model, viết ADR chọn model, promote và deploy

### Checkpoint 5: Model production cuối cùng
- [ ] Model production đạt recall ≥ 0,95 và F1 ≥ 0,93 trên test khử trùng
- [ ] p95 server < 300 ms trên droplet → review

### Phase 6: Lặp lại + hoàn thiện (tuần 6)
- [ ] T29: Phân tích lỗi (notebook + `reports/error_analysis.md`)
- [ ] T30: Một vòng cải tiến dựa trên phân tích lỗi
- [ ] T31: Bộ behavioral tests (`@slow`)
- [ ] T32: `docs/architecture.md` (Mermaid) + ≥ 3 ADR
- [ ] T33: README tiếng Anh + ảnh chụp + kiểm tra tái lập trên máy sạch

### Checkpoint: Complete
- [ ] Mọi mục trong spec §10 đều được tick
- [ ] CI xanh, demo chạy, dashboard có dữ liệu, README hoàn chỉnh

## Risks and Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| PhoBERT trên CPU 2 vCPU không đạt p95 < 300 ms | High | Spike T7 ở tuần 1. Các hướng dự phòng: int8, `max_len` 96, giới hạn số thread, PhoBERT với ít layer hơn. Phương án cuối: deploy baseline và ghi ADR (spec §13) |
| Test khử trùng chỉ có khoảng 113 tin lừa đảo, mỗi tin bị bỏ sót làm recall giảm khoảng 0,9 điểm, nên số liệu dao động | Med | Báo cáo bootstrap CI. Chọn ngưỡng trên validation với một chút dư (ví dụ nhắm recall 0,96) |
| Baseline không đạt 0,95/0,93 | Med | Không chặn tiến độ: Phase 2–4 vẫn làm với baseline. PhoBERT và T30 là cơ hội để đạt ngưỡng |
| GPU 4GB hết bộ nhớ khi fine-tune | Med | fp16, batch 8–16 + gradient accumulation, `max_len` 128. Dự phòng bằng Kaggle T4/P100 |
| underthesea chậm, làm tăng độ trễ serving | Med | Đo riêng thời gian tách từ trong T7/T24. Nếu chậm thì thử pyvi (Ask first: thêm dependency) |
| Ưu đãi Student Pack (tên miền, credit) đã thay đổi | Low | Kiểm tra trong T17. Dự phòng bằng DuckDNS và droplet nhỏ hơn |
| Lộ secret khi repo public | High | detect-secrets ngay từ T1, secret chỉ nằm trong GitHub Secrets và `.env`. CI chạy pre-commit |
| Image Docker > 1,5 GB vì có PyTorch | Med | Image serving chỉ cài onnxruntime + tokenizer, không cài torch. Tách extras `train` và `serve` trong `pyproject.toml` |

## Parallelization

- **An toàn để chạy song song:** T6 (EDA) và T7 (spike) với T3–T5. T11 (LightGBM) với T12–T14. T24–T25 (PhoBERT) với T21–T23 (monitoring). T32 với T29–T30.
- **Phải tuần tự:** T3 → T4 → T5 (schema dữ liệu). T12 → T13 (interface `Predictor`). T17 → T18 → T19 (hạ tầng).
- **Cần định nghĩa trước:** interface ở spec §6 được code trong T4 (Parquet) và T12 (`Predictor`, `model_card`). Các task sau không được tự đổi interface khi chưa cập nhật spec.

## Open Questions

- Không có câu hỏi chặn. Hai task cần xin phép trước khi làm: T2 (tạo repo public và push) và T17 (tạo tài nguyên tốn credit).
