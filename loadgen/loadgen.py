"""模擬「早上九點開放選課」的流量：平常很少人，九點一到湧入大量請求。"""
import os
import random
import signal
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

# loadgen 是獨立的容器，不能 import app/ 的程式，課程清單在這裡另外寫一份
POPULAR_COURSE = "GE101"
OTHER_COURSES = ["IM201", "IM305", "CS110", "MG220"]
COURSES = [POPULAR_COURSE] + OTHER_COURSES

POPULAR_RATIO = 0.6  # 約 60% 的請求選熱門課
GROUP_A_RATIO = 0.3  # 約 30% 的學號屬於較早入學的 A 群（s108、s109 開頭）
GROUP_A_PREFIXES = ["s108", "s109"]
GROUP_B_PREFIXES = ["s110", "s111", "s112", "s113", "s114"]

REPORT_INTERVAL_S = 10


def pick_request(rng):
    """回傳 (course_id, student_id)。"""
    if rng.random() < POPULAR_RATIO:
        course = POPULAR_COURSE
    else:
        course = rng.choice(OTHER_COURSES)
    prefixes = GROUP_A_PREFIXES if rng.random() < GROUP_A_RATIO else GROUP_B_PREFIXES
    student = rng.choice(prefixes) + "%06d" % rng.randrange(1_000_000)
    return course, student


def rate_at(t, baseline, peak, peak_start, peak_duration):
    """時間 t（秒）應有的每秒請求數；尖峰結束後回到 baseline。"""
    if peak_start <= t < peak_start + peak_duration:
        return peak
    return baseline


class Stats:
    def __init__(self):
        self._lock = threading.Lock()
        self.ok = 0
        self.failed = 0

    def record(self, ok):
        with self._lock:
            if ok:
                self.ok += 1
            else:
                self.failed += 1

    def snapshot(self):
        with self._lock:
            return self.ok, self.failed


def send_one(target, rng, stats):
    course, student = pick_request(rng)
    data = urllib.parse.urlencode({"course_id": course, "student_id": student}).encode()
    try:
        # 4xx（例如課號不存在）也算「有回應」；5xx、連不上或逾時才算失敗
        with urllib.request.urlopen(target + "/enroll", data=data, timeout=30) as resp:
            resp.read()
        stats.record(True)
    except urllib.error.HTTPError as e:
        stats.record(e.code < 500)
    except Exception:
        # app 被停掉時會連線失敗，不能讓 loadgen 跟著當掉
        stats.record(False)


def _exit_now(signum, frame):
    # 容器裡的 PID 1 預設不理 SIGTERM，docker compose down 會等 10 秒才強制結束；
    # 收到就直接離開，不等還在路上的請求
    print("收到結束訊號，loadgen 停止", flush=True)
    os._exit(0)


def main():
    signal.signal(signal.SIGTERM, _exit_now)
    signal.signal(signal.SIGINT, _exit_now)
    target = os.environ.get("TARGET", "http://app:8000")
    baseline = float(os.environ.get("BASELINE_RPS", "2"))
    peak = float(os.environ.get("PEAK_RPS", "50"))
    peak_start = float(os.environ.get("PEAK_START_S", "60"))
    peak_duration = float(os.environ.get("PEAK_DURATION_S", "240"))

    rng = random.Random()
    stats = Stats()
    start = time.monotonic()
    next_send = start
    next_report = start + REPORT_INTERVAL_S
    last_ok = last_failed = 0

    # 用執行緒池送出請求，慢請求不會拖慢送出的節奏
    with ThreadPoolExecutor(max_workers=128) as pool:
        while True:
            now = time.monotonic()
            t = now - start
            rate = rate_at(t, baseline, peak, peak_start, peak_duration)
            if rate <= 0:  # 速率設為 0 時暫停送出，每秒再檢查一次
                next_send = now + 1.0
            elif now >= next_send:
                pool.submit(send_one, target, rng, stats)
                next_send += 1.0 / rate
                if next_send < now - 1:  # 落後太多就放棄補送，避免瞬間爆量
                    next_send = now
            if now >= next_report:
                ok, failed = stats.snapshot()
                label = "九點開放" if rate == peak and peak != baseline else "平常"
                print(
                    f"[{label}] 目前每秒 {rate:g} 筆"
                    f"（過去 {REPORT_INTERVAL_S} 秒：有回應 {ok - last_ok}、失敗 {failed - last_failed}）",
                    flush=True,
                )
                last_ok, last_failed = ok, failed
                next_report += REPORT_INTERVAL_S
            time.sleep(max(0.0, min(next_send, next_report) - time.monotonic()))


if __name__ == "__main__":
    main()
