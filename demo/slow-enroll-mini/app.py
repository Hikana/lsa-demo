import logging, random, threading, time
from opentelemetry import trace, metrics

logging.basicConfig(level=logging.INFO)
tracer = trace.get_tracer("enroll")
duration = metrics.get_meter("enroll").create_histogram(
    "enroll.duration", unit="s", explicit_bucket_boundaries_advisory=[0.1, 0.25, 0.5, 1, 2, 3, 4])

COURSES = ["微積分", "會計學", "統計學", "程式設計", "經濟學"]


def enroll():
    course = random.choice(COURSES)
    enrolled = random.randint(20, 30) if random.random() < 0.1 else random.randint(3, 8)  # 已選幾門
    start = time.time()
    with tracer.start_as_current_span("加選") as span:
        span.set_attribute("course", course)
        span.set_attribute("enrolled_count", enrolled)
        with tracer.start_as_current_span("查課程"):
            time.sleep(0.05)
        with tracer.start_as_current_span("檢查衝堂"):
            time.sleep(3 if enrolled >= 20 else 0.05)  # ← 真相：已選 20 門以上就慢 3 秒
        logging.info("加選 course=%s enrolled=%d", course, enrolled)
    duration.record(time.time() - start, {"course": course})


while True:  # 每秒 5 個加選請求
    threading.Thread(target=enroll).start()
    time.sleep(0.2)
