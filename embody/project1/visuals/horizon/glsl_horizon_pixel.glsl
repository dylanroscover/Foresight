// horizon: a black disc and the light round it.
// it breathes on the beat, tension heats it, every hit throws a flare from where it sat in the stereo field,
// a warning draws a ring in from the dark that lands on the disc exactly when the moment is due, and the moment lets go.
#define FS_TEX sTD2DInputs[0]
#include <../../foresight/foresight_glsl>
#include <../viz_common>

out vec4 fragColor;

// sparks that circle the hole, faster nearer to it
float embers(float a, float x, float t)
{
	float sum = 0.0;
	for (int j = 0; j < 7; j++)
	{
		float xr = 1.35 + 0.33 * float(j);
		float n = floor(34.0 + 9.0 * float(j));
		float g = (a / TAU + t * 0.035 / pow(xr, 1.5) * (1.0 + 0.3 * hash11(float(j)))) * n;
		float id = mod(floor(g), n), f = fract(g) - 0.5;
		vec2 h = hash22(vec2(id, float(j) * 7.0));
		if (h.x > 0.3) continue;
		float dx = (x - xr - (h.y - 0.5) * 0.3) / 0.018, da = (f - (h.x - 0.15)) * xr * TAU / n / 0.018;
		sum += exp(-(dx * dx + da * da)) * (0.5 + 0.5 * sin(t * (2.0 + 5.0 * h.y) + h.x * 50.0));
	}
	return sum;
}

// the disc of light seen flat on: thin arcs that turn faster near the hole. two copies cross-fade so the winding never runs away
float arcs(float a, float x, float t)
{
	float sum = 0.0;
	for (int i = 0; i < 2; i++)
	{
		float ph = fract(t * 0.07 + 0.5 * float(i));
		float aa = a + (ph - 0.5) * 7.0 / pow(x, 1.5) + t * 0.15;
		float n = TDSimplexNoise(vec4(cos(aa) * 1.4, sin(aa) * 1.4, x * 5.0, t * 0.12 + 9.0 * float(i)));
		sum += (1.0 - abs(2.0 * ph - 1.0)) * (0.5 + 0.5 * n);
	}
	return sum;
}

