FROM python:3.12.12-slim-bookworm
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py loadgen.py ./
ENV PYTHONUNBUFFERED=1
CMD ["python", "app.py"]
