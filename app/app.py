import threading

from flask import Flask, jsonify, request, abort
from werkzeug.middleware.dispatcher import DispatcherMiddleware

import enroll_rules

# TODO 1：匯入 prometheus_client
# 提示：from prometheus_client import Counter, make_wsgi_app


app = Flask(__name__)

# 課程資料：名額（capacity）用完就回報「額滿」
COURSES = {
    "GE101": {"name": "通識：人工智慧導論", "capacity": 100000},
    "IM201": {"name": "資料結構", "capacity": 3000},
    "IM305": {"name": "資料庫系統", "capacity": 3000},
    "CS110": {"name": "計算機概論", "capacity": 3000},
    "MG220": {"name": "管理學", "capacity": 300},
}
_enrolled = {course_id: 0 for course_id in COURSES}
_lock = threading.Lock()

# TODO 2：定義一個 Counter，用來計算加選次數
# 提示：指標名稱 course_enroll_total，標籤（labels）有兩個：course 和 result
#       result 的值是 "success"（加選成功）或 "full"（額滿）
# 請自己寫出 ENROLL_COUNTER = Counter(...) 這一行


@app.get("/")
def index():
    rows = "".join(
        f"<tr><td>{cid}</td><td>{c['name']}</td><td>{c['capacity']}</td>"
        f"<td><form method='post' action='/enroll'>"
        f"<input type='hidden' name='course_id' value='{cid}'>"
        f"<input name='student_id' placeholder='學號' required>"
        f"<button>加選</button></form></td></tr>"
        for cid, c in COURSES.items()
    )
    return (
        "<!doctype html><html lang='zh-Hant'><head><meta charset='utf-8'>"
        "<title>選課系統</title></head><body><h1>選課系統</h1>"
        "<table border='1'><tr><th>課號</th><th>課名</th><th>名額</th><th>加選</th></tr>"
        f"{rows}</table></body></html>"
    )


@app.post("/enroll")
def enroll():
    course_id = request.form.get("course_id", "")
    student_id = request.form.get("student_id", "")
    course = COURSES.get(course_id)
    if course is None:
        abort(404)

    enroll_rules.check_prerequisite(student_id, course_id)

    with _lock:
        if _enrolled[course_id] < course["capacity"]:
            _enrolled[course_id] += 1
            result = "success"
        else:
            result = "full"

    # TODO 3：每次加選就把計數器加 1
    # 提示：用 ENROLL_COUNTER.labels(course=..., result=...).inc()
    #       course 用 course_id，result 用上面算出來的 result

    return jsonify({"result": result})


# TODO 4：把 /metrics 掛到這個 Flask app 上
# 提示：
# app.wsgi_app = DispatcherMiddleware(app.wsgi_app, {"/metrics": make_wsgi_app()})
