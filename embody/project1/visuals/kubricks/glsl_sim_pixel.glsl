// stanley rubicks, the cube look: the particles, one texel each, a frame at a time. four pictures in (the last
// frame's) and four out:
//   0: where it is, its age              1: how fast it moves, its life
//   2: its turn, spin, size, shape       3: its colour code, a stamp of its birth, what it is
// the music makes them: every low hit a crown of gold solids, every mid hit a volley of white ones from its side,
// every high hit gold glitter from above, every beat a ring of pearls, every band of the spectrum a fountain of cut
// stones. then they are only matter: gravity, air, the black mirror floor to bounce on, the cube to glance off. a
// warning lifts them towards the middle and the moment throws them out. the sim also keeps the cube of 27 jewels:
// where each jewel sits now and how it has turned (on every beat one slice turns a quarter, so the turns add up), and
// how the whole cube has rolled (a quarter through the air on every beat).
#define FS_TEX sTD2DInputs[0]
#include <../../foresight/foresight_glsl>
#include <../viz_common>
#include <prism_scene>

uniform float uDt;      // seconds since the last frame

layout(location = 0) out vec4 oPos;
layout(location = 1) out vec4 oVel;
layout(location = 2) out vec4 oSpin;
layout(location = 3) out vec4 oKind;

vec3 h3(vec2 p) { return vec3(hash21(p), hash21(p + 19.19), hash21(p + 47.77)); }
// a direction from three random numbers, evenly over the ball
vec3 ball(vec3 h)
{
	float z = h.x * 2.0 - 1.0, a = h.y * TAU, r = sqrt(max(1.0 - z * z, 0.0));
	return vec3(r * cos(a), z, r * sin(a));
}
// moving air
vec3 air(vec3 p, float t) { return vec3(TDSimplexNoise(vec4(p, t)), TDSimplexNoise(vec4(p + 31.4, t)), TDSimplexNoise(vec4(p - 17.3, t + 9.0))); }

