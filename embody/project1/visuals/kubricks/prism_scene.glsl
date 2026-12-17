// stanley rubicks, the cube look: what the sim, the solids and the stage agree on. include after foresight_glsl and
// viz_common. the look: a black mirror stage in gold, white and black. in the middle, one cube of 27 jewels: it lands
// on the beat and rolls a quarter through the air on each one, and on every beat one of its slices turns a quarter, so
// the turns add up. each side of the cube is a different stone set in gold. around it every hit throws solids, every
// band of the spectrum is a fountain of cut stones and a black column capped in gold, and every beat sends out a ring
// of pearls. the camera works in shots and cuts on phrase starts, half way through a phrase and when a build lands.
// the particles live in a 256 x 66 picture, one texel each:
//   rows  0 to 23   hits: two columns and 24 rows, 48 particles, for each of the last 128 hits
//   rows 24 to 55   spectrum: four columns and 32 rows, 128 particles, for each of the 64 bands
//   rows 56 to 63   beats: 32 columns and 8 rows, a ring of 256, for each of the last 8 beats
//   row  64         the cast, placed by rule and not simulated: the cube's 27 jewels and its roll, the spectrum's
//                   columns (the crystal and its satellites keep their columns but are not drawn)
//   row  65         what the sim keeps for itself
const int PR_W = 256, PR_H = 66;
const int PR_HIT_ROWS = 24, PR_HIT_COLS = 2, PR_HIT_SLOTS = 128;
const int PR_BAND_ROW = 24, PR_BAND_ROWS = 32, PR_BAND_COLS = 4;
const int PR_BEAT_ROW = 56, PR_BEAT_ROWS = 8, PR_BEAT_COLS = 32, PR_BEAT_SLOTS = 8;
const int PR_CAST_ROW = 64, PR_SELF_ROW = 65;
// the cast's columns: the crystal, 4 beat satellites, 8 bar satellites, 128 pillars
const int PR_CRYSTAL = 0, PR_BEATS = 1, PR_BARS = 5, PR_PILLARS = 16, PR_FORM = 144, PR_FORM_COUNT = 27;
// what a particle is: the three lanes of hits, a spectrum band's, a beat ring's
const float PR_LOW = 0.0, PR_MID = 1.0, PR_HIGH = 2.0, PR_BAND = 3.0, PR_BEAT = 4.0;
const float SH_CUBE = 0.0, SH_TETRA = 1.0, SH_OCTA = 2.0, SH_HEX = 3.0, SH_DODECA = 4.0, SH_SPHERE = 5.0;
const float PR_RING = 1.0;                       // the radius of the spectrum's ring on the floor
const vec3 PR_HEART = vec3(0.0, 1.32, 0.0);      // where the crystal floats: over the fountains, so nothing hides it
float PR_FOV = 0.27;                       // the tangent of half the field of view

