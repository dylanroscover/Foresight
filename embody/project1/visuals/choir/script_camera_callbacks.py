# medusa choir camera. shots cut like golden kubricks' (prism_cut and prism_camera in prism_scene.glsl), framed for the
# choir's seats in glsl_threads_vertex: the lead near the origin, the others behind it down to z -3.1, and the school
# round them where the composed view never looks. the camera floats on top of every shot. a third of the changes travel
# to the new shot over about a bar, the rest cut.
# in: topto_engine, texels 0-107 of rows 0-7 of the foresight texture (r0 the channels, r5-r7 the key moments).
# out: tx ty tz, rx ry rz (rotate order zxy), fov (vertical) and zoom, how much larger the plane the shot looks at
# appears than in the composed view; the choir material scales its points by it, so density and light hold.
from __future__ import annotations
import math

TIME, BEAT_PHASE, BEAT_IN_BAR, BAR, PHRASE_BAR, MARKS, PERIOD = 0, 3, 5, 6, 16, 100, 103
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
# lines along z that pass between the animals from behind the group toward the lead, x and y: each keeps clear of every
# bell and its tendrils, with room for the drift, from z -6.5 to -1.8 (found for these seats and the school's)
PASSES = ((1.5, 2.4), (1.4, 1.5), (.9, -.5), (-.2, -.8), (-1.7, 1.7), (1.1, .6))
# how often each kind comes up, in the order of shotPose: the ones that see the group from a new side (orbit, wide,
# from behind, pass) more often, the composed view least
WEIGHTS = (1.5, 1.5, .9, .8, .8, .8, .8, .8, .8, 1.5, 1.4, .6)
KINDS = len(WEIGHTS)
_state = {}


def _hash(p: float) -> float:
	p = (p * .1031) % 1.
	p *= p + 33.33
	p *= p + p
	return p % 1.


def _mix(a: tuple, b: tuple, w: float) -> tuple:
	return tuple(x + (y - x) * w for x, y in zip(a, b))


def shotNumber(t: float, bar: float, place: float, period: float, marks: list) -> float:
	"""the shot number of prism_cut: it changes on phrase starts, half way through a phrase and for the four bars after
	a big moment, that shot named by the bar the moment fell in (a landing is marked twice, a few frames apart: both
	fall in the same bar). bar is the song's place in bars, with the way through the current one"""
	age = 1000.
	for m_age, kind, m_size in marks:
		if kind != 2. and m_age < age:
			age = m_age
	if period > 0. and age < 16. * period:
		return 1000. + math.floor(bar - age / (4. * period) + .5)
	if place > 0.:
		return math.floor((math.floor(bar) - place) / 8. + .5) * 2. + math.floor((place - 1.) / 4.)
	return math.floor(bar / 4.) if period > 0. else math.floor(t / 8.)


def shotKind(cut: float, recent: tuple) -> int:
	"""one of the twelve kinds by chance, by their weights, never one of the two before it"""
	h, kind = _hash(cut * 1.37 + .12) * sum(WEIGHTS), 0
	while kind < KINDS - 1 and h >= WEIGHTS[kind]:
		h -= WEIGHTS[kind]
		kind += 1
	while kind in recent:
		kind = (kind + 1) % KINDS
	return kind


def isTravel(cut: float) -> bool:
	"""a third of the changes travel to the new shot, chosen by chance per change"""
	return _hash(cut * 3.17 + 41.3) < 1. / 3.


def _looking(eye: tuple, aim: tuple, roll: float, fov: float) -> tuple:
	"""the pose of an eye that looks at an aim"""
	v = [e - a for e, a in zip(eye, aim)]
	dist = math.sqrt(sum(x * x for x in v)) or 1.
	return tuple(aim) + (math.degrees(math.atan2(v[0], v[2])), math.degrees(math.asin(max(-1., min(1., v[1] / dist)))), roll, dist, fov)


