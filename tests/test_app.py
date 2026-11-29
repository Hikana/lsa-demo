import pytest

import app as app_module


@pytest.fixture
def client(monkeypatch):
    # 測試時不要真的等待
    monkeypatch.setattr("enroll_rules.time.sleep", lambda s: None)
    app_module.app.config["TESTING"] = True
    return app_module.app.test_client()


def post(client, course_id, student_id="s113000001"):
    return client.post("/enroll", data={"course_id": course_id, "student_id": student_id})


def test_enroll_success(client):
    resp = post(client, "GE101")
    assert resp.status_code == 200
    assert resp.get_json()["result"] == "success"


def test_enroll_full(client, monkeypatch):
    monkeypatch.setitem(app_module.COURSES["MG220"], "capacity", 0)
    resp = post(client, "MG220")
    assert resp.status_code == 200
    assert resp.get_json()["result"] == "full"


def test_enroll_unknown_course_404(client):
    assert post(client, "XX999").status_code == 404


def test_index_lists_courses(client):
    body = client.get("/").get_data(as_text=True)
    for course_id in app_module.COURSES:
        assert course_id in body
