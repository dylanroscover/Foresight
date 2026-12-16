// bloom: ink in a current. the picture is its own last frame, pushed along and fading (input 1 is a feedback top).
// a ring at the heart sheds ink every frame, pushed out by the spectrum, so each angle carries one band's last seconds
// outward; every hit thickens the ring where it sat in the stereo field. the current breathes out on every beat and turns
// the other way each bar; the flower has four, six or eight petals, changing every eight bars; the ink takes the colour
// of the strongest note.
// a warning turns the current round and draws everything in; the moment blows it out.
#define FS_TEX sTD2DInputs[0]
#include <../foresight/foresight_glsl>
#include <viz_common>

out vec4 fragColor;

// a colour for each of the twelve note classes, by fifths, along one run of colours: cobalt, violet, magenta, coral
vec3 note_colour(float n)
{
	float k = mod(n * 7.0, 12.0) / 11.0;
	return k < 0.33 ? mix(VIZ_COBALT, vec3(0.5, 0.15, 1.0), k / 0.33) : k < 0.66 ? mix(vec3(0.5, 0.15, 1.0), VIZ_MAGENTA, (k - 0.33) / 0.33) : mix(VIZ_MAGENTA, vec3(1.0, 0.3, 0.25), (k - 0.66) / 0.34);
}

void main()
{
	float t = fs(FS_TIME);
	float tension = fs(FS_TENSION), energy = fs(FS_ENERGY);
	float pulse = viz_pulse(7.0, 1.6);
	float wind = viz_windup(2.0);
	vec2 rel = viz_release();
	float kick = exp(-rel.x * 6.0) * rel.y;
	vec3 hot = viz_heat(tension), white = vec3(1.0, 0.97, 0.92);
	vec2 res = uTDOutputInfo.res.zw;
	vec2 p = viz_centred();
	float r = max(length(p), 1e-4), a = atan(p.y, p.x);

	// ---- the current: where this pixel's ink was a frame ago. it turns faster near the heart, so ink winds into arms;
	// the three colours ride it at very slightly different speeds, so edges split into fringes as they travel
	float turn = (mod(fs(FS_BAR), 2.0) < 1.0 ? 1.0 : -1.0) * (0.004 + 0.007 * energy) * 0.3 / (r + 0.14);
	float zoom = 1.0 - 0.017 - 0.030 * pulse - 0.07 * kick + 0.055 * wind;      // under 1 the ink flows out; a warning takes it over 1
	// the wander grows with the distance from the heart and a steady push leads away from it, or ink would pool there
	vec2 drift = 0.013 * r * (0.35 + energy) * vec2(TDSimplexNoise(vec3(p * 2.3, t * 0.13)), TDSimplexNoise(vec3(p * 2.3 + 31.0, t * 0.13)));
	vec2 q = rot(turn) * p * max(1.0 - 0.0018 / r, 0.0) + drift, sq = vec2(res.y / res.x, 1.0);
	vec3 ink = vec3(texture(sTD2DInputs[1], q * (zoom - 0.0002) * sq + 0.5).r, texture(sTD2DInputs[1], q * zoom * sq + 0.5).g, texture(sTD2DInputs[1], q * (zoom + 0.0002) * sq + 0.5).b);
	ink = max(ink * (0.990 - 0.03 * kick) - 0.0004, 0.0);

	// ---- new ink. the petals fold everything into a flower
	float petals = 4.0 + 2.0 * mod(floor(fs(FS_BAR) / 8.0), 3.0);
	float sector = TAU / petals;
	float af = abs(mod(a + 0.5 * sector, sector) - 0.5 * sector);       // this pixel's angle, folded into the first half petal
	float note = fs(FS_NOTE);
	vec3 key = note >= 0.0 ? note_colour(note) : hot;
	// the heart: a ring the spectrum pushes out, bass at the petal's middle, treble at its edge. it sheds a sheet of ink
	// every frame, so each angle carries one band's last seconds out with it
	float s = fs_spectrum(0.03 + 0.94 * af / (0.5 * sector));
	float ring = 0.05 + 0.10 * s * s + 0.012 * pulse;
	float dr = (r - ring) / 0.0026;
	ink += mix(key, white, 0.2 + 0.5 * s * s) * exp(-dr * dr) * (0.06 + 0.8 * s * s + 0.25 * pulse) * (0.35 + 0.65 * energy);
	// every hit thickens the ring where it sat: across the half petal by its place left to right, bigger for a bigger hit
	int n = min(fs_event_count(), 16);
	for (int i = 0; i < n; i++)
	{
		FsEvent e = fs_event(i);
		if (e.age > 0.05) break;
		float da = (af - (0.5 + 0.5 * e.pan) * 0.5 * sector) / (0.06 + 0.16 * e.size);
		float de = (r - ring - 0.004 - 0.02 * e.lane) / (0.004 + 0.008 * e.size);
		vec3 tint = e.lane < 0.5 ? mix(key, hot, 0.5) : e.lane > 1.5 ? mix(key, white, 0.6) : key;
		ink += tint * e.size * exp(-da * da - de * de) * (1.0 - e.age / 0.05) * 1.6;
	}
	// the moment: a ring of light thrown from the heart; a warning that came to nothing leaves a violet one
	ink += mix(white, hot, 0.6) * rel.y * exp(-rel.x * 60.0) * exp(-pow((r - 0.07) / 0.010, 2.0)) * 1.0;
	ink += vec3(0.45, 0.2, 1.0) * exp(-viz_fizzle() * 30.0) * exp(-pow((r - 0.07) / 0.02, 2.0)) * 1.5;

	fragColor = TDOutputSwizzle(vec4(min(ink, 12.0), 1.0));
}
