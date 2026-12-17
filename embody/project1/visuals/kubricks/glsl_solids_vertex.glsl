// stanley rubicks, the cube look: every particle as one square that faces the eye. the pixel shader finds the solid
// inside the square. the cast is placed here by rule: the cube of 27 jewels (each where the sim says it sits, turned
// by the slice that is turning this beat, the whole cube rolled and lifted with the beat) and the spectrum's columns.
// nothing here uses touchdesigner's camera: the eye is prism_camera, so the stage behind is drawn from the same place.
uniform sampler2D sFs, sPos, sVel, sSpin, sKind;
uniform vec4 uView;      // x: the picture's width over its height, y: 1 draws the scene's image in the floor, z: the picture's height in pixels
#define FS_TEX sFs
#define VIZ_NO_OUTPUT_INFO
#include <../../foresight/foresight_glsl>
#include <../viz_common>
#include <prism_scene>

out Solid
{
	vec3 world;             // where this corner of the square is
	flat vec3 centre;
	flat vec3 half3;        // the solid's half size along its own three axes
	flat mat3 turn;         // its own axes in the world
	flat vec3 colour;
	flat vec3 home;         // a jewel of the figure: its home in the cube
	flat vec4 look;         // shape, glow, 1 for black glass
} oSolid;

// how loud the part of the spectrum is that belongs to one place in the figure's cube, a little smoothed
float prism_cell_level(vec3 cell)
{
	int band = int((cell.y + 1.0) * 9.0 + (cell.z + 1.0) * 3.0 + cell.x + 1.0) * 64 / 27, row = FS_ROW_SPECTROGRAM + band;
	return (fs_band(band) + fs_row(row, 0.035) + fs_row(row, 0.07) + fs_row(row, 0.11)) * 0.25;
}

const float PILLAR = 0.6;      // the columns stay low, so the figure shows when it is down among them

// a quaternion as a turn
mat3 prism_quat(vec4 q)
{
	vec3 a = q.xyz * 2.0;
	float xx = q.x * a.x, yy = q.y * a.y, zz = q.z * a.z, xy = q.x * a.y, xz = q.x * a.z, yz = q.y * a.z, wx = q.w * a.x, wy = q.w * a.y, wz = q.w * a.z;
	return mat3(1.0 - yy - zz, xy + wz, xz - wy, xy - wz, 1.0 - xx - zz, yz + wx, xz + wy, yz - wx, 1.0 - xx - yy);
}

