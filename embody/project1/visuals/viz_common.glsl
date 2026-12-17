// shared by the example visuals: small helpers on top of foresight_glsl. include it after foresight_glsl.
const float PI = 3.14159265359, TAU = 6.28318530718;

float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash21(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec2 hash22(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float sat(float x) { return clamp(x, 0.0, 1.0); }

// centred coordinates: y runs -0.5 to 0.5, x by the picture's shape. a material has no picture of its own to measure:
// it defines VIZ_NO_OUTPUT_INFO before including this
#ifndef VIZ_NO_OUTPUT_INFO
vec2 viz_centred() { vec2 r = uTDOutputInfo.res.zw; return (gl_FragCoord.xy - 0.5 * r) / r.y; }
#endif

// the three colours tension runs through, as on the panel: cobalt, magenta, orange
const vec3 VIZ_COBALT = vec3(0.04, 0.22, 1.0), VIZ_MAGENTA = vec3(1.0, 0.06, 0.48), VIZ_ORANGE = vec3(1.0, 0.42, 0.04);
vec3 viz_heat(float t)
{
	t = sat(t);
	return t < 0.5 ? mix(VIZ_COBALT, VIZ_MAGENTA, smoothstep(0.0, 0.5, t)) : mix(VIZ_MAGENTA, VIZ_ORANGE, smoothstep(0.5, 1.0, t));
}

// ---- the clock, as shapes a picture can use
// seconds since the last beat; 0 without a tempo
float viz_since_beat() { return fs_beat() * fs_period(); }
// jumps to 1 on every beat and falls away; beat one of the bar jumps higher (to 'one')
float viz_pulse(float fall, float one)
{
	if (fs_period() <= 0.0 || fs(FS_CONFIDENCE) < 0.3) return 0.0;
	return exp(-viz_since_beat() * fall) * (fs(FS_BEAT_IN_BAR) == 1.0 ? one : 1.0);
}
// 0 to 1 through the bar, 0 to 1 through the eight-bar phrase; 0 while they are unknown
float viz_bar() { float n = fs(FS_BEAT_IN_BAR); return n > 0.0 ? (n - 1.0 + fs_beat()) / 4.0 : 0.0; }
float viz_phrase() { float b = fs(FS_PHRASE_BAR); return b > 0.0 ? (b - 1.0 + viz_bar()) / 8.0 : 0.0; }

// ---- what only foresight knows
// the wind-up: 0 with no warning, climbing to 1 over the last 'span' seconds before the moment a warning points at
float viz_windup(float span) { return fs(FS_WARNING) > 0.5 ? 1.0 - sat(fs(FS_WARNING_NEXT) / span) : 0.0; }
// the release: seconds since the newest big moment, landing or drop (1000 if none), and its size in y
vec2 viz_release()
{
	vec2 best = vec2(1000.0, 0.0);
	int n = fs_mark_count();
	for (int i = 0; i < min(n, 8); i++)
	{
		vec3 m = fs_mark(i);
		if (m.y != 2.0 && m.x < best.x) best = vec2(m.x, m.y == 1.0 || m.y == 3.0 ? 1.0 : 0.6 + 0.4 * sat(m.z));
	}
	return best;
}
// seconds since a warning last came to nothing (1000 if none)
float viz_fizzle() { return fs_last_mark(2.0).x; }

// ---- stars in cells that follow the angle and the log of the radius, so a flow along the radius reads as flying in
// or out. flow counts in e-folds of the radius: 1 carries a star from r to 2.7 r. streak stretches them
vec3 viz_stars(vec2 p, float flow, float streak, float t)
{
	float r = max(length(p), 1e-4), a = atan(p.y, p.x);
	vec3 sum = vec3(0.0);
	for (int l = 0; l < 3; l++)
	{
		float n = 26.0 + 20.0 * float(l);
		vec2 g = vec2(a / TAU * n, (log(r) - flow * (0.6 + 0.4 * float(l))) * n / TAU);
		vec2 id = floor(g), f = fract(g);
		id.x = mod(id.x, n);
		vec2 h = hash22(id + 37.0 * float(l));
		if (h.x > 0.34) continue;
		vec2 d = f - (0.2 + 0.6 * hash22(id * 1.7 + 11.0));
		d.y /= 1.0 + streak * 7.0;
		float tw = 0.55 + 0.45 * sin(t * (1.0 + 3.0 * h.y) + h.x * 40.0);
		sum += exp(-dot(d, d) * (1400.0 - 300.0 * float(l))) * tw * mix(vec3(0.65, 0.78, 1.0), vec3(1.0, 0.86, 0.7), h.y) * (1.0 + 1.5 * streak);
	}
	return sum;
}

// where a hit sits round a circle: low ones under, high ones over, the rest to the side they came from
float viz_hit_angle(FsEvent e)
{
	return e.lane < 0.5 ? -0.5 * PI + e.pan * 0.9 : e.lane > 1.5 ? 0.5 * PI - e.pan * 1.0 : (e.pan < 0.0 ? PI : 0.0) + (hash11(e.number) - 0.5) * 0.9;
}
float viz_angdiff(float a, float b) { float d = a - b; return atan(sin(d), cos(d)); }

// the spectrum as it was, smooth across the bands: x across 0 to 1, low to high
float viz_spectrogram(float x, float secondsAgo)
{
	float k = clamp(x * float(FS_BANDS) - 0.5, 0.0, float(FS_BANDS - 1));
	int i = min(int(k), FS_BANDS - 2);
	return mix(fs_row(FS_ROW_SPECTROGRAM + i, secondsAgo), fs_row(FS_ROW_SPECTROGRAM + i + 1, secondsAgo), k - float(i));
}
// the colour of a key moment by its kind: big moment, warned and landed, came to nothing, the low end back
vec3 viz_mark_colour(float kind)
{
	return kind == 0.0 ? vec3(1.0, 0.97, 0.92) : kind == 1.0 ? VIZ_ORANGE : kind == 2.0 ? vec3(0.45, 0.2, 1.0) : VIZ_MAGENTA;
}