def shotPose(kind: int, cut: float, t: float) -> tuple:
	"""the pose of a shot at song time t: everything in it moves slowly, and only with the song's time. the school
	round the group lets every shot come from any side: no direction shows the edge of an empty sea"""
	h2, h3, h4 = _hash(cut * 2.71 + 5.3), _hash(cut * 4.19 + 9.7), _hash(cut * .73 + 2.9)
	side = -1. if h2 < .5 else 1.
	w, phase = side * t, h4 * math.tau
	sway = math.sin(t * .21 + phase)
	around = 360. * h3              # the side it is seen from: any
	facing = 220. * h3 - 110.       # the front and the sides: close to the big animals, behind them is the group
	big = BIG[int(h3 * len(BIG)) % len(BIG)]
	target = big[:3]
	if kind == 0:      # orbit: all the way round the lead and the animals behind it, slowly
		return _mix(LEAD, GROUP, .35) + (around + 4. * w, 8. + 10. * math.sin(phase) + 4. * sway, 1.5 * sway, 4.6 + .6 * h4, 40.)
	if kind == 1:      # wide: the group and the school round it, from the side or behind and a little above or below
		yaw = (60. + 240. * h3) % 360.
		return GROUP + (yaw + 6. * math.sin(.03 * w + phase), (14. if h4 < .5 else -16.) + 6. * sway, 0., 8.5 + 1.5 * h4, 46.)
	if kind == 2:      # close up: the lead or one of the big animals, the eye bobbing round it
		return target + (facing + 10. * math.sin(.07 * w), 6. + 7. * sway, 2. * sway, big[3] * (1. + .05 * math.sin(.13 * t + phase)), 40.)
	if kind == 3:      # telephoto: from far off, flattened, panning slowly across
		pan = math.sin(.035 * w + phase)
		return (.6 * pan, .3 + .15 * sway, -.9, around + 5. * pan, 3. + 2. * sway, 0., 8.3, 24.)
	if kind == 4:      # high: above the choir, looking down on the bells, turning slowly
		return (.1, -.1, -1., around + 20. * math.sin(.04 * w + phase), 54. + 2. * sway, 2. * sway, 5.4, 42.)
	if kind == 5:      # drone: high, circling, rising and sinking
		return (.1, .1, -.7, around + 3. * w, 34. + 8. * math.sin(.17 * t + phase), 3. * sway, 5.6 + .4 * sway, 40.)
	if kind == 6:      # low: from under the lead, looking up at the bells
		return (LEAD[0], LEAD[1] + .55, -.25, .55 * facing + 10. * math.sin(.05 * w + phase), -29. + 3. * sway, 1.5 * sway, 3.1, 42.)
	if kind == 7:      # dolly: in and out along one line
		return target + (facing, 4. + 2. * sway, 0., 3.3 * math.exp(.24 * math.sin(.3 * t + phase)), 42.)
	if kind == 8:      # zoom: standing still, the lens moving
		return target + (facing, 6. + 2. * sway, 0., 5., 24. * math.exp(.28 * math.sin(.33 * t + phase)))
	if kind == 9:      # from behind: back through the group toward the lead, the back rows soft in front of the lens
		return LEAD + (180. + side * (8. + 22. * h3) + 4. * math.sin(.05 * w + phase), 3. + 8. * h4 + 2. * sway, 1.5 * sway, 6.2 + 1.4 * h4, 42.)
	if kind == 10:     # pass: drifting along a line between the animals, toward the lead and back
		x, y = PASSES[int(h3 * len(PASSES)) % len(PASSES)]
		eye = (x, y, -4.15 + 2.35 * math.sin(.17 * w + phase))
		return _looking(eye, (x + (LEAD[0] - x) * .6, y + (LEAD[1] - y) * .6, 0.), 2. * sway, 46.)
	return COMPOSED      # composed: the still view the choir was composed for, floating like the rest


