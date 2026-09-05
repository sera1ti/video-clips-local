.PHONY: help install dev test lint docker-up docker-down docker-gpu clean

help:
	@echo "video-clips-local commands:"
	@echo "  make install     - Install Python and Node dependencies"
	@echo "  make dev         - Run API, worker, and web in dev mode"
	@echo "  make test        - Run all tests"
	@echo "  make lint        - Run linters"
	@echo "  make docker-up   - Start with Docker Compose (CPU)"
	@echo "  make docker-gpu  - Start with Docker Compose (NVIDIA GPU)"
	@echo "  make docker-down - Stop Docker Compose"
	@echo "  make clean       - Remove caches and temp files"

install:
	cd apps/api && pip install -r requirements.txt -r requirements-dev.txt
	cd apps/web && npm install

dev:
	@echo "Start API: cd apps/api && uvicorn app.main:app --reload --host 0.0.0.0 --port 8000"
	@echo "Start worker: cd apps/api && celery -A app.workers.tasks worker --loglevel=info"
	@echo "Start web: cd apps/web && npm run dev"

test:
	cd apps/api && python -m pytest ../../tests -v

lint:
	cd apps/api && python -m ruff check app ../../tests
	cd apps/api && python -m ruff format --check app ../../tests

docker-up:
	docker compose up --build

docker-gpu:
	docker compose --profile gpu up --build

docker-down:
	docker compose down

clean:
	find . -type d -name __pycache__ -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name .pytest_cache -exec rm -rf {} + 2>/dev/null || true
	rm -rf apps/web/node_modules/.vite 2>/dev/null || true
