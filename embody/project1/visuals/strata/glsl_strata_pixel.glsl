// strata: the last twelve seconds as a landscape.
// every ridge is the spectrum at one moment, bass on the left, treble on the right, the newest at your feet and the
// oldest at the horizon. while there is a beat the ridges fall on the half beats: every second one is a beat (brighter),
// every bar start brighter still, so the clock shows as even rules running to the horizon. a ridge keeps the colour the
// tension had when it sounded, and a key moment stays as one bright rule across the land until it is out of sight.
#define FS_TEX sTD2DInputs[0]
#include <../../foresight/foresight_glsl>
#include <../viz_common>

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
	// the sun's own disc and rim, kept apart from the rest of the sky: the land hides them, only the glow spills over it
	vec3 disc = mix(hot * 1.4, white * 2.6, smoothstep(-sr, sr, p.y - sun.y)) * limb * (0.8 + 0.9 * pulse) + white * exp(-pow((ds - sr) / 0.0025, 2.0)) * (1.0 + 2.0 * pulse);
	sky += disc;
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
		float dt = beat ? period * 0.5 : 0.25, fine = dt * 0.25;      // a ridge on every half beat, and three finer ones between
		float since = beat ? viz_since_beat() : mod(t, dt);
		float first = mod(since, fine), inBar = fs(FS_BEAT_IN_BAR);
		// the key moments still in sight: how long ago, and their colour
		vec4 marks[4];
		int nm = min(fs_mark_count(), 4);
		for (int i = 0; i < 4; i++)
		{
			vec3 m = i < nm ? fs_mark(i) : vec3(1000.0, 0.0, 0.0);
			marks[i] = vec4(viz_mark_colour(m.y), m.x);
		}
		float px = 1.2 / uTDOutputInfo.res.w, seen = 0.0;      // seen: how much of this pixel the nearer ridges have covered
		col = vec3(0.0);
		for (int k = 0; k < 240; k++)
		{
			float ago = first + float(k) * fine;
			if (ago > 11.6) break;
			float sc = Z0 / (ago * ZS + Z0);
			if (p.y > YH - (CAMH - AMP) * sc + px) continue;      // too high in the picture for this ridge at its loudest
			float f = p.x / sc / W + 0.5, hgt = 0.0;
			if (f > 0.0 && f < 1.0)
			{
				// three readings, a little apart, so the ridge bends between the bands and has no corners
				float e = 0.4 / float(FS_BANDS);
				hgt = (viz_spectrogram(f - e, ago) + 2.0 * viz_spectrogram(f, ago) + viz_spectrogram(f + e, ago)) * 0.25 * smoothstep(0.0, 0.05, f) * smoothstep(1.0, 0.95, f);
			}
			float yl = YH - (CAMH - pow(hgt, 1.6) * AMP) * sc;
			float cover = smoothstep(yl + px, yl - px, p.y);      // the ridge's edge is as soft as a pixel
			if (cover <= 0.0) continue;
			float dy = max(yl - p.y, 0.0) / sc;
			float ticks = floor((ago - since) / fine + 0.5), steps = ticks * 0.25;      // steps: half beats back from the last beat
			bool major = mod(ticks, 4.0) == 0.0;
			bool onBeat = beat && major && mod(steps, 2.0) == 0.0;
			bool one = onBeat && inBar > 0.0 && mod(inBar - 1.0 - steps * 0.5, 4.0) == 0.0;
			vec3 was = viz_heat(fs_history(FS_H_TENSION, ago));
			vec3 line = mix(was, white, (one ? 0.55 : 0.0) + 0.5 * hgt * hgt) * (one ? 1.5 : onBeat ? 0.85 : major ? 0.4 : 0.17) * (0.35 + 2.6 * hgt * hgt);
			for (int i = 0; i < 4; i++)
				if (major && abs(ago - marks[i].w) < dt * 0.5) line = marks[i].rgb * 3.2;
			float far = exp(-ago * 0.16);
			float pleat = pow(0.5 + 0.5 * cos(f * float(FS_BANDS) * TAU), 6.0);      // a fold down the slope for every band
			vec3 c = (line * exp(-dy / (major ? 0.008 : 0.0045)) + was * (0.04 + 0.30 * hgt * hgt) * exp(-dy / 0.12) + was * pleat * hgt * exp(-dy / 0.05) * 0.22) * far + mix(hot, VIZ_COBALT, 0.5) * 0.012 * far;
			c = mix(c, hot * 0.25, 1.0 - exp(-ago * 0.10));      // the far land sinks into the haze
			// the newest ridge is the sound itself: it takes the beat
			if (k == 0) c += white * exp(-dy / 0.006) * (0.5 + 1.5 * pulse);
			col += (1.0 - seen) * cover * c;
			seen += (1.0 - seen) * cover;
			if (seen > 0.995) break;
		}
		col += (1.0 - seen) * hot * exp(-(YH - p.y) * 40.0) * 0.5;      // past the last ridge: the haze under the horizon
		col += (sky - disc) * exp(-(YH - p.y) * 30.0) * 0.6;      // the sun's glow spills over the far land; the sun itself is behind it
	}
	col += white * rel.y * exp(-rel.x * 16.0) * 0.5;
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
