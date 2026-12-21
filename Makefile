.DEFAULT_GOAL := help
.PHONY: help setup lint format test test-fast

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-14s %s\n", $$1, $$2}'

setup: ## Create .venv (Python 3.11) and install git hooks
	uv sync --all-extras
	uv run pre-commit install

lint: ## Ruff lint + format check, mypy on src/
	uv run ruff check .
	uv run ruff format --check .
	uv run mypy src

format: ## Auto-fix lint issues and format
	uv run ruff check --fix .
	uv run ruff format .

test: ## Full test suite with coverage
	uv run pytest -q --cov=src --cov-report=term-missing

test-fast: ## Tests excluding @slow
	uv run pytest -q -m "not slow"