// the camera. 'mirror' 1 gives the eye's image under the floor: drawing the scene from there is drawing its reflection
// which shot is on: a number that changes at every cut. the camera works in shots, as a film does, and cuts on the key
// moments of the song: the start of a phrase, half way through it, and the moment a build lands (that shot holds four
// bars, and is named by the bar the moment fell in: the engine marks a landing twice a few frames apart with different
// sizes, and both fall in the same bar. the bar channel counts whole bars, so viz_bar adds the way through this one)
float prism_cut()
{
	float t = fs(FS_TIME), period = fs_period(), place = fs(FS_PHRASE_BAR);
	vec2 rel = viz_release();
	if (period > 0.0 && rel.x < 16.0 * period) return 1000.0 + floor(fs(FS_BAR) + viz_bar() - rel.x / (4.0 * period) + 0.5);
	if (place > 0.0) return floor((fs(FS_BAR) - place) / 8.0 + 0.5) * 2.0 + floor((place - 1.0) / 4.0);
	return period > 0.0 ? floor(fs(FS_BAR) / 4.0) : floor(t / 8.0);
}
// the eye, and its right, up and forward, for the shot that is on. the kind of shot is picked by chance at every cut,
// never the same twice running. inside a shot everything moves slowly and only with the song's time, so nothing
// twitches; every shot leans in on the beat and pulls back for a warning. 'mirror' gives the eye's image under the floor
void prism_camera(float mirror, out vec3 eye, out mat3 basis)
{
	const float SHOT_KINDS = 9.0;
	float t = fs(FS_TIME), cut = prism_cut();
	vec4 h = vec4(hash11(cut * 1.37 + 0.11), hash11(cut * 2.71 + 5.3), hash11(cut * 4.19 + 9.7), hash11(cut * 0.73 + 2.9));
	float kind = floor(h.x * SHOT_KINDS);
	if (kind == floor(hash11((cut - 1.0) * 1.37 + 0.11) * SHOT_KINDS)) kind = mod(kind + 1.0, SHOT_KINDS);
	float ang = h.z * TAU, drift = (h.y < 0.5 ? -1.0 : 1.0) * t, sway = sin(t * 0.21 + h.w * TAU);
	float dist = 5.3, high = 1.4, lens = 0.27;
	vec3 aim = PR_HEART;
	if (kind == 0.0) ang += 0.10 * drift;                                                                              // orbit: round the stage
	else if (kind == 1.0) { dist = 8.2; high = 2.3; lens = 0.25; ang += 0.03 * drift; aim = vec3(0.0, 0.7, 0.0); }     // wide: all of it, with air round it
	else if (kind == 2.0) { dist = 2.5; high = 1.55 + 0.25 * sway; lens = 0.30; ang += 0.16 * drift; }                 // close up: the figure
	else if (kind == 3.0)
	{
		// telephoto: from far off, flattened, panning slowly across
		dist = 11.0; high = 1.0; lens = 0.105; ang += 0.02 * drift;
		aim = vec3(0.0, 0.85, 0.0) + vec3(cos(ang), 0.0, -sin(ang)) * 0.5 * sway;
	}
	else if (kind == 4.0) { dist = 0.6; high = 7.0; lens = 0.26; ang += 0.08 * drift; aim = vec3(0.0); }               // top down, turning
	else if (kind == 5.0) { dist = 4.4 + 0.8 * sway; high = 4.0 + 0.6 * sin(t * 0.17); lens = 0.30; ang += 0.14 * drift; aim = vec3(0.0, 0.95, 0.0); }      // drone: high, circling, rising and sinking
	else if (kind == 6.0) { dist = 4.6; high = 0.22; lens = 0.33; ang += 0.05 * drift; aim = vec3(0.0, 1.05, 0.0); }   // low: from the floor, looking up
	else if (kind == 7.0) { dist = 4.6 + 2.2 * sin(t * 0.3 + h.w * TAU); high = 1.3; ang += 0.02 * drift; }            // dolly: in and out along one line
	else { dist = 6.0; high = 1.7; lens = 0.24 + 0.10 * sin(t * 0.33 + h.w * TAU); ang += 0.02 * drift; }              // zoom: standing still, the lens moving
	vec2 rel = viz_release();
	dist *= 1.0 - 0.012 * viz_pulse(6.0, 1.6) - 0.05 * exp(-rel.x * 3.0) * rel.y + 0.05 * viz_windup(2.0);
	eye = vec3(sin(ang) * dist, high, cos(ang) * dist);
	vec3 f = normalize(aim - eye);
	vec3 r = normalize(cross(f, abs(f.y) > 0.97 ? vec3(sin(ang), 0.0, cos(ang)) : vec3(0.0, 1.0, 0.0))), u = cross(r, f);      // looking straight down, 'up' is the way the eye stands off
	if (mirror > 0.5) { eye.y = -eye.y; r.y = -r.y; u.y = -u.y; f.y = -f.y; }
	basis = mat3(r, u, f);
	PR_FOV = lens;
}
// a point in the picture: x and y from -1 to 1, and its distance along the view
vec3 prism_project(vec3 p, vec3 eye, mat3 basis, float aspect)
{
	vec3 v = (p - eye) * basis;
	return vec3(v.x / (v.z * PR_FOV * aspect), v.y / (v.z * PR_FOV), v.z);
}
vec3 prism_ray(vec2 at, mat3 basis, float aspect) { return normalize(basis * vec3(at.x * PR_FOV * aspect, at.y * PR_FOV, 1.0)); }

// a turn by 'a' radians about an axis
mat3 prism_turn(vec3 k, float a)
{
	float c = cos(a), s = sin(a), m = 1.0 - c;
	return mat3(c + k.x * k.x * m, k.y * k.x * m + k.z * s, k.z * k.x * m - k.y * s,
	            k.x * k.y * m - k.z * s, c + k.y * k.y * m, k.z * k.y * m + k.x * s,
	            k.x * k.z * m + k.y * s, k.y * k.z * m - k.x * s, c + k.z * k.z * m);
}

