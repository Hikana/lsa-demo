import enroll_rules


def test_slow_case_only_hot_course_and_s108_s109():
    assert enroll_rules.is_slow_case("s108000001", "GE101")
    assert enroll_rules.is_slow_case("s109000001", "GE101")
    assert not enroll_rules.is_slow_case("s113000001", "GE101")
    assert not enroll_rules.is_slow_case("s108000001", "IM201")


def test_check_prerequisite_sleeps_only_in_slow_case():
    calls = []
    assert enroll_rules.check_prerequisite("s108000001", "GE101", sleep=calls.append) is True
    assert len(calls) == 1
    assert 2.5 <= calls[0] <= 3.0

    calls.clear()
    assert enroll_rules.check_prerequisite("s113000001", "GE101", sleep=calls.append) is True
    assert enroll_rules.check_prerequisite("s108000001", "IM201", sleep=calls.append) is True
    assert calls == []
