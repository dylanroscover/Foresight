// stanley rubicks, the cube look: the solid inside each square. a ray from the eye through this pixel is turned into
// the solid's own space, cut against the solid's planes and walked the last short way to its softened surface. every
// solid but the ball is a handful of planes joined softly, so its bevels, its faces and the lines on them all come
// from the same few numbers. the materials, in gold, white and black: gold for the low and the high hits, white for
// the mid hits, pearls for the beat's rings, cut stones for the fountains, black columns capped in gold, and the
// cube's jewels, each side of the cube a different stone set in gold (white marble, black marble veined with gold,
// polished gold, brushed brass, mother of pearl, onyx).
uniform sampler2D sFs;
uniform vec4 uView;      // x: the picture's width over its height, y: 1 draws the scene's image in the floor, z: the picture's height in pixels, w: samples a pixel
#define FS_TEX sFs
#define VIZ_NO_OUTPUT_INFO
#include <../../foresight/foresight_glsl>
#include <../viz_common>
#include <prism_scene>

in Solid
{
	vec3 world;
	flat vec3 centre;
	flat vec3 half3;
	flat mat3 turn;
	flat vec3 colour;
	flat vec3 home;
	flat vec4 look;
} iSolid;

layout(location = 0) out vec4 oFragColor[TD_NUM_COLOR_BUFFERS];

// the planes of each solid: which way a face looks, and how far out it sits for a solid of size 1
const float A = 0.57735, B = 0.52573, C = 0.85065, D = 0.86603;
const vec4 PLANES[38] = vec4[38](
	vec4(1, 0, 0, 0.62), vec4(-1, 0, 0, 0.62), vec4(0, 1, 0, 0.62), vec4(0, -1, 0, 0.62), vec4(0, 0, 1, 0.62), vec4(0, 0, -1, 0.62),            // cube
	vec4(A, A, A, 0.36), vec4(A, -A, -A, 0.36), vec4(-A, A, -A, 0.36), vec4(-A, -A, A, 0.36),                                                  // tetrahedron
	vec4(A, A, A, 0.6), vec4(A, A, -A, 0.6), vec4(A, -A, A, 0.6), vec4(A, -A, -A, 0.6),
	vec4(-A, A, A, 0.6), vec4(-A, A, -A, 0.6), vec4(-A, -A, A, 0.6), vec4(-A, -A, -A, 0.6),                                                    // octahedron
	vec4(1, 0, 0, 0.62), vec4(0.5, 0, D, 0.62), vec4(-0.5, 0, D, 0.62), vec4(-1, 0, 0, 0.62), vec4(-0.5, 0, -D, 0.62), vec4(0.5, 0, -D, 0.62),
	vec4(0, 1, 0, 0.5), vec4(0, -1, 0, 0.5),                                                                                                   // six-sided prism
	vec4(0, B, C, 0.8), vec4(0, B, -C, 0.8), vec4(0, -B, C, 0.8), vec4(0, -B, -C, 0.8), vec4(B, C, 0, 0.8), vec4(B, -C, 0, 0.8),
	vec4(-B, C, 0, 0.8), vec4(-B, -C, 0, 0.8), vec4(C, 0, B, 0.8), vec4(C, 0, -B, 0.8), vec4(-C, 0, B, 0.8), vec4(-C, 0, -B, 0.8));          // dodecahedron
const ivec2 RANGE[5] = ivec2[5](ivec2(0, 6), ivec2(6, 4), ivec2(10, 8), ivec2(18, 8), ivec2(26, 12));

float reach_of(vec4 pl, int kind, vec3 half3) { return pl.w * (kind == 0 ? dot(abs(pl.xyz), half3) : half3.x); }

// how far 'p' is outside the solid (under 0: inside). also the way the surface faces there, which face is nearest, and
// how far in the point is from that face's border
float solid(vec3 p, int kind, vec3 half3, float soft, out vec3 n, out int face, out float inset)
{
	float d[12];
	ivec2 r = RANGE[kind];
	float top = -1e9, next = -1e9;
	face = 0;
	for (int i = 0; i < r.y; i++)
	{
		vec4 pl = PLANES[r.x + i];
		d[i] = dot(pl.xyz, p) - reach_of(pl, kind, half3);
		if (d[i] > top) { next = top; top = d[i]; face = i; }
		else next = max(next, d[i]);
	}
	float sum = 0.0;
	n = vec3(0.0);
	for (int i = 0; i < r.y; i++)
	{
		float w = exp(soft * (d[i] - top));
		sum += w;
		n += w * PLANES[r.x + i].xyz;
	}
	n = normalize(n);
	inset = top - next;
	return top + log(sum) / soft;
}