def blendPoses(a: tuple, b: tuple, w: float) -> tuple:
	"""aim, yaw, pitch and roll in a straight line; distance and field of view by their logarithm, so the move arcs and
	zooms evenly"""
	out = _mix(a[:6], b[:6], w)
	return out + tuple(math.exp(math.log(x) + (math.log(y) - math.log(x)) * w) for x, y in zip(a[6:], b[6:]))


def ease(x: float) -> float:
	"""exponential in and out: a logistic curve scaled to run from 0 to 1, so the speed grows and dies away by a constant factor"""
	k = 10.
	lo, hi = 1. / (1. + math.exp(k * .5)), 1. / (1. + math.exp(-k * .5))
	x = min(max(x, 0.), 1.)
	return (1. / (1. + math.exp(-k * (x - .5))) - lo) / (hi - lo)


def eyeAndAim(pose: tuple, s: float) -> tuple:
	"""where the eye is and what it looks at for a pose, with the drift that never stops on top: slow sines in the eye
	and the aim"""
	ax, ay, az, yaw, pitch, roll, dist, fov = pose
	cy, sy, cp, sp = math.cos(math.radians(yaw)), math.sin(math.radians(yaw)), math.cos(math.radians(pitch)), math.sin(math.radians(pitch))
	eye = [ax + dist * cp * sy, ay + dist * sp, az + dist * cp * cy]
	eye[0] += dist * (.017 * math.sin(.31 * s + .7) + .008 * math.sin(.73 * s + 2.2))
	eye[1] += dist * (.014 * math.sin(.23 * s + 1.9) + .006 * math.sin(.59 * s + 4.4))
	eye[2] += dist * .012 * math.sin(.19 * s + .3)
	aim = (ax + dist * .006 * math.sin(.27 * s + 4.1), ay + dist * .005 * math.sin(.21 * s + .9), az)
	return eye, aim


def cameraPose(pose: tuple, s: float) -> tuple:
	"""the camera's channels for a pose, with the drift that never stops on top: slow sines in the eye, the aim and the roll"""
	ax, ay, az, yaw, pitch, roll, dist, fov = pose
	eye, aim = eyeAndAim(pose, s)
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
	pose = shotPose(st['kind'], st['cut'], t)
	if st.get('from') is not None:
		w = (t - st['since']) / st['length']
		if w >= 1.:
			st['from'] = None
		else:
			pose = blendPoses(st['from'], pose[:3] + (pose[3] + st['turn'],) + pose[4:], ease(w))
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
		t, place, period, beat = float(row[TIME]), float(row[PHRASE_BAR]), float(row[PERIOD]), float(row[BEAT_IN_BAR])
		bar = float(row[BAR]) + ((beat - 1. + float(row[BEAT_PHASE])) / 4. if beat > 0. else 0.)
		marks = [(float(src[5][i]), float(src[6][i]), float(src[7][i])) for i in range(min(int(row[MARKS]), 8))]
		cut = shotNumber(t, bar, place, period, marks)
		st = _state
		# start clean on the first cook, after the song's time jumps back, and after a pause in cooking (look or scene away)
		if not st or t < st['t'] - .25 or frame - st['frame'] > 30:
			st.clear()
			st.update(cut=cut, kind=shotKind(cut, ()), since=t, length=1.)
			st.update(recent=(st['kind'],))
			st['from'] = None
		elif cut != st['cut']:
			start = posePlaying(t)
			st.update(cut=cut, kind=shotKind(cut, st['recent']), since=t, length=min(max(4. * period, 2.), 4.) if period > 0. else 3.)
			st.update(recent=(st['recent'] + (st['kind'],))[-2:])
			# a travel turns the short way round, decided once here so a shot that keeps turning never flips it
			st['turn'] = round((start[3] - shotPose(st['kind'], cut, t)[3]) / 360.) * 360.
			st['from'] = start if isTravel(cut) else None
		st.update(t=t, frame=frame)
		pose = posePlaying(t)
	values = cameraPose(pose, absTime.seconds)
	scriptOp.clear()
	scriptOp.numSamples = 1
	for name, value in zip(NAMES, values):
		scriptOp.appendChan(name)[0] = value
	return