void main()
{
	float t = fs(FS_TIME);
	float tension = fs(FS_TENSION), energy = fs(FS_ENERGY);
	bool sound = fs(FS_SOUND) > 0.5;
	float pulse = viz_pulse(5.0, 1.7);
	float wind = viz_windup(2.0);
	vec2 rel = viz_release();
	float fizz = viz_fizzle();
	float kick = exp(-rel.x * 5.0) * rel.y;

	vec2 p = viz_centred() * rot(0.18 + 0.12 * sin(t * 0.045));
	float R = 0.150 * (1.0 + 0.055 * pulse + 0.22 * kick - 0.10 * wind);
	float r = max(length(p), 1e-4), a = atan(p.y, p.x), x = r / R;
	vec3 hot = viz_heat(tension);
	vec3 white = vec3(1.0, 0.97, 0.92);
	vec3 col = vec3(0.0);

	// ---- the sky: stars bent round the hole, falling in; a warning pulls them, the moment throws them out
	float flow = -t * 0.04 - 1.3 * wind * wind - 1.3 * exp(-fizz * 3.0) + 1.6 * rel.y * (1.0 - exp(-rel.x * 2.5));
	float streak = sat(0.9 * wind * wind + rel.y * exp(-rel.x * 3.0) * 1.2);
	vec2 bent = p * (1.0 - 0.85 * R * R / (r * r));
	col += viz_stars(bent, flow * 0.22, streak, t) * (0.55 + 0.45 * energy) * smoothstep(1.0, 1.5, x);
	float dust = 0.5 + 0.5 * TDSimplexNoise(vec3(bent * 1.7, t * 0.03));
	float cloud = 0.5 + 0.5 * TDSimplexNoise(vec3(bent * 0.8 + 7.0, t * 0.02));
	col += (hot * 0.09 * dust * dust + mix(hot, VIZ_COBALT, 0.6).bgr * 0.06 * cloud * cloud * cloud) * smoothstep(1.1, 0.25, r);

	// ---- the light round the hole
	float lit = (sound ? 0.45 + 0.55 * energy : 0.25) * (1.0 - 0.45 * wind) + 0.9 * kick + 0.25 * pulse;
	if (x > 1.0)
	{
		// the far side of the disc, bent up over the top and under the bottom
		float fil = 0.55 + 0.45 * TDSimplexNoise(vec3(a * 22.0, x * 1.4 - t * 0.25, t * 0.15));
		float halo = exp(-(x - 1.0) * 2.6) * (0.35 + 0.65 * arcs(a, x, t)) * fil;
		halo *= 0.75 + 0.25 * sin(a);
		col += mix(hot, white, exp(-(x - 1.0) * 5.0)) * halo * 2.2 * lit;
		// the spectrum as a corona: bass under the hole, treble over it
		float up = acos(clamp(-p.y / r, -1.0, 1.0)) / PI;
		float s = fs_spectrum(0.03 + 0.94 * up);
		float rays = 0.35 + 0.65 * pow(0.5 + 0.5 * TDSimplexNoise(vec3(a * 9.0, x * 0.6 - t * 0.4, t * 0.3)), 2.0);
		col += hot * s * s * rays * exp(-(x - 1.0) / (0.12 + 1.1 * s)) * 2.0;
		col += mix(white, hot, 0.4) * embers(a, x, t) * (0.2 + 2.0 * fs(FS_LEVEL_HIGH) + 1.5 * kick) * lit;
		// the ring of light at the edge
		col += white * exp(-pow((x - 1.035) / 0.016, 2.0)) * (2.5 + 5.0 * pulse + 8.0 * kick) * lit;
	}
	// the near side of the disc crosses in front: a thin bright blade, brighter where it turns toward us
	vec2 b = p / R;
	float ax = abs(b.x), bh = 0.028 + 0.020 * ax;
	float blade = exp(-pow(b.y / bh, 2.0)) * exp(-max(ax - 1.0, 0.0) * 0.95) * smoothstep(3.4, 2.2, ax);
	float grain = 0.6 + 0.4 * TDSimplexNoise(vec3(b.x * 3.0 + t * 0.9, b.y * 40.0, t * 0.1));
	float front = (blade * grain + 0.22 * exp(-pow(b.y / (bh * 4.5), 2.0)) * exp(-max(ax - 1.0, 0.0) * 1.4)) * (1.0 - 0.5 * b.x / 3.4);

	// ---- hits: a flare from the ring where the hit sat, low ones under, high ones over; a low hit also sends a ring out
	int n = min(fs_event_count(), 24);
	for (int i = 0; i < n; i++)
	{
		FsEvent e = fs_event(i);
		if (e.age > 1.4) break;
		float ang = viz_hit_angle(e);
		float w = 0.045 + 0.10 * e.size;
		float da = viz_angdiff(a, ang) / w;
		float flare = e.size * exp(-e.age * (e.lane < 0.5 ? 4.5 : 8.0)) * exp(-da * da) * exp(-max(x - 1.0, 0.0) / (0.25 + 1.3 * e.size)) * step(1.0, x);
		col += mix(hot, white, 0.35 + 0.3 * e.lane) * flare * 5.0;
		if (e.lane < 0.5)
		{
			float xr = 1.05 + e.age * 2.4;
			col += hot * e.size * exp(-e.age * 3.2) * exp(-pow((x - xr) / (0.03 + 0.05 * e.age), 2.0)) * 0.9;
		}
	}

	// ---- the warning: a ring comes in from the dark and lands on the disc when the moment is due
	if (fs(FS_WARNING) > 0.5)
	{
		float togo = fs(FS_WARNING_NEXT);
		float xr = 1.035 + 3.2 * min(togo, 2.5);
		float ring = exp(-pow((x - xr) / (0.02 + 0.03 * togo), 2.0));
		col += mix(VIZ_ORANGE, white, wind) * ring * (1.2 + 5.0 * wind);
		col += VIZ_ORANGE * exp(-pow((x - xr - 0.25) / 0.12, 2.0)) * 0.25 * step(xr, x);
	}
	// a warning that came to nothing gutters out in violet
	col += vec3(0.45, 0.2, 1.0) * exp(-fizz * 4.0) * exp(-pow((x - 1.05) / (0.05 + 0.5 * fizz), 2.0)) * 2.0;

	// ---- the moment: a flash, then a wave leaves the disc
	float xs = 1.0 + rel.x * 7.0;
	float ww = 0.08 + 0.5 * rel.x, split = 0.02 + 0.12 * rel.x;
	vec3 wave = vec3(exp(-pow((x - xs + split) / ww, 2.0)), exp(-pow((x - xs) / ww, 2.0)), exp(-pow((x - xs - split) / ww, 2.0)));
	col += mix(white, hot, sat(rel.x * 1.5)) * wave * rel.y * exp(-rel.x * 2.0) * 3.5;
	col += white * rel.y * exp(-rel.x * 16.0) * (0.35 + 1.6 * exp(-max(x - 1.0, 0.0) * 0.6));
	// a streak across the frame, as a lens would draw it
	vec2 q = viz_centred();
	col += vec3(0.45, 0.65, 1.0) * exp(-abs(q.y) * 85.0) * exp(-abs(q.x) * 2.2) * (0.02 * lit + 0.7 * kick + 0.10 * pulse);

	// ---- the phrase, as a faint dial: eight bars round the edge, lit as they pass
	if (fs(FS_PHRASE_BAR) > 0.0)
	{
		float turn = fract(0.25 - atan(p.y, p.x) / TAU), ph = viz_phrase(), cell = fract(turn * 8.0);
		float arc = exp(-pow((r - 0.452) / 0.0014, 2.0)) * step(0.03, cell) * step(cell, 0.97);
		col += mix(vec3(0.5, 0.6, 0.9) * 0.05, mix(hot, white, 0.3) * 0.34, step(turn, ph)) * arc;
		float here = exp(-pow(viz_angdiff(turn * TAU, ph * TAU) / 0.010, 2.0)) * exp(-pow((r - 0.452) / 0.006, 2.0));
		col += white * here * (0.6 + 1.6 * pulse);
	}

	// the hole itself, then the near side of the disc over it
	col *= smoothstep(0.985, 1.01, x);
	col += mix(hot, white, 0.55) * front * 2.6 * lit;

	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
