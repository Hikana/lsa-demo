"""選課系統的加選服務（示範用）。

一次加選分三步，每一步是一個 span：
    查課程 → 檢查衝堂 → 寫入

埋了一個問題：「檢查衝堂」要跟已選的每一門課比對，
已選 20 門以上的同學會慢到約 3 秒。
"""

import logging
import random
import time

from flask import Flask, jsonify, request
from opentelemetry import metrics, trace
from opentelemetry._logs import set_logger_provider
from opentelemetry.exporter.otlp.proto.http._log_exporter import OTLPLogExporter
from opentelemetry.exporter.otlp.proto.http.metric_exporter import OTLPMetricExporter
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.sdk._logs import LoggerProvider, LoggingHandler
from opentelemetry.sdk._logs.export import BatchLogRecordProcessor
from opentelemetry.sdk.metrics import MeterProvider
from opentelemetry.sdk.metrics.export import PeriodicExportingMetricReader
from opentelemetry.sdk.metrics.view import ExplicitBucketHistogramAggregation, View
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor

# ---------- OpenTelemetry 設定：traces、metrics、logs 都送到 lgtm ----------
# 送去哪裡由環境變數 OTEL_EXPORTER_OTLP_ENDPOINT 決定（見 compose.yaml）

resource = Resource.create({"service.name": "enroll-service"})

trace.set_tracer_provider(TracerProvider(resource=resource))
trace.get_tracer_provider().add_span_processor(BatchSpanProcessor(OTLPSpanExporter()))
tracer = trace.get_tracer("enroll")

metrics.set_meter_provider(
    MeterProvider(
        resource=resource,
        # 每 5 秒送一次（預設 60 秒），示範時圖表才會馬上動
        metric_readers=[PeriodicExportingMetricReader(OTLPMetricExporter(), export_interval_millis=5000)],
        views=[
            View(
                instrument_name="enroll.duration",
                aggregation=ExplicitBucketHistogramAggregation([0.1, 0.25, 0.5, 1, 2, 2.5, 3, 3.5, 4, 5]),
            )
        ],
    )
)
enroll_duration = metrics.get_meter("enroll").create_histogram(
    "enroll.duration", unit="s", description="一次加選花多久"
)

logger_provider = LoggerProvider(resource=resource)
logger_provider.add_log_record_processor(BatchLogRecordProcessor(OTLPLogExporter()))
set_logger_provider(logger_provider)

log = logging.getLogger("enroll")
log.setLevel(logging.INFO)
log.addHandler(LoggingHandler(logger_provider=logger_provider))  # 送到 Loki，自動帶 trace ID
log.addHandler(logging.StreamHandler())  # 同時印在 docker logs
logging.getLogger("werkzeug").setLevel(logging.WARNING)  # 不印 Flask 自己的存取紀錄

# ---------- 假資料庫 ----------

COURSES = ["計算機概論", "資料結構", "作業系統", "計算機網路", "資料庫系統"]

# 學號 → 已選課程數。s0001–s0900 已選 3–8 門；s0901–s1000 已選 20–30 門
_rng = random.Random(42)
ENROLLED = {f"s{i:04d}": (_rng.randint(3, 8) if i <= 900 else _rng.randint(20, 30)) for i in range(1, 1001)}

# ---------- 加選 ----------

app = Flask(__name__)


@app.post("/enroll")
def enroll():
    start = time.time()
    student = request.json["student_id"]
    course = request.json["course"]

    with tracer.start_as_current_span("POST /enroll", kind=trace.SpanKind.SERVER) as root:
        trace_id = format(root.get_span_context().trace_id, "032x")
        enrolled = ENROLLED.get(student, 5)
        root.set_attribute("student.id", student)
        root.set_attribute("course.name", course)
        root.set_attribute("student.enrolled_count", enrolled)

        with tracer.start_as_current_span("查課程"):
            time.sleep(random.uniform(0.03, 0.06))

        with tracer.start_as_current_span("檢查衝堂") as span:
            span.set_attribute("student.enrolled_count", enrolled)
            # 跟已選的每一門課比對時間。已選太多門時，這裡的寫法會慢到約 3 秒
            delay = 0.01 * enrolled
            if enrolled >= 20:
                delay += random.uniform(2.6, 3.0)
            time.sleep(delay)

        # 結果跟已選幾門課無關：額滿、衝堂都是隨機的
        result = random.choices(["success", "full", "conflict"], weights=[80, 10, 10])[0]

        with tracer.start_as_current_span("寫入"):
            if result == "success":
                time.sleep(random.uniform(0.04, 0.08))

        root.set_attribute("enroll.result", result)
        elapsed = time.time() - start
        log.info(
            "trace_id=%s 加選 student=%s course=%s result=%s enrolled=%d duration=%.2fs",
            trace_id, student, course, result, enrolled, elapsed,
        )

    # metrics 的標籤只有課程和結果（刻意不放已選課程數）
    enroll_duration.record(elapsed, {"course": course, "result": result})
    return jsonify(result=result, trace_id=trace_id)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8000, threaded=True)
