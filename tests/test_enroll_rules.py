import enroll_rules


def test_full_history_check_only_popular_course_and_s108_s109():
    assert enroll_rules.needs_full_history_check("s108000001", "GE101")
    assert enroll_rules.needs_full_history_check("s109000001", "GE101")
    assert not enroll_rules.needs_full_history_check("s113000001", "GE101")
    assert not enroll_rules.needs_full_history_check("s108000001", "IM201")


def test_check_prerequisite_sleeps_only_when_full_history_check():
    calls = []
    assert enroll_rules.check_prerequisite("s108000001", "GE101", sleep=calls.append) is True
    assert len(calls) == 1
    assert 2.5 <= calls[0] <= 3.0

    calls.clear()
    assert enroll_rules.check_prerequisite("s113000001", "GE101", sleep=calls.append) is True
    assert enroll_rules.check_prerequisite("s108000001", "IM201", sleep=calls.append) is True
    assert calls == []
