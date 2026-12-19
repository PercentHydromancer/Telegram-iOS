FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 DWEL_DB=/data/dwel.db
WORKDIR /app
COPY requirements.txt .
RUN --mount=type=secret,id=ca if [ -f /run/secrets/ca ]; then export PIP_CERT=/run/secrets/ca; fi; pip install --no-cache-dir -r requirements.txt && mkdir /data && chown 10001:10001 /data
COPY --chmod=0644 bot.py server.py database.py Gifts.json ./
USER 10001:10001
CMD ["python","-m","uvicorn","server:app","--host","0.0.0.0","--port","8765","--workers","1","--no-access-log"]
