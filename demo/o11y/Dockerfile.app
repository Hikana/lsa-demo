# 講師示範用：和學生的 app/Dockerfile 一樣，再加上 OpenTelemetry。
# build context 是 ./app（見 compose.override.yaml），所以 requirements.txt 與程式碼直接 COPY。
FROM public.ecr.aws/docker/library/python:3.12-slim
WORKDIR /app
COPY requirements.txt .
# otel 套件版本要和 requirements.txt 釘的 opentelemetry-api==1.27.0 同一組（sdk 1.27.0 / instrumentation 0.48b0）
# instrumentation 0.48b0 的 opentelemetry-instrument 會 import pkg_resources，slim image 沒有 setuptools，要自己裝
RUN pip install --no-cache-dir -r requirements.txt \
    setuptools==75.8.0 \
    opentelemetry-sdk==1.27.0 \
    opentelemetry-exporter-otlp==1.27.0 \
    opentelemetry-distro==0.48b0 \
    opentelemetry-instrumentation-flask==0.48b0
COPY app.py enroll_rules.py ./
EXPOSE 8000
CMD ["opentelemetry-instrument", "gunicorn", "--workers", "1", "--threads", "64", "--bind", "0.0.0.0:8000", "app:app"]