void main()
{
	int id = TDInstanceID();
	ivec2 px = ivec2(id % PR_W, id / PR_W);
	vec3 eye;
	mat3 cam;
	prism_camera(uView.y, eye, cam);
	float t = fs(FS_TIME), pulse = viz_pulse(6.0, 1.7), wind = viz_windup(2.0), phase = fs_beat();
	vec2 rel = viz_release();
	float kick = exp(-rel.x * 5.0) * rel.y;
	vec3 centre = vec3(0.0), half3 = vec3(0.0), axis = vec3(0.0, 1.0, 0.0), colour = vec3(1.0);
	float angle = 0.0, shape = SH_CUBE, glow = 0.0, glass = 0.0, meter = 0.0;
	mat3 own = mat3(1.0);
	vec3 home3 = vec3(0.0);
	bool posed = false;      // posed: its turn is 'own', not a turn about 'axis'
	bool alive = false;

	if (px.y < PR_CAST_ROW)
	{
		// ---- the particles the sim moves
		vec4 P = texelFetch(sPos, px, 0), V = texelFetch(sVel, px, 0), S = texelFetch(sSpin, px, 0), K = texelFetch(sKind, px, 0);
		float age = P.w, life = V.w;
		alive = age < life;
		centre = P.xyz;
		float pop = 1.0 + 0.9 * exp(-age * 9.0) * cos(age * 32.0);      // it arrives a little too big and settles
		float grow = smoothstep(0.0, 0.04, age) * smoothstep(life, life - 0.3, age);
		half3 = vec3(S.z * pop * grow * (1.0 + 0.22 * pulse));
		shape = S.w;
		angle = S.x;
		axis = normalize(vec3(hash21(vec2(px) + K.y), hash21(vec2(px) + K.y + 3.3), hash21(vec2(px) + K.y + 7.7)) - 0.5 + 1e-3);
		colour = prism_colour(K.x) * (K.z == PR_BAND ? 0.38 : 1.0);      // the fountains are the ground the rest stands on
		float band = fs_band(px.x / PR_BAND_COLS);
		glow = 2.0 * exp(-age * 6.0) + (K.z == PR_BAND ? 0.6 * band * band * band + (S.z < 0.013 ? 0.8 : 0.0) : 0.0) + 0.2 * pulse;
		glass = K.z == PR_LOW || K.z == PR_HIGH ? 2.0 : K.z == PR_BAND ? 5.0 : 0.0;      // the low and the high hits are gold, the fountains cut stones
		if (K.z == PR_BEAT) colour = PRISM_IVORY;                  // the beat's beads are pearls
	}
	else if (px.y == PR_CAST_ROW)
	{
		// ---- the cast: placed by rule from the clock and the spectrum
		int c = px.x;
		float inBar = fs(FS_BEAT_IN_BAR), bar = fs(FS_PHRASE_BAR);
		float step = fs(FS_BAR) * 4.0 + max(inBar, 1.0) - pow(1.0 - phase, 5.0);      // beats so far, each arriving fast and settling
		if (c == PR_CRYSTAL)
		{
			alive = true;
			centre = PR_HEART + vec3(0.0, 0.05 * sin(t * 0.9), 0.0);
			half3 = vec3(0.50 * (1.0 + 0.10 * pulse + 0.3 * kick - 0.22 * wind + 0.14 * fs(FS_LEVEL_LOW)));
			shape = SH_DODECA;
			axis = normalize(vec3(0.3, 1.0, 0.2));
			angle = step * TAU / 8.0;      // an eighth of a turn on every beat
			colour = viz_heat(fs(FS_TENSION));
			glow = 1.1 + 1.2 * fs(FS_TENSION) + 3.0 * kick + 1.6 * pulse + 2.0 * wind;
			glass = 1.0;
		}
		else if (c < PR_BARS)
		{
			// four satellites, one for each beat of the bar: the beat that is sounding is the big white one
			float i = float(c - PR_BEATS), a = TAU * i / 4.0 + t * 0.6;
			bool on = inBar == i + 1.0;
			alive = true;
			centre = PR_HEART + vec3(cos(a), 0.0, sin(a)) * 0.86;
			half3 = vec3(on ? 0.075 + 0.03 * pulse : 0.042);
			shape = SH_CUBE;
			axis = normalize(vec3(1.0, 1.0, 0.0));
			angle = step * TAU / 4.0 + i;
			colour = on ? vec3(1.0, 0.97, 0.9) : vec3(0.1, 0.3, 1.0);
			glow = on ? 2.5 : 0.3;
			colour = on ? PRISM_IVORY : prism_spectrum(0.15) * 0.7;
		}
		else if (c < PR_BARS + 8)
		{
			// eight more on a tilted ring, one for each bar of the phrase: lit as they pass
			float i = float(c - PR_BARS), a = TAU * i / 8.0 - t * 0.25;
			bool past = i < bar, now = i + 1.0 == bar;
			alive = true;
			centre = PR_HEART + prism_turn(vec3(1.0, 0.0, 0.0), 0.5) * vec3(cos(a), 0.0, sin(a)) * 1.2;
			half3 = vec3(now ? 0.06 + 0.02 * pulse : 0.036);
			shape = SH_OCTA;
			axis = vec3(0.0, 1.0, 0.0);
			angle = t * 0.8 + i;
			colour = past ? vec3(1.0, 0.45, 0.04) : vec3(0.35, 0.2, 0.9);
			glow = now ? 2.5 : past ? 0.9 : 0.2;
			colour = past ? PRISM_GOLD : prism_spectrum(0.15) * 0.7;
			glass = past ? 2.0 : 0.0;
		}
		else if (c >= PR_PILLARS && c < PR_PILLARS + 128)
		{
			// the spectrum itself: a pillar per band inside the fountains, as tall as the band is loud
			int i = c - PR_PILLARS, band = i / 2;
			float lv = fs_band(band), a = prism_band_angle(float(band), i % 2 == 0 ? 1.0 : -1.0), high = (0.03 + 0.5 * lv * lv) * PILLAR;
			alive = true;
			centre = vec3(sin(a), 0.0, cos(a)) * (PR_RING - 0.16) + vec3(0.0, high * 0.62, 0.0);
			half3 = vec3(0.042, high, 0.042);
			shape = SH_CUBE;
			angle = a;
			colour = prism_spectrum(float(band) / 63.0);
			glow = 0.12 + 2.4 * lv * lv * lv;
			colour = vec3(0.02);
			glass = 4.0;      // a black column capped in gold
		}
		else if (c >= PR_FORM && c < PR_FORM + PR_FORM_COUNT)
		{
			// the figure: one cube made of twenty-seven jewels. it is the one large thing here, and
			// it is built of the same solids as the rest. every beat one of its slices turns a quarter and settles; each
			// jewel belongs to a part of the spectrum and stands out from the cube as far as that part is loud; the beat
			// opens the joints a little, a warning closes them, and the moment throws the jewels apart before they come
			// back together
			home3 = prism_home(c - PR_FORM);
			vec4 self = texelFetch(sPos, ivec2(0, PR_SELF_ROW), 0), state = texelFetch(sSpin, px, 0);
			bool set = dot(state, state) > 0.5;
			vec3 cell = set ? texelFetch(sPos, px, 0).xyz : home3;      // where it is in the cube now: the turns add up
			mat3 turned = set ? prism_quat(state) : mat3(1.0);
			// this beat's slice, and how far it has turned: it arrives in the first part of the beat and settles
			vec3 along;
			float pick, way;
			prism_slice(self.x, along, pick, way);
			float q = max(t - self.w, 0.0) / (0.6 * clamp(fs_period(), 0.25, 1.0)), settle = 1.0 - exp(-4.0 * q) * cos(5.0 * q), gone = smoothstep(0.0, 1.0, q);
			bool turning = dot(cell, along) == pick;
			mat3 slice = turning ? prism_turn(along, way * settle * PI * 0.5) : mat3(1.0);
			// a jewel takes on the spectrum of the place the turn carries it to, so nothing jumps when the turn is done
			float lv = turning ? mix(prism_cell_level(cell), prism_cell_level(round(prism_turn(along, way * PI * 0.5) * cell)), gone) : prism_cell_level(cell);
			float spill = rel.y * exp(-rel.x * 2.6);
			// a really big moment (a build that lands, the low end coming back, the largest of the rest) blows the cube
			// apart: every jewel is thrown out along its own line, some further than others, hangs there, and is drawn
			// back, with a small squeeze as the cube closes. lesser moments only loosen it
			float power = smoothstep(0.75, 0.95, rel.y), far = hash21(cell.xy * 3.1 + cell.z * 7.7 + 0.5);
			float blast = power * (1.0 - exp(-rel.x * 22.0)) * (1.0 - smoothstep(0.45, 1.35, rel.x));
			float squeeze = power * 0.1 * sin(PI * sat((rel.x - 1.3) / 0.4));
			vec3 at = slice * cell;
			at = at * 0.25 * (1.0 + 0.06 * pulse - 0.05 * wind + 1.4 * spill * (1.0 - power) + (2.2 + 2.0 * far) * blast - squeeze) + (dot(cell, cell) > 0.0 ? normalize(at) * 0.11 * lv : vec3(0.0));
			// it rolls a quarter through the air on every beat and lands flat; the rolls add up
			float since = max(t - self.w, 0.0);
			vec4 rolled = texelFetch(sSpin, ivec2(PR_FORM + PR_FORM_COUNT, PR_CAST_ROW), 0);
			vec3 raxis;
			float rway;
			prism_roll(self.x, raxis, rway);
			mat3 whole = prism_turn(vec3(0.0, 1.0, 0.0), self.z) * prism_turn(raxis, rway * smoothstep(0.05, 0.85, clamp(since / clamp(fs_period(), 0.25, 1.0), 0.0, 1.0)) * PI * 0.5) * (dot(rolled, rolled) > 0.5 ? prism_quat(rolled) : mat3(1.0));
			if (dot(cell, cell) > 0.0) at -= normalize(at) * 0.11 * lv * sat(-(whole * normalize(at)).y * 2.0);      // nothing stands out downward, into the floor
			alive = true;
			centre = prism_hero(since) + vec3(0.0, 0.8 * blast, 0.0) + whole * at;      // blown apart, it is up in the air
			centre.y = mix(centre.y, max(centre.y, 0.12), sat(blast * 4.0));      // and nothing is thrown through the floor
			half3 = vec3(0.19 * (1.0 + 0.04 * pulse));
			shape = SH_CUBE;
			own = whole * slice * prism_turn(normalize(cell + vec3(0.3, 0.2, 0.1)), 2.5 * spill * (1.0 - power) + (4.0 + 5.0 * far) * blast) * turned;      // thrown apart, each tumbles on its way back
			posed = true;
			colour = PRISM_GOLD;
			glow = 0.3 + 1.2 * lv + 0.5 * pulse + 1.2 * blast;
			glass = 3.0;
			meter = lv;
		}
		if (c == PR_CRYSTAL) alive = false;
		if (c >= PR_BEATS && c < PR_BARS + 8) alive = false;      // no satellites: the figure keeps the beat itself
	}

	float reach = 1.25 * max(max(half3.x, max(half3.y, half3.z)), 0.62 * length(half3));      // a ball that holds the solid
	vec3 world = centre + (cam[0] * TDPos().x + cam[1] * TDPos().y) * reach;
	vec3 view = prism_project(world, eye, cam, uView.x);
	gl_Position = alive && view.z > 0.2 ? vec4(view.xy * view.z, 0.5 * view.z, view.z) : vec4(2.0, 2.0, 2.0, 1.0);
	oSolid.world = world;
	oSolid.centre = centre;
	oSolid.half3 = half3;
	oSolid.turn = posed ? own : prism_turn(axis, angle);
	oSolid.colour = colour;
	oSolid.home = home3;
	oSolid.look = vec4(shape, glow, glass, meter);
}
