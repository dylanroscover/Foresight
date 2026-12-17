// incoming: a tunnel through time. the bright ring is now.
// outside it, what was heard flies out past you: the walls are the last seconds of the spectrum, bass under, treble over,
// in the colour the tension had, and every hit is a spark where it sat.
// inside it, what is coming closes in: every beat a thin gate, every bar start a bright one, the next phrase start in
// orange, the hits expected over the next bar as dim marks, and a warned moment as a wall of light. each lands on the
// ring exactly when it sounds.
#define FS_TEX sTD2DInputs[0]
#include <../../foresight/foresight_glsl>
#include <../viz_common>

out vec4 fragColor;

const float RN = 0.25;      // the radius of now, as a share of the picture's height
const float S = 1.75;       // seconds per e-fold of radius: how fast time flies past

// a gate at 'when' seconds from now (under 0: gone by), 'wide' seconds thick
float gate(float tau, float when, float wide) { float d = (tau - when) / wide; return exp(-d * d); }

void main()
{
	float t = fs(FS_TIME);
	float tension = fs(FS_TENSION), energy = fs(FS_ENERGY), period = fs_period();
	bool beat = period > 0.0 && fs(FS_CONFIDENCE) >= 0.3;
	float pulse = viz_pulse(6.0, 1.8);
	float wind = viz_windup(2.0);
	vec2 rel = viz_release();
	float kick = exp(-rel.x * 4.0) * rel.y;

	vec2 p = viz_centred() - 0.03 * vec2(sin(t * 0.21), cos(t * 0.17));
	float r = max(length(p), 1e-4);
	float a = atan(p.y, p.x) + 0.25 * sin(t * 0.06) + 0.10 * log(r / RN);      // the tunnel turns a little as it goes
	float tau = -S * log(r / RN);       // seconds from now at this depth: over 0 is still to come
	float up = acos(clamp(-sin(a), -1.0, 1.0)) / PI;      // 0 under, 1 over, the same on both sides
	vec3 hot = viz_heat(tension), white = vec3(1.0, 0.97, 0.92);
	vec3 col = vec3(0.0);

	if (tau < 0.0)
	{
		// ---- the past: the walls are what was heard
		float ago = -tau;
		float s = viz_spectrogram(0.02 + 0.96 * up, ago);
		float fine = 0.6 + 0.4 * TDSimplexNoise(vec4(cos(a) * 2.4, sin(a) * 2.4, ago * 3.0, t * 0.2));
		vec3 was = viz_heat(fs_history(FS_H_TENSION, ago));
		col += mix(was, white, s * s * 0.6) * s * s * fine * (1.4 + 2.2 * fs_history(FS_H_ENERGY, ago)) * exp(-ago * 0.28);
		col += was * 0.02;
	}
	else
	{
		// ---- the future: dark, with faint rails to give it depth
		float rail = pow(abs(cos(a * 8.0)), 60.0);
		col += vec3(0.25, 0.4, 0.9) * rail * 0.05 * exp(-tau * 0.25);
		col += mix(hot, white, 0.5 * wind) * exp(-r * 30.0) * (0.5 + 1.2 * energy + 1.2 * wind);      // the far end glows
	}
	col += viz_stars(p, t / S, 0.15 + 0.8 * kick, t) * 0.5;

	// ---- beats: the ones to come, and the ones gone by
	if (beat)
	{
		float inBar = fs(FS_BEAT_IN_BAR), next = fs(FS_BEAT_NEXT);
		for (int k = 0; k < 14; k++)
		{
			float when = next + float(k) * period;
			if (when > 6.5) break;
			bool one = inBar > 0.0 && mod(inBar + float(k), 4.0) == 0.0;
			col += (one ? white * 1.1 : vec3(0.45, 0.6, 1.0) * 0.38) * gate(tau, when, one ? 0.020 : 0.011) * exp(-when * 0.22);
		}
		int nb = min(fs_beat_count(), 12);
		for (int i = 0; i < nb; i++)
		{
			vec3 b = fs_beat_at(i);
			if (b.x > 2.6) break;
			bool one = b.y == 1.0;
			col += (one ? white * 0.9 : vec3(0.45, 0.6, 1.0) * 0.3) * gate(tau, -b.x, one ? 0.020 : 0.011) * exp(-b.x * 1.1);
		}
		// the next phrase start
		if (fs(FS_PHRASE_BAR) > 0.0)
		{
			float when = fs(FS_PHRASE_NEXT);
			col += VIZ_ORANGE * (gate(tau, when, 0.035) * 1.6 + gate(tau, when, 0.16) * 0.25) * exp(-when * 0.12);
		}
	}

	// ---- the hits expected over the next bar: dim marks on the rails where such hits sit
	int ne = min(fs_expect_count(), FS_EXPECT_STEPS);
	for (int i = 0; i < ne; i++)
	{
		float when = fs_expect_in(i);
		float g = gate(tau, when, 0.016);
		if (g < 0.01) continue;
		float under = exp(-pow(viz_angdiff(a, -0.5 * PI) / 0.32, 2.0));
		float side = exp(-pow(viz_angdiff(a, 0.0) / 0.22, 2.0)) + exp(-pow(viz_angdiff(a, PI) / 0.22, 2.0));
		float over = exp(-pow(viz_angdiff(a, 0.5 * PI) / 0.32, 2.0));
		float m = max(fs_expect(0, i), fs_expect(3, i)) * under + fs_expect(1, i) * side + fs_expect(2, i) * over;
		col += mix(hot, white, 0.5) * g * m * 0.75;
	}

	// ---- the hits that sounded: sparks where they sat, flying out
	int n = min(fs_event_count(), 40);
	for (int i = 0; i < n; i++)
	{
		FsEvent e = fs_event(i);
		if (e.age > 2.6) break;
		float da = viz_angdiff(a, viz_hit_angle(e)) / (0.10 + 0.22 * e.size);
		float body = gate(tau, -e.age, 0.016 + 0.03 * e.size);
		col += mix(hot, white, 0.4 + 0.3 * e.lane) * e.size * body * exp(-da * da) * exp(-e.age * 0.7) * 4.0;
	}

	// ---- a warned moment: a wall of light, closing in
	if (fs(FS_WARNING) > 0.5)
	{
		float when = fs(FS_WARNING_NEXT);
		col += mix(VIZ_ORANGE, white, 0.5 + 0.5 * wind) * gate(tau, when, 0.03) * (2.0 + 6.0 * wind);
		col += mix(VIZ_ORANGE, hot, 0.5) * step(when, tau) * exp(-(tau - when) * 3.0) * (0.25 + 0.5 * wind);
	}
	// and the moment itself: the wall goes by, and everything jumps
	col += mix(white, hot, 0.3) * rel.y * gate(tau, -rel.x, 0.05 + 0.08 * rel.x) * exp(-rel.x * 1.2) * 4.0;
	col += white * rel.y * exp(-rel.x * 16.0) * 0.5;
	col += vec3(0.45, 0.2, 1.0) * exp(-viz_fizzle() * 4.0) * gate(tau, 0.0, 0.08) * 1.5;      // a warning that came to nothing

	// ---- now: the ring, pushed out by the spectrum as it sounds
	float sn = fs_spectrum(0.02 + 0.96 * up);
	float d = (r - RN * (1.0 + 0.12 * sn * sn + 0.03 * pulse)) / (0.0035 + 0.004 * pulse);
	col += mix(white, hot, 0.25) * exp(-d * d) * (1.6 + 4.0 * pulse + 5.0 * kick);
	col += hot * exp(-abs(r - RN) * 26.0) * (0.10 + 0.35 * pulse + 0.6 * kick);

	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