void main()
{
	ivec2 px = ivec2(gl_FragCoord.xy);
	vec4 P = texelFetch(sTD2DInputs[1], px, 0), V = texelFetch(sTD2DInputs[2], px, 0);
	vec4 S = texelFetch(sTD2DInputs[3], px, 0), K = texelFetch(sTD2DInputs[4], px, 0);
	vec4 self = texelFetch(sTD2DInputs[1], ivec2(0, PR_SELF_ROW), 0);      // x: beats counted, y: the listener's time a frame ago
	float t = fs(FS_TIME), dt = uDt;
	bool beat = fs(FS_BEAT) > 0.0, fresh = t < self.y - 0.25;      // fresh: the song started over
	if (px.y >= PR_CAST_ROW)
	{
		// what the sim keeps for itself: the beats counted, the time, how far the figure has turned (every beat gives it
		// a push, so it speeds up and coasts and never jumps), and when the last beat was
		float turn = mod(self.z + dt * (0.18 + 0.9 * viz_pulse(3.0, 1.5) + 0.4 * fs(FS_ENERGY) + 2.0 * viz_windup(2.0)), TAU * 8.0);
		oPos = px.y == PR_SELF_ROW ? vec4(fresh ? 0.0 : self.x + (beat ? 1.0 : 0.0), t, fresh ? 0.0 : turn, fresh || beat ? t : self.w) : vec4(0.0);
		oVel = oSpin = oKind = vec4(0.0);
		if (px.y == PR_CAST_ROW && px.x >= PR_FORM && px.x < PR_FORM + PR_FORM_COUNT)
		{
			// the figure's jewels: where each is in the cube now, and how it has been turned (a quaternion). when a beat
			// comes, the slice that has been turning since the last one is done, and its jewels take their new places
			vec3 cell = P.xyz;
			vec4 quat = S;
			if (fresh || dot(quat, quat) < 0.5)
			{
				cell = prism_home(px.x - PR_FORM);
				quat = vec4(0.0, 0.0, 0.0, 1.0);
			}
			else if (beat)
			{
				vec3 along;
				float pick, way;
				prism_slice(self.x, along, pick, way);
				if (dot(cell, along) == pick)
				{
					vec4 by = vec4(along * sin(way * PI * 0.25), cos(way * PI * 0.25));
					cell = round(prism_turn(along, way * PI * 0.5) * cell);
					quat = normalize(vec4(by.w * quat.xyz + quat.w * by.xyz + cross(by.xyz, quat.xyz), by.w * quat.w - dot(by.xyz, quat.xyz)));
				}
			}
			oPos = vec4(cell, 0.0);
			oSpin = quat;
		}
		if (px.y == PR_CAST_ROW && px.x == PR_FORM + PR_FORM_COUNT)
		{
			// how the whole cube has rolled so far (a quaternion): each beat's quarter roll is added when the next beat comes
			vec4 quat = fresh || dot(S, S) < 0.5 ? vec4(0.0, 0.0, 0.0, 1.0) : S;
			if (beat && !fresh)
			{
				vec3 axis;
				float way;
				prism_roll(self.x, axis, way);
				vec4 by = vec4(axis * sin(way * PI * 0.25), cos(way * PI * 0.25));
				quat = normalize(vec4(by.w * quat.xyz + quat.w * by.xyz + cross(by.xyz, quat.xyz), by.w * quat.w - dot(by.xyz, quat.xyz)));
			}
			oSpin = quat;
		}
		return;
	}
	vec3 pos = P.xyz, vel = V.xyz;
	float age = P.w, life = fresh ? 0.0 : V.w, angle = S.x, spin = S.y, size = S.z, shape = S.w, colour = K.x, stamp = K.y, kind = K.z;
	bool born = false;
	vec3 eye;
	mat3 cam;
	prism_camera(0.0, eye, cam);
	vec3 right = normalize(vec3(cam[0].x, 0.0, cam[0].z)), away = vec3(-right.z, 0.0, right.x);      // the picture's left to right and near to far, along the floor

	if (px.y < PR_BAND_ROW)
	{
		// ---- hits: the particle belongs to one of the last 128, by the hit's number
		int n = fs_event_count();
		float back = n > 0 ? mod(fs_event(0).number - float(px.x / PR_HIT_COLS), float(PR_HIT_SLOTS)) : 1e6;
		if (back < float(n))
		{
			FsEvent e = fs_event(int(back));
			if (e.number != stamp && e.age < 0.3)
			{
				stamp = e.number;
				int k = (px.x % PR_HIT_COLS) * PR_HIT_ROWS + px.y;      // which of the hit's 48
				vec3 h = h3(vec2(px) + e.number * 0.618), g = h3(vec2(px.yx) + e.number * 1.37 + 5.0);
				float big = sat(e.size * 1.3);
				born = float(k) < (e.lane < 0.5 ? 6.0 + 8.0 * big * big : 3.0 + 9.0 * big * big);      // a bigger hit makes more, but never a crowd
				life = 0.0;
				if (born && e.lane < 0.5)
				{
					// a low hit: a crown of sixteen big solids leaves the middle along the floor, and debris goes up
					if (k < 16)
					{
						float a = TAU * (float(k) + hash11(e.number)) / 16.0;
						vec3 d = vec3(cos(a), 0.0, sin(a));
						pos = d * 0.24 + vec3(0.0, 0.14, 0.0);
						vel = d * (1.3 + 1.5 * big) * (0.85 + 0.3 * h.x) + vec3(0.0, 1.2 + 1.4 * big, 0.0);
						size = (0.07 + 0.075 * big) * (0.8 + 0.4 * h.y);
						shape = k % 2 == 0 ? SH_CUBE : SH_OCTA;
						life = 1.7 + 0.5 * h.z;
					}
					else
					{
						vec3 d = ball(g);
						d.y = abs(d.y) * 1.3 + 0.35;
						pos = vec3(0.0, 0.2, 0.0) + d * 0.1;
						vel = normalize(d) * (1.2 + 2.6 * big) * (0.5 + 0.8 * h.x);
						size = 0.02 + 0.03 * h.y;
						shape = h.z < 0.5 ? SH_TETRA : SH_CUBE;
						life = 1.0 + 0.7 * h.z;
					}
					colour = 0.99 * g.x;
					spin = (h.x - 0.5) * 14.0;
				}
				else if (born && e.lane < 1.5)
				{
					// a mid hit: a volley from the side it sounded on, across the stage
					float side = abs(e.pan) > 0.08 ? sign(e.pan) : (mod(e.number, 2.0) < 1.0 ? 1.0 : -1.0);
					pos = right * side * (1.5 + 0.2 * h.x) + vec3(0.0, 0.25 + 0.5 * h.y, 0.0) + away * (h.z - 0.5) * 0.9;
					vel = (-right * side * (1.3 + 1.6 * g.x) + vec3(0.0, 1.5 + 1.4 * g.y, 0.0) + away * (g.z - 0.5) * 0.8) * (0.7 + 0.5 * big);
					size = (0.04 + 0.04 * big) * (0.75 + 0.5 * h.y);
					shape = h.x < 0.7 ? SH_OCTA : SH_TETRA;
					colour = 1.0 + 0.45 * g.x;
					life = 1.4 + 0.5 * h.z;
					spin = (h.z - 0.5) * 18.0;
				}
				else if (born)
				{
					// a high hit: glitter from above, on the side it sounded on
					vec3 d = ball(g);
					pos = right * e.pan * 1.1 + vec3(0.0, 2.05 + 0.25 * h.x, 0.0) + vec3(d.x, 0.0, d.z) * 0.45 * sqrt(h.y);
					vel = d * (0.5 + 0.9 * h.z) * (0.6 + 0.6 * big) + vec3(0.0, -0.4, 0.0);
					size = 0.013 + 0.018 * h.y;
					shape = h.x < 0.6 ? SH_TETRA : SH_OCTA;
					colour = 1.5 + 0.49 * g.y;
					life = 0.8 + 0.5 * h.z;
					spin = (g.z - 0.5) * 26.0;
				}
				kind = e.lane;
				angle = h.x * TAU;
				age = e.age;
				pos += vel * e.age;      // it has been flying since the hit sounded
				born = true;
			}
		}
	}
	else if (px.y < PR_BEAT_ROW)
	{
		// ---- the spectrum: a fountain per band. it throws when the band gets louder than it has been, and higher the louder.
		// of a band's 128, 48 are solids and 80 are sparks: smaller, faster, sooner gone
		int band = px.x / PR_BAND_COLS, j = (px.x % PR_BAND_COLS) * PR_BAND_ROWS + (px.y - PR_BAND_ROW);
		float lv = fs_band(band);
		bool spark = j >= 48;
		int row = FS_ROW_SPECTROGRAM + band;
		float rise = max(lv - (fs_row(row, 0.4) + fs_row(row, 0.9) + fs_row(row, 1.5)) / 3.0, 0.0);      // over its own last second and a half
		float often = spark ? rise * 10.0 : rise * rise * 12.0 + lv * lv * lv * lv * lv * 0.05;
		if (age >= life && hash21(vec2(px) + fract(t * 7.31) * 191.0) < often * dt)
		{
			born = true;
			stamp = floor(t * 1000.0);
			vec3 h = h3(vec2(px) + stamp * 0.013), g = h3(vec2(px.yx) + stamp * 0.031);
			float a = prism_band_angle(float(band), j % 2 == 0 ? 1.0 : -1.0), u = float(band) / 63.0;
			vec3 d = vec3(sin(a), 0.0, cos(a)), across = vec3(d.z, 0.0, -d.x);
			size = spark ? 0.004 + 0.005 * h.x : mix(0.024, 0.012, u) * (0.7 + 0.6 * h.x);
			pos = d * (PR_RING + (h.y - 0.5) * 0.08) + vec3(0.0, size, 0.0);
			vel = vec3(0.0, min(spark ? 1.6 + 2.2 * lv + 3.0 * rise : 0.9 + 1.4 * lv + 3.0 * rise, spark ? 3.4 : 2.6) * (0.8 + 0.4 * h.z), 0.0) + d * (0.1 + g.x * 0.6) * (spark ? 0.9 : 0.5) + across * (g.y - 0.5) * (spark ? 0.7 : 0.35);
			shape = spark ? SH_TETRA : band < 16 ? SH_CUBE : band < 32 ? SH_HEX : band < 48 ? SH_OCTA : SH_TETRA;
			colour = 2.0 + 0.999 * u;
			life = spark ? 0.5 + 0.4 * g.z : 0.9 + 0.4 * g.z;
			age = 0.0;
			kind = PR_BAND;
			angle = h.x * TAU;
			spin = (g.z - 0.5) * (spark ? 30.0 : 10.0);
		}
	}
	else
	{
		// ---- beats: a ring of 256 leaves the middle on every beat, larger on beat one
		int ring = px.x / PR_BEAT_COLS, idx = (px.x % PR_BEAT_COLS) + PR_BEAT_COLS * (px.y - PR_BEAT_ROW);
		if (beat && mod(self.x, float(PR_BEAT_SLOTS)) == float(ring))
		{
			born = true;
			stamp = floor(t * 1000.0);
			float a = TAU * (float(idx) + 0.5) / 256.0, one = fs(FS_BEAT_IN_BAR) == 1.0 ? 1.0 : 0.0;
			vec3 d = vec3(cos(a), 0.0, sin(a));
			size = one > 0.5 ? 0.027 : 0.016;
			pos = d * 0.32 + vec3(0.0, size, 0.0);
			vel = d * (2.5 + 0.6 * one) + vec3(0.0, 0.5 + 0.6 * one, 0.0);
			shape = SH_SPHERE;
			colour = 1.9 + 0.09 * one;
			life = clamp(fs_period() * 1.3, 0.35, 1.1);
			age = 0.0;
			kind = PR_BEAT;
			angle = 0.0;
			spin = 0.0;
		}
	}

	if (!born && age < life)
	{
		float wind = viz_windup(2.0);
		vec2 rel = viz_release();
		vec3 acc = vec3(0.0, -4.4, 0.0) * (kind == PR_HIGH ? 0.25 : 1.0);
		if (kind != PR_BEAT)
		{
			acc += air(pos * 1.1, t * 0.35) * (kind == PR_HIGH ? 2.4 : kind == PR_BAND ? 0.5 : 0.8);
			// a warning lifts everything and draws it to the crystal; the moment throws it out
			acc += wind * (vec3(0.0, 6.5, 0.0) + (PR_HEART - pos) * 2.4);
			if (rel.x < dt * 1.2) vel += (normalize(pos - PR_HEART + vec3(0.0, 0.3, 0.0)) * 3.2 + vec3(0.0, 1.4, 0.0)) * rel.y;
			// a low hit shakes the floor: whatever lies near it jumps
			for (int i = 0; i < min(fs_event_count(), 3); i++)
			{
				FsEvent e = fs_event(i);
				if (e.lane < 0.5 && e.age < dt * 1.2) vel.y += 1.7 * e.size * sat(1.0 - pos.y / 0.5);
			}
		}
		vel += acc * dt;
		vel *= exp(-(kind == PR_BEAT ? 1.9 : 0.35) * dt);
		pos += vel * dt;
		// nothing stays between the eye and the crystal: whatever drifts into that line is pushed aside
		vec3 heart = PR_HEART;      // where the figure is: what the particles keep clear of and glance off
		heart = prism_hero(max(t - self.w, 0.0));
		vec3 line = heart - eye;
		float along = clamp(dot(pos - eye, line) / dot(line, line), 0.0, 1.0);
		vec3 aside = pos - (eye + line * along);
		float clear = 0.8 + size - length(aside);
		if (kind != PR_BEAT && clear > 0.0 && along > 0.05) vel += normalize(aside + vec3(0.0, 1e-3, 0.0)) * clear * 26.0 * dt;
		// the crystal is in the way: what reaches it glances off
		vec3 off = pos - heart;
		float gap = length(off), ball = 0.74 + size;
		if (kind != PR_BEAT && gap < ball)
		{
			vec3 out1 = off / max(gap, 1e-4);
			pos = heart + out1 * ball;
			vel = reflect(vel, out1) * 0.6 + out1 * 0.3;
		}
		float rest = size * 0.6;
		if (pos.y < rest)
		{
			pos.y = rest;
			if (vel.y < 0.0)
			{
				vel = vec3(vel.x * 0.7, -vel.y * 0.42, vel.z * 0.7);
				spin = spin * 0.5 + (hash21(vec2(px) + t) - 0.5) * 8.0;
			}
		}
		// every beat gives each one a twist
		if (beat && kind != PR_BEAT) spin += (hash21(vec2(px)) < 0.5 ? -1.0 : 1.0) * (fs(FS_BEAT_IN_BAR) == 1.0 ? 9.0 : 5.0);
		spin *= exp(-0.9 * dt);
		angle += spin * dt;
		age += dt;
		if (dot(pos.xz, pos.xz) > 30.0) life = 0.0;
	}

	oPos = vec4(pos, age);
	oVel = vec4(vel, life);
	oSpin = vec4(angle, spin, size, shape);
	oKind = vec4(colour, stamp, kind, 0.0);
}
