import pytest

import app as app_module


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setattr("enroll_rules.time.sleep", lambda s: None)
    app_module.ENROLL_COUNTER.clear()  # 其他測試也會加選，先歸零
    return app_module.app.test_client()


def test_metrics_counts_success(client):
    client.post("/enroll", data={"course_id": "GE101", "student_id": "s113000001"})
    body = client.get("/metrics").get_data(as_text=True)
    assert 'course_enroll_total{course="GE101",result="success"} 1.0' in body


def test_unknown_course_not_counted(client):
    client.post("/enroll", data={"course_id": "XX999", "student_id": "s113000001"})
    body = client.get("/metrics").get_data(as_text=True)
    assert "XX999" not in body
