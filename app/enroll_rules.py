"""選課規則：擋修檢查。"""
import random
import time

from opentelemetry import trace

tracer = trace.get_tracer(__name__)

POPULAR_COURSE = "GE101"
_HISTORY_CHECK_PREFIXES = ("s108", "s109")  # 需查歷年修課紀錄的學號開頭


def needs_full_history_check(student_id: str, course_id: str) -> bool:
    """熱門課對舊學號要額外查歷年修課紀錄做擋修檢查。"""
    return course_id == POPULAR_COURSE and student_id.startswith(_HISTORY_CHECK_PREFIXES)


def check_prerequisite(student_id: str, course_id: str, sleep=time.sleep) -> bool:
    """檢查學生是否符合先修／擋修條件（目前一律放行）。"""
    with tracer.start_as_current_span("check_prerequisite"):
        if needs_full_history_check(student_id, course_id):
            sleep(random.uniform(2.5, 3.0))
        return True