// where a band stands round the ring: the lowest at the front, the highest at the back, the same on both sides
// (side 1 or -1). the place on the floor is (sin, 0, cos) of this
// the figure's cube: which slice turns on beat number 'count': across which axis, which of the three, which way
void prism_slice(float count, out vec3 along, out float pick, out float way)
{
	int ax = int(mod(count, 3.0));
	along = vec3(ax == 0, ax == 1, ax == 2);
	pick = floor(hash11(count * 1.618) * 3.0) - 1.0;
	way = hash11(count + 7.7) < 0.5 ? -1.0 : 1.0;
}
// a jewel's home in the cube: -1, 0 or 1 each way
vec3 prism_home(int i) { return vec3(float(i % 3), float((i / 3) % 3), float(i / 9)) - 1.0; }
// the figure is never still. its height is the music's: in one phrase it bounces, landing in the middle of the ring on
// every beat and going higher the louder the music is; in the next it floats and rides the energy and the beat; it
// eases from one to the other over the phrase's first bar. a warning lifts it to hover, and the moment drops it.
// 'since': seconds since the last beat, which the sim keeps. everything it reads is already smooth, so it never jitters
const float PR_REST = 0.37;      // the height of the cube's middle when it stands on the floor
vec3 prism_hero(float since)
{
	float period = fs_period(), t = fs(FS_TIME), energy = fs(FS_ENERGY), hold = smoothstep(0.0, 1.0, viz_windup(2.0));
	vec2 rel = viz_release();
	float ph = clamp(since / clamp(period, 0.25, 1.0), 0.0, 1.0);
	float hop = period > 0.0 ? (0.22 + 0.95 * energy) * 4.0 * ph * (1.0 - ph) : 0.25 + 0.05 * sin(t * 1.3);
	float ride = 0.45 + 0.75 * energy + 0.16 * viz_pulse(2.5, 1.5) + 0.18 * sin(t * 0.8);
	// which of the two this phrase is, and how far the change to it has come
	float place = fs(FS_PHRASE_BAR), move = smoothstep(0.0, 1.0, min(place > 0.0 ? viz_phrase() * 8.0 : 1.0, 1.0));
	bool riding = mod(floor((fs(FS_BAR) - max(place, 1.0)) / 8.0 + 0.5), 2.0) >= 1.0;
	float lift = mix(riding ? hop : ride, riding ? ride : hop, move);
	float held = 1.15 + 0.012 * sin(t * 31.0);      // hovering, with a tremble
	return vec3(0.0, PR_REST + mix(lift, held, hold) + held * (rel.y * exp(-rel.x * 14.0) + exp(-viz_fizzle() * 6.0)) * (1.0 - hold), 0.0);
}
// its roll through the air on beat number 'count': about which level axis, which way
void prism_roll(float count, out vec3 axis, out float way)
{
	axis = mod(count, 2.0) < 1.0 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
	way = hash11(count * 2.3 + 1.1) < 0.5 ? -1.0 : 1.0;
}

float prism_band_angle(float band, float side) { return side * (0.03 + 0.94 * (band + 0.5) / 64.0) * PI; }

// the palette: gold and white over black. the spectrum's colours, low to high, run from brass to champagne
vec3 prism_spectrum(float u) { return mix(vec3(0.62, 0.48, 0.28), vec3(0.86, 0.80, 0.68), sat(u)); }
const vec3 PRISM_GOLD = vec3(1.0, 0.70, 0.26), PRISM_IVORY = vec3(0.92, 0.90, 0.86);
// a particle's colour from its code: 0 to 1 the low hits and 1.5 to 2 the high hits and beat rings (gold), 1 to 1.5 the
// mid hits (white), and from 2 the spectrum's colour for the band (code - 2)
vec3 prism_colour(float code)
{
	if (code >= 2.0) return prism_spectrum(code - 2.0);
	return code >= 1.0 && code < 1.5 ? PRISM_IVORY : PRISM_GOLD;
}
// the tension's colour: a cool grey when calm, amber when it is high
vec3 prism_heat(float t) { return mix(vec3(0.30, 0.30, 0.36), vec3(1.0, 0.62, 0.25), sat(t)); }
#define viz_heat prism_heat
