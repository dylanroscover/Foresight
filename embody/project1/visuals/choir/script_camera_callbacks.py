# medusa choir camera. shots cut like golden kubricks' (prism_cut and prism_camera in prism_scene.glsl), framed for the
# choir's seats in glsl_threads_vertex: the lead near the origin, the others behind it down to z -3.1. the camera floats
# on top of every shot. a third of the changes travel to the new shot over about a bar, the rest cut.
# in: topto_engine, texels 0-107 of rows 0-7 of the foresight texture (r0 the channels, r5-r7 the key moments).
# out: tx ty tz, rx ry rz (rotate order zxy), fov (vertical) and zoom, how much larger the plane the shot looks at
# appears than in the composed view; the choir material scales its points by it, so density and light hold.
from __future__ import annotations
import math

TIME, BAR, PHRASE_BAR, MARKS, PERIOD = 0, 6, 16, 100, 103
NAMES = ('tx', 'ty', 'tz', 'rx', 'ry', 'rz', 'fov', 'zoom')
# a pose: aim x y z, yaw and pitch of the eye round the aim, roll (degrees), distance, vertical field of view
COMPOSED = (0., 0., 0., 0., 0., 0., 4.8, 47.)
HALF_TAN = math.tan(math.radians(23.5))
# where the bells of the lead and the three big animals behind it sit (their seats, scaled for depth as the shader
# does), with how far a close up stays from each by its size. the lead counts twice. the smaller ones further back are
# darker and blurred by rank, so a close up of them reads thin
LEAD = (.40, .28, 0.)
BIG = (LEAD + (3.3,), LEAD + (3.3,), (-1.11, 1.29, -.80, 2.75), (1.39, -1.10, -.80, 2.65), (1.25, 1.45, -.80, 2.32))
GROUP = (0., .1, -1.1)
KINDS = 9
_state = {}


def _hash(p: float) -> float:
	p = (p * .1031) % 1.
	p *= p + 33.33
	p *= p + p
	return p % 1.


def _mix(a: tuple, b: tuple, w: float) -> tuple:
	return tuple(x + (y - x) * w for x, y in zip(a, b))


def shotNumber(t: float, bar: float, place: float, period: float, marks: list) -> tuple:
	"""the shot number of prism_cut: it changes on phrase starts, half way through a phrase and for the four bars after
	a big moment. with it the song time of that moment, or None outside those four bars"""
	age, size = 1000., 0.
	for m_age, kind, m_size in marks:
		if kind != 2. and m_age < age:
			age, size = m_age, (1. if kind in (1., 3.) else .6 + .4 * min(max(m_size, 0.), 1.))
	if period > 0. and age < 16. * period:
		return 1000. + math.floor(size * 977.), t - age
	if place > 0.:
		return math.floor((bar - place) / 8. + .5) * 2. + math.floor((place - 1.) / 4.), None
	return (math.floor(bar / 4.) if period > 0. else math.floor(t / 8.)), None


def shotKind(cut: float, previous: int | None) -> int:
	"""one of the nine kinds by chance, never the one before it"""
	kind = int(_hash(cut * 1.37 + .11) * KINDS)
	return (kind + 1) % KINDS if kind == previous else kind


def isTravel(cut: float) -> bool:
	"""a third of the changes travel to the new shot, chosen by chance per change"""
	return _hash(cut * 3.17 + 41.3) < 1. / 3.


def shotPose(kind: int, cut: float, t: float) -> tuple:
	"""the pose of a shot at song time t: everything in it moves slowly, and only with the song's time"""
	h2, h3, h4 = _hash(cut * 2.71 + 5.3), _hash(cut * 4.19 + 9.7), _hash(cut * .73 + 2.9)
	side = -1. if h2 < .5 else 1.
	w, phase = side * t, h4 * math.tau
	sway = math.sin(t * .21 + phase)
	big = BIG[int(h3 * len(BIG)) % len(BIG)]
	target = big[:3]
	# no shot shows the whole group: its square outline would give the composition away, so even the widest keep
	# animals running off the edges of the picture
	if kind == 0:      # orbit: a slow arc round the lead and the animals just behind it
		return _mix(LEAD, GROUP, .35) + (36. * math.sin(.05 * w + h3 * math.tau), 9. + 4. * sway, 1.5 * sway, 4.4, 40.)
	if kind == 1:      # wide: as much of the choir as the picture holds while it still runs off the edges
		return GROUP + (side * 12. + 8. * math.sin(.03 * w + phase), 5. + 3. * sway, 0., 4.8, 44.)
	if kind == 2:      # close up: the lead or one of the big animals, the eye bobbing round it
		return target + (side * (8. + 16. * h3) + 10. * math.sin(.07 * w), 6. + 7. * sway, 2. * sway, big[3] * (1. + .05 * math.sin(.13 * t + phase)), 40.)
	if kind == 3:      # telephoto: from far off, flattened, panning slowly across
		pan = math.sin(.035 * w + phase)
		return (.6 * pan, .3 + .15 * sway, -.9, side * 14. + 5. * pan, 3. + 2. * sway, 0., 8.3, 24.)
	if kind == 4:      # high: above the choir, looking down on the bells, turning slowly
		return (.1, -.1, -1., 20. * math.sin(.04 * w + phase), 47. + 2. * sway, 2. * sway, 3.9, 42.)
	if kind == 5:      # drone: high, circling, rising and sinking
		return (.1, .1, -.7, 40. * math.sin(.06 * w + phase), 25. + 10. * math.sin(.17 * t + phase), 3. * sway, 4. + .4 * sway, 40.)
	if kind == 6:      # low: from under the lead, looking up at the bells
		return (LEAD[0], LEAD[1] + .55, -.25, side * 16. + 10. * math.sin(.05 * w + phase), -29. + 3. * sway, 1.5 * sway, 3.1, 42.)
	if kind == 7:      # dolly: in and out along one line
		return target + (side * (8. + 20. * h3), 4. + 2. * sway, 0., 2.9 * math.exp(.27 * math.sin(.3 * t + phase)), 42.)
	# zoom: standing still, the lens moving
	return target + (side * (6. + 16. * h3), 6. + 2. * sway, 0., 5., 24. * math.exp(.28 * math.sin(.33 * t + phase)))


