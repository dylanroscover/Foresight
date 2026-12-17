// stanley rubicks, the cube look: the stage. the dark and the black mirror floor are drawn from the same eye as the
// solids; then the solids' image in the floor (input 2) and the solids themselves (input 1) go on top. the dark is
// warm. on the floor every beat leaves a ring that runs out under the ring of pearls, a warning is a ring closing on
// the fountains that lands when the moment is due, and the moment sends a wave out.
#define FS_TEX sTD2DInputs[0]
#include <../../foresight/foresight_glsl>
#include <../viz_common>
#include <prism_scene>

out vec4 fragColor;

// a line of width 'wide' round x = 0, smooth at the size of a pixel there
float rule(float x, float wide) { return 1.0 - smoothstep(wide, wide + fwidth(x) * 1.3, abs(x)); }

void main()
{
	vec2 res = uTDOutputInfo.res.zw;
	vec3 eye;
	mat3 cam;
	prism_camera(0.0, eye, cam);
	vec3 rd = prism_ray(gl_FragCoord.xy / res * 2.0 - 1.0, cam, res.x / res.y);
	float t = fs(FS_TIME), tension = fs(FS_TENSION), energy = fs(FS_ENERGY);
	float pulse = viz_pulse(6.0, 1.7), wind = viz_windup(2.0);
	vec2 rel = viz_release();
	float kick = exp(-rel.x * 4.0) * rel.y;
	vec3 hot = viz_heat(tension), white = vec3(1.0, 0.97, 0.92);

	// ---- the dark: a little glow along the horizon, in the tension's colour
	vec3 col = mix(vec3(0.0015, 0.002, 0.005), vec3(0.004, 0.006, 0.016), exp(-abs(rd.y) * 6.0));
	col += hot * exp(-abs(rd.y) * 14.0) * (0.012 + 0.035 * energy + 0.10 * kick);

	col = vec3(dot(col, vec3(0.4, 0.4, 0.2))) * vec3(1.0, 0.93, 0.84);      // the dark is warm, not blue
	if (rd.y < -1e-4)
	{
		// ---- the floor
		float far = -eye.y / rd.y;
		vec3 hit = eye + rd * far;
		float r = length(hit.xz), a = atan(hit.x, hit.z);
		float depth = exp(-far * 0.07) * exp(-max(r - 2.0, 0.0) * 0.5);
		vec3 f = vec3(0.0);
		// every beat leaves a ring that runs out under the ring of beads
		int nb = min(fs_beat_count(), 4);
		for (int i = 0; i < nb; i++)
		{
			vec3 bt = fs_beat_at(i);
			if (bt.x > 1.2) break;
			float one = bt.y == 1.0 ? 1.0 : 0.0, v0 = 2.5 + 0.6 * one;
			f += white * (0.5 + 0.5 * one) * rule(r - 0.32 - v0 / 1.9 * (1.0 - exp(-1.9 * bt.x)), 0.004 + 0.004 * one) * exp(-bt.x * 3.0) * 0.7;
		}
		// a warning: a ring closes on the fountains and lands when the moment is due. the moment sends a wave out
		if (fs(FS_WARNING) > 0.5)
			f += mix(PRISM_GOLD, white, wind) * rule(r - PR_RING - 1.3 * min(fs(FS_WARNING_NEXT), 2.5), 0.008 + 0.01 * wind) * (1.0 + 4.0 * wind);
		f += mix(white, hot, 0.4) * rel.y * rule(r - rel.x * 4.5, 0.02 + 0.2 * rel.x) * exp(-rel.x * 2.5) * 2.0;
		f += vec3(0.25, 0.3, 0.5) * exp(-viz_fizzle() * 4.0) * rule(r - PR_RING, 0.03) * 1.5;
		// light under the crystal, and the scene's own image in the floor
		f += hot * exp(-r * r * 2.2) * (0.05 + 0.12 * pulse + 0.3 * kick + 0.1 * energy);
		vec4 image = texture(sTD2DInputs[2], vUV.st);
		vec3 spill = textureLod(sTD2DInputs[2], vUV.st, 4.0).rgb + textureLod(sTD2DInputs[2], vUV.st, 6.0).rgb;      // the same image, blurred: light on the floor
		float shine = 0.16 + 0.5 * pow(1.0 - abs(rd.y), 3.0);
		col = mix(col, vec3(0.003, 0.004, 0.010) + f + image.rgb * shine + spill * 0.10, depth);
	}

	// rays from the crystal: a few on every beat, a fan of them at the moment
	vec2 at = gl_FragCoord.xy / res * 2.0 - 1.0, from = at - prism_project(PR_HEART, eye, cam, res.x / res.y).xy;
	float fan = atan(from.y, from.x), out2 = length(from);
	float rays = pow(0.5 + 0.5 * TDSimplexNoise(vec3(cos(fan) * 5.0, sin(fan) * 5.0, t * 0.5)), 3.0) + 0.5 * pow(0.5 + 0.5 * TDSimplexNoise(vec3(cos(fan) * 14.0, sin(fan) * 14.0, 7.0 - t * 0.8)), 4.0);

	// a soft light on the dark behind the figure, so it stands clear, and the corners fall away
	col += vec3(0.055, 0.048, 0.040) * exp(-out2 * out2 * 1.3);
	col *= 1.0 - 0.3 * dot(at, at) * 0.5;
	vec4 solids = texture(sTD2DInputs[1], vUV.st);
	col = col * (1.0 - solids.a) + solids.rgb;
	col += mix(white, hot, 0.5) * rel.y * exp(-rel.x * 14.0) * 0.12 * exp(-out2 * 1.2);
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
