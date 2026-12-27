# Hardened Python image: non-root, no core dumps, no access logs.
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN useradd --create-home --shell /usr/sbin/nologin appuser

WORKDIR /app

COPY requirements.lock.txt ./
RUN pip install --no-cache-dir -r requirements.lock.txt

COPY app/ ./app/
RUN chown -R appuser:appuser /app

USER appuser

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')" || exit 1

# ulimit -c 0 disables core dumps; --no-access-log keeps payloads out of logs.
CMD ["sh", "-c", "ulimit -c 0 && exec python -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --no-access-log"]
