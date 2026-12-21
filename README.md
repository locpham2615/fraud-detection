# Vietnamese Fraud SMS Detection

[![CI](https://github.com/locpham2615/fraud-detection/actions/workflows/ci.yml/badge.svg)](https://github.com/locpham2615/fraud-detection/actions/workflows/ci.yml)

End-to-end ML system that flags fraudulent Vietnamese SMS messages, from EDA to a monitored public deployment.

> Work in progress. See [`spec/SPEC.md`](spec/SPEC.md) for the specification and [`tasks/plan.md`](tasks/plan.md) for the roadmap.

## Development

```bash
make setup   # create .venv (Python 3.11) and install pre-commit hooks
make lint    # ruff + mypy
make test    # pytest with coverage
```