float stroke(float x, float at, float wide, float px) { return 1.0 - smoothstep(wide, wide + px * 1.4, abs(x - at)); }

// what a shiny surface sees: the dark, the horizon's glow, and lamps as in a studio: a soft one overhead, cold strips
// part of the way up, a warm one low down
vec3 room(vec3 r, vec3 hot)
{
	float turn = atan(r.x, r.z);
	vec3 c = mix(vec3(0.004, 0.006, 0.02), hot * 0.4 + vec3(0.03, 0.05, 0.12), exp(-abs(r.y) * 3.0));
	c += vec3(1.0, 0.96, 0.9) * smoothstep(0.78, 0.93, r.y) * 1.6;
	c += vec3(0.72, 0.84, 1.0) * exp(-pow((r.y - 0.3) / 0.07, 2.0)) * smoothstep(0.2, 0.9, 0.5 + 0.5 * sin(turn * 3.0)) * 0.9;
	c += vec3(1.0, 0.62, 0.32) * exp(-pow((r.y + 0.12) / 0.05, 2.0)) * smoothstep(0.3, 0.9, 0.5 + 0.5 * cos(turn * 2.0 + 1.0)) * 0.6;
	return c;
}

// the crystal's faces are instruments: on each, a ring of sixteen marks that stand out as far as sixteen bands of the
// spectrum are loud (the twelve faces share the 64 bands round), two fine circles, and a dot that takes the beat
vec3 dial(vec3 p, int face, float size, float px, vec3 hot)
{
	vec3 nf = PLANES[26 + face].xyz;
	vec3 u = normalize(cross(nf, abs(nf.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0))), v = cross(nf, u);
	vec2 q = vec2(dot(p, u), dot(p, v)) / size;
	float r = length(q), a = atan(q.y, q.x) / TAU + 0.5, w = px / size;
	float cell = a * 16.0, mark = floor(cell);
	int band = int(mod(float(face) * 16.0 + mark * 4.0 + float(face), 64.0));
	float lv = fs_band(band);
	float across = abs(fract(cell) - 0.5) * r * TAU / 16.0;      // how far from the middle of the mark, along the ring
	float bar = (1.0 - smoothstep(0.012, 0.012 + w * 1.4, across)) * step(0.20, r) * (1.0 - smoothstep(0.215 + 0.19 * lv, 0.215 + 0.19 * lv + w * 1.4, r));
	float dot1 = 0.03 + 0.05 * viz_pulse(7.0, 1.6);
	// in relief: x is where the gold lies (the marks and two fine circles), y the stone in the middle
	return vec3(max(bar, max(stroke(r, 0.185, 0.005, w), stroke(r, 0.425, 0.005, w))), 1.0 - smoothstep(dot1, dot1 + w * 1.4, r), 0.0);
	vec3 c = prism_spectrum(float(band) / 63.0) * bar * (0.5 + 2.0 * lv);
	c += hot * (stroke(r, 0.185, 0.004, w) + stroke(r, 0.425, 0.004, w) * 0.6) * 0.9;
	c += mix(hot, vec3(1.0), 0.5) * (1.0 - smoothstep(dot1, dot1 + w * 1.4, r)) * 1.6;
	return c;
}

