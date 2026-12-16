// strata: the last twelve seconds as a landscape.
// every ridge is the spectrum at one moment, bass on the left, treble on the right, the newest at your feet and the
// oldest at the horizon. while there is a beat the ridges fall on the half beats: every second one is a beat (brighter),
// every bar start brighter still, so the clock shows as even rules running to the horizon. a ridge keeps the colour the
// tension had when it sounded, and a key moment stays as one bright rule across the land until it is out of sight.
#define FS_TEX sTD2DInputs[0]
#include <../foresight/foresight_glsl>
#include <viz_common>

out vec4 fragColor;

const float YH = 0.17;       // the horizon's height in the picture
const float CAMH = 0.70;     // the eye's height over the land
const float AMP = 0.52;      // the height of the loudest ridge
const float Z0 = 1.5, ZS = 1.0;      // how fast the land runs away with the seconds
const float W = 1.9;         // the width of the spectrum at your feet

void main()
{
	float t = fs(FS_TIME);
	float tension = fs(FS_TENSION), energy = fs(FS_ENERGY), period = fs_period();
	bool beat = period > 0.0 && fs(FS_CONFIDENCE) >= 0.3;
	float pulse = viz_pulse(5.0, 1.7);
	float wind = viz_windup(2.0);
	vec2 rel = viz_release();
	float kick = exp(-rel.x * 4.0) * rel.y;
	vec3 hot = viz_heat(tension), white = vec3(1.0, 0.97, 0.92);

	vec2 p = viz_centred();
	p.x += 0.025 * sin(t * 0.11);
	vec3 col = vec3(0.0);
	vec2 sun = vec2(0.0, YH + 0.05);
	float ds = length(p - sun);

	// ---- the sky: the glow of the horizon, a sun that breathes on the beat, stars
	float above = max(p.y - YH, 0.0);
	vec3 sky = hot * exp(-above * 6.5) * (0.22 + 0.45 * energy + 0.5 * kick) + mix(hot, VIZ_COBALT, 0.7) * exp(-above * 2.0) * 0.05;
	vec2 g = p * 46.0, id = floor(g);
	vec2 h2 = hash22(id);
	sky += vec3(0.7, 0.8, 1.0) * step(0.93, h2.x) * exp(-dot(fract(g) - 0.2 - 0.6 * h2, fract(g) - 0.2 - 0.6 * h2) * 260.0) * (0.5 + 0.5 * sin(t * (1.0 + 3.0 * h2.y) + h2.x * 30.0)) * smoothstep(0.0, 0.2, above);
	float sr = 0.115 * (1.0 + 0.07 * pulse + 0.3 * kick - 0.12 * wind);
	float limb = smoothstep(sr, sr - 0.004, ds);
	sky += mix(hot * 1.4, white * 2.6, smoothstep(-sr, sr, p.y - sun.y)) * limb * (0.8 + 0.9 * pulse);
	sky += white * exp(-pow((ds - sr) / 0.0025, 2.0)) * (1.0 + 2.0 * pulse);
	sky += hot * exp(-ds * 9.0) * (0.5 + 0.5 * pulse + 1.5 * kick + 1.0 * wind);
	// a warning: a ring closes on the sun and lands when the moment is due; the moment sends a wave out
	if (fs(FS_WARNING) > 0.5)
	{
		float rr = sr + 0.42 * min(fs(FS_WARNING_NEXT), 2.5);
		sky += mix(VIZ_ORANGE, white, wind) * exp(-pow((ds - rr) / (0.004 + 0.006 * fs(FS_WARNING_NEXT)), 2.0)) * (1.2 + 5.0 * wind);
	}
	sky += mix(white, hot, 0.4) * rel.y * exp(-rel.x * 2.0) * exp(-pow((ds - sr - rel.x * 1.1) / (0.012 + 0.08 * rel.x), 2.0)) * 3.0;
	sky += vec3(0.45, 0.2, 1.0) * exp(-viz_fizzle() * 4.0) * exp(-pow((ds - sr) / 0.02, 2.0)) * 2.0;

	if (p.y > YH)
		col = sky;
	else
	{
		// ---- the land: ridges from your feet to the horizon, the near ones hiding the far ones
		float dt = beat ? period * 0.5 : 0.25;
		float since = beat ? viz_since_beat() : mod(t, dt);
		float first = mod(since, dt), inBar = fs(FS_BEAT_IN_BAR);
		// the key moments still in sight: how long ago, and their colour
		vec4 marks[4];
		int nm = min(fs_mark_count(), 4);
		for (int i = 0; i < 4; i++)
		{
			vec3 m = i < nm ? fs_mark(i) : vec3(1000.0, 0.0, 0.0);
			marks[i] = vec4(viz_mark_colour(m.y), m.x);
		}
		col = hot * exp(-(YH - p.y) * 40.0) * 0.5;      // past the last ridge: the haze under the horizon
		for (int k = 0; k < 72; k++)
		{
			float ago = first + float(k) * dt;
			if (ago > 11.6) break;
			float sc = Z0 / (ago * ZS + Z0);
			if (p.y > YH - (CAMH - AMP) * sc) continue;      // too high in the picture for this ridge at its loudest
			float f = p.x / sc / W + 0.5;
			float hgt = f > 0.0 && f < 1.0 ? viz_spectrogram(f, ago) * smoothstep(0.0, 0.05, f) * smoothstep(1.0, 0.95, f) : 0.0;
			float yl = YH - (CAMH - pow(hgt, 1.6) * AMP) * sc;
			if (p.y > yl) continue;
			float dy = (yl - p.y) / sc;
			float steps = floor((ago - since) / dt + 0.5);                  // half beats back from the last beat
			bool onBeat = beat && mod(steps, 2.0) == 0.0;
			bool one = onBeat && inBar > 0.0 && mod(inBar - 1.0 - steps * 0.5, 4.0) == 0.0;
			vec3 was = viz_heat(fs_history(FS_H_TENSION, ago));
			vec3 line = mix(was, white, (one ? 0.55 : 0.0) + 0.5 * hgt * hgt) * (one ? 1.5 : onBeat ? 0.85 : 0.4) * (0.35 + 2.6 * hgt * hgt);
			for (int i = 0; i < 4; i++)
				if (abs(ago - marks[i].w) < dt * 0.5) line = marks[i].rgb * 3.2;
			float far = exp(-ago * 0.16);
			col = (line * exp(-dy / 0.008) + was * (0.05 + 0.35 * hgt * hgt) * exp(-dy / 0.12)) * far + mix(hot, VIZ_COBALT, 0.5) * 0.012 * far;
			col = mix(col, hot * 0.25, 1.0 - exp(-ago * 0.10));      // the far land sinks into the haze
			// the newest ridge is the sound itself: it takes the beat
			if (k == 0) col += white * exp(-dy / 0.006) * (0.5 + 1.5 * pulse);
			break;
		}
		col += sky * exp(-(YH - p.y) * 30.0) * 0.6;      // the sun's glow spills over the far land
	}
	col += white * rel.y * exp(-rel.x * 16.0) * 0.5;
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