def blendPoses(a: tuple, b: tuple, w: float) -> tuple:
	"""aim, yaw, pitch and roll in a straight line; distance and field of view by their logarithm, so the move arcs and zooms evenly"""
	out = _mix(a[:6], b[:6], w)
	return out + tuple(math.exp(math.log(x) + (math.log(y) - math.log(x)) * w) for x, y in zip(a[6:], b[6:]))


def ease(x: float) -> float:
	"""exponential in and out: a logistic curve scaled to run from 0 to 1, so the speed grows and dies away by a constant factor"""
	k = 10.
	lo, hi = 1. / (1. + math.exp(k * .5)), 1. / (1. + math.exp(-k * .5))
	x = min(max(x, 0.), 1.)
	return (1. / (1. + math.exp(-k * (x - .5))) - lo) / (hi - lo)


def cameraPose(pose: tuple, s: float) -> tuple:
	"""the camera's channels for a pose, with the drift that never stops on top: slow sines in the eye, the aim and the roll"""
	ax, ay, az, yaw, pitch, roll, dist, fov = pose
	cy, sy, cp, sp = math.cos(math.radians(yaw)), math.sin(math.radians(yaw)), math.cos(math.radians(pitch)), math.sin(math.radians(pitch))
	eye = [ax + dist * cp * sy, ay + dist * sp, az + dist * cp * cy]
	eye[0] += dist * (.017 * math.sin(.31 * s + .7) + .008 * math.sin(.73 * s + 2.2))
	eye[1] += dist * (.014 * math.sin(.23 * s + 1.9) + .006 * math.sin(.59 * s + 4.4))
	eye[2] += dist * .012 * math.sin(.19 * s + .3)
	aim = (ax + dist * .006 * math.sin(.27 * s + 4.1), ay + dist * .005 * math.sin(.21 * s + .9), az)
	f = [a - e for a, e in zip(aim, eye)]
	n = math.sqrt(sum(x * x for x in f)) or 1.
	f = [x / n for x in f]
	rx = math.degrees(math.asin(max(-1., min(1., f[1]))))
	ry = math.degrees(math.atan2(-f[0], -f[2]))
	rz = roll + 1.3 * math.sin(.17 * s + .5) + .5 * math.sin(.43 * s + 2.)
	zoom = (COMPOSED[6] - az) / dist * HALF_TAN / math.tan(math.radians(fov) * .5)
	return (eye[0], eye[1], eye[2], rx, ry, rz, fov, min(max(zoom, .5), 3.))


def posePlaying(t: float) -> tuple:
	"""the pose of the shot that is on, part way through a travel if one is running"""
	st = _state
	pose = shotPose(st['kind'], st['shot'], t)
	if st.get('from') is not None:
		w = (t - st['since']) / st['length']
		if w >= 1.:
			st['from'] = None
		else:
			pose = blendPoses(st['from'], pose, ease(w))
	return pose


def onSetupParameters(scriptOp: scriptCHOP) -> None:
	return


def onPulse(par: Par) -> None:
	return


def onCook(scriptOp: scriptCHOP) -> None:
	src = scriptOp.inputs[0] if scriptOp.inputs else None
	frame = absTime.frame
	pose = COMPOSED
	if src is not None and src.numChans >= 8 and src.numSamples > PERIOD:
		row = src[0]
		t, bar, place, period = float(row[TIME]), float(row[BAR]), float(row[PHRASE_BAR]), float(row[PERIOD])
		marks = [(float(src[5][i]), float(src[6][i]), float(src[7][i])) for i in range(min(int(row[MARKS]), 8))]
		cut, moment = shotNumber(t, bar, place, period, marks)
		st = _state
		# start clean on the first cook, after the song's time jumps back, and after a pause in cooking (look or scene away)
		if not st or t < st['t'] - .25 or frame - st['frame'] > 30:
			st.clear()
			st.update(cut=cut, shot=cut, kind=shotKind(cut, None), since=t, length=1.)
			st['from'] = None
		elif cut != st['cut']:
			# a landing is marked twice a few frames apart (a big moment, then warned and landed): prism_cut's number
			# changes with the second mark although the moment is the same, so that is not a new shot
			if moment is None or st['moment'] is None or abs(moment - st['moment']) > .1:
				start = posePlaying(t)
				st.update(shot=cut, kind=shotKind(cut, st['kind']), since=t, length=min(max(4. * period, 2.), 4.) if period > 0. else 3.)
				st['from'] = start if isTravel(cut) else None
			st['cut'] = cut
		st.update(t=t, frame=frame, moment=moment)
		pose = posePlaying(t)
	values = cameraPose(pose, absTime.seconds)
	scriptOp.clear()
	scriptOp.numSamples = 1
	for name, value in zip(NAMES, values):
		scriptOp.appendChan(name)[0] = value
	return
