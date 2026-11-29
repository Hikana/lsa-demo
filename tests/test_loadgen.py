import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "loadgen"))

import loadgen  # noqa: E402


def test_pick_request_distribution():
    rng = random.Random(42)
    picks = [loadgen.pick_request(rng) for _ in range(10000)]
    ge = sum(1 for c, _ in picks if c == "GE101") / len(picks)
    heavy = sum(1 for _, s in picks if s.startswith(("s108", "s109"))) / len(picks)
    assert 0.55 <= ge <= 0.65
    assert 0.25 <= heavy <= 0.35
    assert all(c in loadgen.COURSES for c, _ in picks)
    assert all(len(s) == 10 and s[1:].isdigit() for _, s in picks)


def test_rate_at_phases():
    args = dict(baseline=2, peak=50, peak_start=60, peak_duration=240)
    assert loadgen.rate_at(0, **args) == 2
    assert loadgen.rate_at(100, **args) == 50
    assert loadgen.rate_at(400, **args) == 2
