FROM public.ecr.aws/docker/library/python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py enroll_rules.py ./
EXPOSE 8000
CMD ["gunicorn", "--workers", "1", "--threads", "64", "--bind", "0.0.0.0:8000", "app:app"]
