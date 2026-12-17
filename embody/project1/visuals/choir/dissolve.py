# Only the active renderer cooks between cues. A new selection while a
# dissolve is running waits for its end, so neither image pops out.
from __future__ import annotations

_origin = None
_target = None
_start = 0.0
_last_tick = None
_elapsed = 0.0

def timebase(now: float) -> float:
    """Limit visual travel after a late frame. Music stays on Foresight's clock."""
    global _last_tick, _elapsed
    if _last_tick is None:
        _elapsed = now
    elif now > _last_tick:
        _elapsed += min(now - _last_tick, 1. / 48.)
    _last_tick = now
    return _elapsed


def mix(request: int, seconds: float) -> tuple[int, int, float, float]:
    global _origin, _target, _start
    seconds = timebase(seconds)
    if _origin is None or seconds < _start:
        _origin = _target = request
        _start = seconds
    # Choir shares the swimmer pass with the solo. Change canvas once
    # at the square boundary. Never stretch the outgoing image to fit it.
    if request == 4 or _target == 4:
        _origin = _target = request
        _start = seconds
        if request == 4:
            return 0, 0, 0., 0.55
    x = max(0., min(1., (seconds - _start) / 0.94))
    if x >= 1.:
        _origin = _target
    if _origin == _target and request != _target:
        _target, _start, x = request, seconds, 0.
    a = x * x * x * (10. + x * (-15. + 6. * x)) if _origin != _target else 0.
    paper = (1. - a) * int(_origin == 1) + a * int(_target == 1)
    return _origin, _target, a, 0.55 + 0.73 * paper
