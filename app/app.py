import threading

from flask import Flask, jsonify, request, abort
from werkzeug.middleware.dispatcher import DispatcherMiddleware

import enroll_rules

from prometheus_client import Counter, make_wsgi_app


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

ENROLL_COUNTER = Counter(
    "course_enroll_total", "Course enrollment attempts", ["course", "result"]
)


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

    ENROLL_COUNTER.labels(course=course_id, result=result).inc()

    return jsonify({"result": result})


app.wsgi_app = DispatcherMiddleware(app.wsgi_app, {"/metrics": make_wsgi_app()})
