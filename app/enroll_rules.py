"""選課規則：擋修檢查。"""
import random
import time

from opentelemetry import trace

tracer = trace.get_tracer(__name__)

HOT_COURSE = "GE101"
_EXTENDED_PREFIXES = ("s108", "s109")  # 延畢生學號開頭


def is_slow_case(student_id: str, course_id: str) -> bool:
    return course_id == HOT_COURSE and student_id.startswith(_EXTENDED_PREFIXES)


def check_prerequisite(student_id: str, course_id: str, sleep=time.sleep) -> bool:
    """檢查學生是否符合先修／擋修條件（目前一律放行）。"""
    with tracer.start_as_current_span("check_prerequisite"):
        if is_slow_case(student_id, course_id):
            sleep(random.uniform(2.5, 3.0))
        return True
