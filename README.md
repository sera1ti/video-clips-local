# Video Clips Local

Local web application that accepts public video URLs (YouTube, VK, Rutube, and more), downloads videos via **yt-dlp**, transcribes speech locally with **faster-whisper**, finds the best semantic fragments using a deterministic Python algorithm, and generates short MP4 clips with SRT/ASS subtitles.

**No paid APIs.** All ML runs locally on your machine.

## Features

- URL validation with security checks (no localhost, private IPs, file://, playlists)
- Video metadata preview (title, duration, thumbnail)
- Local speech-to-text with word-level timestamps
- Deterministic clip scoring (speech rate, key phrases, pauses, sentence boundaries)
- MP4 rendering in 16:9, 1:1, or 9:16 aspect ratios
- SRT and ASS subtitle generation
- Optional face-aware crop (OpenCV)
- Progress tracking with step indicators
- Manual clip boundary editing and re-render
- Individual clip download and ZIP export
- Dark-themed React UI

## Stack

| Layer | Technology |
|-------|-----------|
| Backend | Python 3.11, FastAPI, Pydantic, SQLAlchemy, SQLite |
| Worker | Celery + Redis |
| Frontend | React, TypeScript, Vite, Tailwind CSS |
| Download | yt-dlp |
| Video | FFmpeg / FFprobe |
| STT | faster-whisper |
| Optional | OpenCV (face crop) |
| Deploy | Docker Compose |

## Quick Start (Docker)

```bash
git clone <repo-url> video-clips-local
cd video-clips-local
cp .env.example .env
docker compose up --build
```

Open **http://localhost:15173** (web) and **http://localhost:18000/api/health** (API).

Host ports are `WEB_PORT=15173` and `API_PORT=18000` because **8000** and **6379** are commonly occupied. Redis is not published to the host; containers use the internal Docker network. Override ports in `.env` if needed.

### NVIDIA GPU profile

For faster transcription with CUDA:

```bash
docker compose --profile gpu up --build
```

Set in `.env`:

```env
WHISPER_DEVICE=cuda
WHISPER_COMPUTE_TYPE=float16
WHISPER_MODEL=medium
```

## Manual Setup

### Linux

```bash
# System dependencies
sudo apt update
sudo apt install -y python3.11 python3.11-venv ffmpeg redis-server

# Project
cd video-clips-local
python3.11 -m venv .venv
source .venv/bin/activate
pip install -r apps/api/requirements.txt -r apps/api/requirements-dev.txt

cp .env.example .env
mkdir -p data/downloads data/clips data/temp

# Terminal 1 — Redis
redis-server

# Terminal 2 — API
cd apps/api
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

# Terminal 3 — Celery worker
cd apps/api
celery -A app.workers.tasks worker --loglevel=info

# Terminal 4 — Frontend
cd apps/web
npm install
npm run dev
```

### Windows

```powershell
# Install Python 3.11, FFmpeg, and Redis (via Chocolatey or installers)
choco install python311 ffmpeg redis-64

cd video-clips-local
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r apps/api/requirements.txt -r apps/api/requirements-dev.txt

copy .env.example .env
mkdir data\downloads, data\clips, data\temp

# Start Redis (or use Docker: docker run -p 6379:6379 redis:7-alpine)

# Terminal 1 — API
cd apps\api
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

# Terminal 2 — Worker
cd apps\api
celery -A app.workers.tasks worker --loglevel=info --pool=solo

# Terminal 3 — Frontend
cd apps\web
npm install
npm run dev
```

> On Windows, Celery requires `--pool=solo` for local development.

## Configuration

All settings are controlled via environment variables (see `.env.example`):

| Variable | Default | Description |
|----------|---------|-------------|
| `WHISPER_MODEL` | `small` | faster-whisper model size |
| `WHISPER_DEVICE` | `cpu` | `cpu` or `cuda` |
| `WHISPER_COMPUTE_TYPE` | `int8` | Compute type for Whisper |
| `MAX_VIDEO_DURATION_SECONDS` | `18000` | Max video length (5 hours) |
| `MAX_FILE_SIZE_MB` | `2048` | Max download size |
| `MIN_CLIP_DURATION` | `15` | Min clip length (seconds) |
| `MAX_CLIP_DURATION` | `90` | Max clip length (seconds) |
| `MAX_CLIPS` | `50` | Max clips per project |
| `CLIPS_PER_HOUR` | `10` | Suggested clips density for long videos |
| `DEFAULT_ASPECT_RATIO` | `9:16` | Default output format |

### Provider Configuration

| Variable | Default | Description |
|----------|---------|-------------|
| `LOCAL_ONLY` | `true` | Block all external API providers |
| `TRANSCRIPTION_PROVIDER` | `local_whisper` | `local_whisper`, `assemblyai`, `deepgram`, `openai` |
| `CLIP_ANALYSIS_PROVIDER` | `auto` | `auto`, `local`, `openai`, `gemini`. `auto` uses Polza/OpenAI when `OPENAI_API_KEY` is set, else local |
| `STORAGE_PROVIDER` | `local` | `local`, `r2` |
| `OPENAI_BASE_URL` | _(empty)_ | OpenAI-compatible gateway. Example PolzaAI: `https://polza.ai/api/v1` |

When `LOCAL_ONLY=false`, configure the corresponding API keys:

```env
TRANSCRIPTION_PROVIDER=local_whisper
CLIP_ANALYSIS_PROVIDER=auto
STORAGE_PROVIDER=local

# With OPENAI_API_KEY set → Polza/OpenAI (Gemini model via gateway)
# Without key → local heuristics automatically (no crash)
OPENAI_API_KEY=your_key
OPENAI_CLIP_MODEL=gpt-4o-mini

# Or PolzaAI (Gemini / other models via OpenAI-compatible API)
# OPENAI_BASE_URL=https://polza.ai/api/v1
# OPENAI_API_KEY=sk-polza-...
# OPENAI_CLIP_MODEL=google/gemini-2.0-flash

# Or direct Google Gemini (same sports-highlight prompt as OpenAI/Polza)
# CLIP_ANALYSIS_PROVIDER=gemini
# GEMINI_API_KEY=your_google_ai_studio_key
# GEMINI_CLIP_MODEL=gemini-2.0-flash
```

If an external clip analysis call fails at runtime, the worker retries with **local** scoring so the project can finish.

Clip analysis providers receive **text segments with timestamps only** — never the video file.
Local scoring and the shared LLM prompt prioritize dunks, big plays, fights, and crowd eruptions.

### Media retention

Projects and their files (`data/downloads`, `data/clips`) are deleted **after processing finishes**, not while a job is still running.

| Video length | Default retention |
|--------------|-------------------|
| Under 1 hour | 1 hour after last update |
| 1 hour or longer | 6 hours after last update |

| Variable | Default | Description |
|----------|---------|-------------|
| `MEDIA_RETENTION_SECONDS` | `3600` | Retention for short videos (set `0` to disable all cleanup) |
| `MEDIA_RETENTION_LONG_SECONDS` | `21600` | Retention for videos ≥ 1 hour |
| `LONG_VIDEO_DURATION_SECONDS` | `3600` | Threshold for the long-video window |
| `MEDIA_CLEANUP_INTERVAL_SECONDS` | `300` | How often Celery Beat runs cleanup |

Requires the `beat` service (included in `docker compose up`).

## Project Structure

```
video-clips-local/
├── apps/
│   ├── api/                 # FastAPI backend + Celery worker
│   │   └── app/
│   │       ├── api/         # REST routes
│   │       ├── models/      # SQLAlchemy models
│   │       ├── schemas/     # Pydantic schemas
│   │       ├── providers/   # Transcription, clip analysis, storage providers
│   │       ├── services/    # Business logic
│   │       └── workers/     # Celery tasks
│   └── web/                 # React frontend
├── data/                    # Downloads, clips, DB (gitignored)
├── tests/                   # Unit + integration tests
├── docker-compose.yml
├── Makefile
└── README.md
```

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/health` | Health check |
| POST | `/api/projects/validate` | Validate URL, get metadata |
| POST | `/api/projects` | Create project, start processing |
| GET | `/api/projects` | List projects |
| GET | `/api/projects/{id}` | Get project with clips |
| GET | `/api/jobs/{id}/status` | Processing status |
| PATCH | `/api/clips/{id}` | Update clip boundaries |
| GET | `/api/clips/{id}/download` | Download clip MP4 |
| GET | `/api/clips/project/{id}/download-all` | Download all as ZIP |

## Testing

```bash
make test
# or
cd apps/api && python -m pytest ../../tests -v
```

## Security

- Only `http`/`https` URLs accepted
- Localhost, private IPs, and `file://` blocked
- No shell injection — all subprocess calls use `shell=False`
- UUID project IDs
- Duration and file size limits enforced
- Playlists rejected
- Structured JSON logging

## License

MIT
