"""流量產生器：模擬同學一直按加選。

學號 s0001–s1000 隨機挑，其中 s0901–s1000（10%）已選 20–30 門課。
前 HEAVY_START_S 秒只有一般同學，之後已選很多門的同學才加入，
所以圖表上會看到「加選從某個時間點開始變慢」。
"""

import os
import random
import time
from concurrent.futures import ThreadPoolExecutor

import requests

URL = os.environ.get("ENROLL_URL", "http://enroll:8000/enroll")
RPS = float(os.environ.get("RPS", "5"))
HEAVY_START_S = float(os.environ.get("HEAVY_START_S", "30"))
COURSES = ["計算機概論", "資料結構", "作業系統", "計算機網路", "資料庫系統"]


def one_request(heavy_allowed):
    top = 1000 if heavy_allowed else 900
    body = {"student_id": f"s{random.randint(1, top):04d}", "course": random.choice(COURSES)}
    try:
        requests.post(URL, json=body, timeout=10)
    except requests.RequestException as e:
        print("request failed:", e, flush=True)


def main():
    start = time.time()
    with ThreadPoolExecutor(max_workers=50) as pool:
        while True:
            heavy_allowed = time.time() - start >= HEAVY_START_S
            pool.submit(one_request, heavy_allowed)
            time.sleep(1 / RPS)


if __name__ == "__main__":
    time.sleep(5)  # 等 enroll 起來
    main()