void main()
{
	vec3 eye;
	mat3 cam;
	prism_camera(uView.y, eye, cam);
	bool mirror = uView.y > 0.5;
	vec3 rd = normalize(iSolid.world - eye);
	vec3 ro = (eye - iSolid.centre) * iSolid.turn, dir = rd * iSolid.turn;      // the ray in the solid's own axes
	vec3 half3 = iSolid.half3;
	float size = min(half3.x, min(half3.y, half3.z)), shape = iSolid.look.x;
	float px = length(ro) * 2.0 * PR_FOV / uView.z;      // the size of a pixel out there
	vec3 n;
	int face = 0;
	float inset = 1e3, t, cover = 1.0;
	if (shape == SH_SPHERE)
	{
		float rad = 0.8 * size, b = dot(ro, dir), dd = b * b - dot(ro, ro) + rad * rad;
		if (dd < 0.0)
		{
			cover = 1.0 - (sqrt(dot(ro, ro) - b * b) - rad) / px;      // a near miss still covers part of the pixel
			if (cover <= 0.0) discard;
			dd = 0.0;
		}
		t = -b - sqrt(dd);
		n = normalize(ro + dir * t);
	}
	else
	{
		// where the ray enters and leaves the solid's planes, pushed out by a pixel: most of the square leaves here
		int kind = int(shape);
		ivec2 r = RANGE[kind];
		float tin = 0.0, tout = 1e9;
		for (int i = 0; i < r.y; i++)
		{
			vec4 pl = PLANES[r.x + i];
			float slope = dot(pl.xyz, dir), gap = reach_of(pl, kind, half3) + px - dot(pl.xyz, ro);
			if (slope < -1e-6) tin = max(tin, gap / slope);
			else if (slope > 1e-6) tout = min(tout, gap / slope);
			else if (gap < 0.0) tout = -1.0;
		}
		if (tin > tout) discard;
		// then walk the short way in to the softened surface
		float dist = 1.0, near = 1e9, eps = 0.0015 * size;
		t = tin;
		for (int i = 0; i < 10; i++)
		{
			dist = solid(ro + dir * t, kind, half3, 20.0 / size, n, face, inset);
			near = min(near, dist);
			if (dist < eps || t > tout) break;
			t += dist;
		}
		if (dist >= eps)
		{
			cover = 1.0 - near / px;
			if (cover <= 0.0) discard;
		}
	}
	vec3 p = ro + dir * t, N = normalize(iSolid.turn * n), P = eye + rd * t, V = -rd;

	// ---- light: a warm key, a cold fill, and what the surface sees of the room
	vec3 key = normalize(vec3(0.5, 0.8, 0.35)), fill = normalize(vec3(-0.6, 0.25, -0.5));
	vec3 R = reflect(rd, N);
	float up = N.y;
	if (mirror) { key.y = -key.y; fill.y = -fill.y; up = -up; R.y = -R.y; }
	vec3 base = iSolid.colour, white = vec3(1.0, 0.97, 0.92), hot = viz_heat(fs(FS_TENSION));
	// glass: the crystal and the figure's jewels, black and shiny. metal: gold
	float glow = iSolid.look.y, glass = iSolid.look.z == 1.0 || iSolid.look.z == 3.0 ? 1.0 : 0.0, metal = iSolid.look.z == 2.0 ? 1.0 : 0.0;
	vec3 body = base * mix(1.0, 0.025, glass);
	vec3 col = body * (mix(vec3(0.02, 0.02, 0.05), vec3(0.10, 0.12, 0.2), up * 0.5 + 0.5)
		+ max(dot(N, key), 0.0) * vec3(1.0, 0.95, 0.88) * 1.05 + max(dot(N, fill), 0.0) * vec3(0.3, 0.45, 1.0) * 0.4);
	col += white * pow(max(dot(N, normalize(key + V)), 0.0), 120.0) * 0.7;
	float graze = pow(1.0 - max(dot(N, V), 0.0), 4.0);
	col += room(R, hot) * mix(0.03 + 0.5 * graze, 0.10 + 0.9 * graze, glass);

	// ---- lines: a thin one along every edge, and each face's own outline twice more inside it (on solids big enough
	// to show it). they are quiet until the music lights them: 'glow' is the particle's youth, its band's level, the beat
	float wide = max(0.014 * size, 0.6 * px);
	float rim = 1.0 - smoothstep(wide * 1.6, wide * 1.6 + px * 1.4, inset);
	float show = smoothstep(5.0, 14.0, size / px);
	float inner = (stroke(inset, 0.27 * size, wide, px) * 0.8 + stroke(inset, 0.54 * size, wide, px) * 0.5) * show * (1.0 - glass);
	// gold has no colour of its own: it shows the room, tinted, and deeper where the room is dark
	vec3 seen = room(R, hot) * 1.5 + vec3(0.9, 0.86, 0.8) * smoothstep(-0.35, 0.85, R.y) * 0.75 + 0.03;
	vec3 gold = pow(vec3(1.0, 0.66, 0.22), vec3(1.0 + 0.8 * (1.0 - sat(dot(seen, vec3(0.33)))))) * seen + white * pow(max(dot(N, normalize(key + V)), 0.0), 90.0) * 0.9;
	if (metal > 0.5) col = gold;
	// a seam cut round every face, on solids big enough to show it, and edges that take the light
	col *= 1.0 - 0.6 * stroke(inset, 0.27 * size, wide, px) * show * (1.0 - glass);
	col += white * rim * 0.05 * (1.0 - glass);
	// a new solid catches the light as it arrives, and the beat lifts them all a little
	col *= 1.0 + 0.3 * min(glow, 2.0) * (1.0 - glass);
	if (iSolid.look.z == 4.0 && n.y > 0.7) col = gold * (1.0 + 0.3 * min(glow, 3.0));      // a column of the spectrum: black, capped in gold
	// the fountains are cut stones: dark until a facet catches a lamp, then white, with a little fire
	if (iSolid.look.z == 5.0) col = (room(R, hot) * 2.2 + white * pow(max(dot(N, normalize(key + V)), 0.0), 30.0) * 2.5 + 0.02) * (0.85 + 0.15 * cos(vec3(0.0, 2.1, 4.2) + 9.0 * dot(N, V)));
	if (iSolid.look.z == 3.0)
	{
		// a jewel of the figure. the faces that lie on the outside of the cube when it is whole are stones set in gold,
		// a different one for each side of the cube: white marble, black marble, polished gold, brushed brass, mother
		// of pearl, onyx. the faces that meet inside it are onyx too
		float frame = 1.0 - smoothstep(0.07 * size, 0.07 * size + px * 1.4, inset);
		vec3 slab = (iSolid.home * 0.25 + p) * 4.0;      // the stone runs on from jewel to jewel while the cube is whole
		float vein = pow(1.0 - abs(TDSimplexNoise(slab * 1.6 + TDSimplexNoise(slab * 0.9 + 4.0) * 0.9)), 16.0) + 0.6 * pow(1.0 - abs(TDSimplexNoise(slab * 4.3 + 9.0)), 26.0);
		vec3 shine = room(R, hot) * (0.06 + 0.7 * graze) + white * pow(max(dot(N, normalize(key + V)), 0.0), 160.0) * 0.6;      // polish
		float lit = 0.10 + 0.9 * max(dot(N, key), 0.0) + 0.25 * max(dot(N, fill), 0.0);
		vec3 stone = vec3(0.012) * lit + shine, inlay = gold;
		if (dot(iSolid.home, PLANES[face].xyz) > 0.5)
		{
			if (face == 0) stone = mix(vec3(0.86, 0.85, 0.82), vec3(0.34, 0.32, 0.30), sat(vein)) * lit + shine;                 // white marble
			else if (face == 1) stone = mix(vec3(0.014), vec3(0.95, 0.66, 0.25), sat(vein * 0.8)) * lit + shine;                  // black marble veined with gold
			else if (face == 2) { stone = gold; inlay = vec3(0.012) * lit + shine; }                                                // polished gold
			else if (face == 3)
			{
				// brushed brass: soft, with a grain
				stone = vec3(0.92, 0.74, 0.44) * (0.10 + 0.55 * lit + room(R, hot) * 0.5) * (0.86 + 0.14 * TDSimplexNoise(vec2(p.x * 420.0, p.z * 9.0)));
				inlay = vec3(0.012) * lit + shine;
			}
			else if (face == 4) stone = (vec3(0.88, 0.86, 0.84) + 0.10 * cos(vec3(0.0, 2.1, 4.2) + 7.0 * dot(N, V) + slab.x * 3.0 + slab.y * 2.0)) * (0.25 + 0.75 * lit) + shine * 1.3;      // mother of pearl
			// the band it carries, inlaid in the middle of the stone: a square that grows as the band gets louder
			stone = mix(stone, inlay, smoothstep(0.0, px * 1.4, inset - 0.62 * size * (0.86 - 0.62 * sat(iSolid.look.w * 1.25))));
		}
		col = mix(stone, gold * (1.0 + 0.25 * min(glow, 3.0)), frame);
	}

	// ---- distance takes it into the dark
	col = mix(vec3(0.004, 0.006, 0.016), col, exp(-max(t - length(eye) + 1.8, 0.0) * 0.10));      // counted from the stage, so a far shot is no darker
	float fade = mirror ? exp(-max(P.y, 0.0) * 1.2) : 1.0;
	oFragColor[0] = TDOutputSwizzle(vec4(col * fade, fade));
	gl_FragDepth = clamp(t / 40.0, 0.0, 0.9999);
	// part of a pixel: light that share of the samples, so edges come out smooth without shading each sample
	int count = int(clamp(cover, 0.0, 1.0) * uView.w + 0.5);
	gl_SampleMask[0] = (1 << count) - 1;
}
