// foresight panel: everything the listener publishes, on one 1280 x 720 instrument, drawn pixel for pixel.
// input 0 is the operator's texture, read through foresight.glsl. inputs 1 to 3 are text: the labels, the name
// in the header, the track's name. the text is white on nothing; this shader gives it its colour.
// layout is in whole pixels from the top left (q); straight edges are comparisons, never blends.
#define FS_TEX sTD2DInputs[0]
#include <foresight_glsl>

uniform vec4 uInk, uPaper, uOrange, uCobalt, uMagenta, uViolet, uCyan, uYellow;
uniform vec4 uSet;      // x: tension over which a warning may come
layout(location = 0) out vec4 fragColor;

const ivec2 RES = ivec2(1280, 720);
const float PI = 3.14159265;
// the stage
const ivec4 STAGE = ivec4(320, 64, 640, 376);      // x, y, w, h
const vec2 CENTRE = vec2(640.0, 252.0);
// the score: the last seconds scroll left to the now line; right of it is what is expected
const int SC_X0 = 88, SC_NOW = 1000, SC_X1 = 1256, SC_Y = 576;
const float SC_PPS = 114.0;                         // pixels per second
const float HARD = 0.25;      // a hit this hard or harder shows bright in the score
// the score's hit rows from the top, and the lamps in the channels' order: the history row and the colour of each
const int SCORE_ROW[4] = int[4](FS_H_HAT, FS_H_SNARE, FS_H_KICK, FS_H_BASS), SCORE_BAND[4] = int[4](3, 2, 0, 1), SCORE_INST[4] = int[4](2, 1, 0, 3);
const int LAMP_ROW[4] = int[4](FS_H_KICK, FS_H_SNARE, FS_H_HAT, FS_H_BASS), LAMP_BAND[4] = int[4](0, 2, 3, 1);

bool box(ivec2 q, int x, int y, int w, int h) { return q.x >= x && q.x < x + w && q.y >= y && q.y < y + h; }
bool frame(ivec2 q, int x, int y, int w, int h) { return box(q, x, y, w, h) && !box(q, x + 1, y + 1, w - 2, h - 2); }

// seven square-cut bars in a cell of w x h, each t thick. l counts from the cell's bottom left.
// bits: 1 top, 2 upper right, 4 lower right, 8 bottom, 16 lower left, 32 upper left, 64 middle
bool bars(int m, ivec2 l, int w, int h, int t)
{
	if (l.x < 0 || l.y < 0 || l.x >= w || l.y >= h) return false;
	int mid = (h - t) / 2;
	bool left = l.x < t, right = l.x >= w - t, upper = l.y >= mid, lower = l.y < mid + t;
	return ((m & 1) != 0 && l.y >= h - t) || ((m & 2) != 0 && right && upper) || ((m & 4) != 0 && right && lower) || ((m & 8) != 0 && l.y < t)
		|| ((m & 16) != 0 && left && lower) || ((m & 32) != 0 && left && upper) || ((m & 64) != 0 && l.y >= mid && l.y < mid + t);
}
const int DIGIT[10] = int[10](0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F);

// a number in those digits: n whole places and dec decimals, cells of w x h, bars t thick, g between cells,
// o its top left. leading zeros stay dark; under 0 draws dashes. flush: the first bar that shows sits on o.x
// (empty leading cells are skipped, and a one is a single bar at the right of its cell)
bool number(ivec2 q, ivec2 o, float v, int n, int dec, int w, int h, int t, int g, bool flush)
{
	ivec2 l = q - o;
	if (l.y < 0 || l.y >= h || l.x < 0) return false;
	int scale = 1, cap = 1;
	for (int i = 0; i < dec; i++) scale *= 10;
	for (int i = 0; i < n + dec; i++) cap *= 10;
	int V = clamp(int(v * float(scale) + 0.5), 0, cap - 1);
	if (flush && v >= 0.0)
	{
		int W = V / scale, places = 1, top = 1;
		for (int i = 1; i < n; i++) if (W >= top * 10) { top *= 10; places++; }
		l.x += (n - places) * (w + g) + (W / top == 1 ? w - t : 0);
	}
	int whole = n * (w + g), cx, slot;
	if (l.x < whole) { slot = l.x / (w + g); cx = l.x - slot * (w + g); }
	else
	{
		int r = l.x - whole;
		if (dec == 0) return false;
		if (r < t) return v >= 0.0 && l.y >= h - t;     // the point
		r -= t + g;
		if (r < 0) return false;
		slot = n + r / (w + g);
		cx = r - (slot - n) * (w + g);
	}
	if (slot >= n + dec) return false;
	ivec2 c = ivec2(cx, h - 1 - l.y);
	if (v < 0.0) return bars(64, c, w, h, t);
	int place = 1;
	for (int i = slot; i < n + dec - 1; i++) place *= 10;
	if (slot < n - 1 && V / place == 0) return false;
	return bars(DIGIT[(V / place) % 10], c, w, h, t);
}

vec3 bandColour(int b) { return b == 0 ? uMagenta.rgb : b == 1 ? uViolet.rgb : b == 2 ? uCyan.rgb : uYellow.rgb; }
// which of the four level bands a spectrum band belongs to: under 150 hz, to 800, to 4000, above
int bandOf(int k) { return k < 16 ? 0 : k < 35 ? 1 : k < 54 ? 2 : 3; }

// tension as colour: cobalt, through magenta, to orange
vec3 heat(float t)
{
	t = clamp(t, 0.0, 1.0);
	return t < 0.5 ? mix(uCobalt.rgb, uMagenta.rgb, t * 2.0) : mix(uMagenta.rgb, uOrange.rgb, t * 2.0 - 1.0);
}
// loudness as colour, for the spectrogram: ink, cobalt, magenta, orange, yellow, paper
vec3 glow(float v)
{
	v = clamp(v, 0.0, 1.0) * 5.0;
	return v < 1.0 ? mix(uInk.rgb, uCobalt.rgb, v) : v < 2.0 ? mix(uCobalt.rgb, uMagenta.rgb, v - 1.0) : v < 3.0 ? mix(uMagenta.rgb, uOrange.rgb, v - 2.0)
		: v < 4.0 ? mix(uOrange.rgb, uYellow.rgb, v - 3.0) : mix(uYellow.rgb, uPaper.rgb, v - 4.0);
}

// 1 inside a disc of radius r, with one pixel of soft edge: the only blends in the panel are on curves
float disc(float d, float r) { return clamp(r - d + 0.5, 0.0, 1.0); }
float ring(float d, float r0, float r1) { return disc(d, r1) - disc(d, r0); }

// inkText: how the words over the stage are coloured, as 'text' in main
vec3 stage(ivec2 q, vec2 p, vec3 dim, out float inkText)
{
	float tension = fs(FS_TENSION), bpm = fs(FS_BPM), phase = fs_beat();
	bool sound = fs(FS_SOUND) > 0.5;
	vec2 u = (p - vec2(STAGE.xy)) / vec2(STAGE.zw);
	// the field: one colour for the tension, drifting a little from bottom to top. with no sound it goes dark
	vec3 field = sound ? heat(tension + 0.16 * (0.5 - u.y)) : mix(uInk.rgb, uCobalt.rgb, 0.30 + 0.10 * (0.5 - u.y));
	vec2 moment = fs_last_mark(0.0), landed = fs_last_mark(1.0);
	// a big moment cuts the field to paper for a twelfth of a second, then to orange for a quarter if a warning said so
	if (min(moment.x, landed.x) < 0.085) field = uPaper.rgb;
	else if (landed.x < 0.335) field = uOrange.rgb;
	vec3 col = field;
	vec3 shade = mix(field, uInk.rgb, 0.42);
	vec3 mark = sound ? uInk.rgb : dim;              // scales and numbers: ink on the lit field, dim paper on the dark one
	// fine crosses on an 80 pixel grid, as on a survey photograph
	ivec2 g = ivec2(abs(mod(p - CENTRE + 40.0, 80.0) - 40.0));
	if ((g.x == 0 && g.y <= 4) || (g.y == 0 && g.x <= 4)) col = shade;

	vec2 dv = p - CENTRE;
	float d = length(dv);
	float ang = atan(dv.x, -dv.y);                    // 0 at the top, clockwise
	if (ang < 0.0) ang += 2.0 * PI;
	// the phrase: eight bars round the dial, filling clockwise
	float bar = fs(FS_PHRASE_BAR), inBar = fs(FS_BEAT_IN_BAR);
	float seg = ang / (2.0 * PI) * 8.0;
	float gap = min(fract(seg), 1.0 - fract(seg)) * (2.0 * PI / 8.0) * d;      // pixels to the nearest edge of a bar
	float done = bar > 0.0 ? (bar - 1.0) + (max(inBar, 1.0) - 1.0 + phase) / 4.0 : 0.0;
	float dial = ring(d, 132.0, 150.0) * step(2.0, gap);
	col = mix(col, seg < done ? uPaper.rgb : shade, dial);
	// a tick for every beat of the phrase, longer on the bar
	float beatSeg = ang / (2.0 * PI) * 32.0;
	float tickGap = min(fract(beatSeg), 1.0 - fract(beatSeg)) * (2.0 * PI / 32.0) * d;
	bool onBar = abs(beatSeg / 4.0 - floor(beatSeg / 4.0 + 0.5)) < 0.1;
	col = mix(col, shade, ring(d, 156.0, onBar ? 168.0 : 161.0) * step(tickGap, 0.8));

	// a warning: a black ring that closes onto the disc and lands on it when the moment is due
	float pop = bpm > 0.0 ? exp(-6.0 * phase) : 0.0;
	float r = 46.0 + (inBar == 1.0 ? 36.0 : 22.0) * pop;
	if (fs(FS_WARNING) > 0.5)
	{
		float togo = min(fs_beats(fs(FS_WARNING_NEXT)), 4.0);
		float rw = 52.0 + 18.0 * togo;
		col = mix(col, uInk.rgb, ring(d, rw, rw + 7.0));
	}
	// a big moment: a ring leaves the disc
	if (moment.x < 0.6)
	{
		float rm = 60.0 + 420.0 * moment.x;
		col = mix(col, uInk.rgb, ring(d, rm, rm + 10.0 * (1.0 - moment.x / 0.6)));
	}
	// the beat: a disc that jumps on the beat, further on beat one. before there is a tempo, an empty ring
	if (bpm > 0.0)
	{
		col = mix(col, uInk.rgb, disc(d, r + 3.0));
		col = mix(col, uPaper.rgb, disc(d, r));
	}
	else col = mix(col, uPaper.rgb, ring(d, 44.0, 46.0));

	// tension on a scale down the right edge: a notch where warnings begin, a pointer at the value
	int gx = STAGE.x + STAGE.z - 24, gy0 = STAGE.y + 40, gh = STAGE.w - 80;
	if (box(q, gx, gy0, 1, gh + 1)) col = mark;
	int rel = gy0 + gh - q.y;                         // pixels up from the bottom of the scale
	if (q.x > gx && q.x <= gx + 8 && rel >= 0 && rel <= gh)
	{
		int step10 = int(float(rel) / float(gh) * 10.0 + 0.5);
		if (rel == int(float(step10) / 10.0 * float(gh) + 0.5) && (q.x <= gx + 4 || step10 % 5 == 0)) col = mark;
	}
	int warnAt = int(uSet.x * float(gh) + 0.5);
	if (box(q, gx - 10, gy0 + gh - warnAt - 1, 10, 3)) col = mark;
	int at = int(tension * float(gh) + 0.5);
	ivec2 pt = ivec2(gx - 2 - q.x, abs(gy0 + gh - at - q.y));     // a pointer, its tip on the scale
	if (pt.x >= 0 && pt.x < 14 && pt.y * 2 <= pt.x) col = mark;

	// bottom left: beats to the next phrase start
	if (number(q, ivec2(STAGE.x + 24, STAGE.y + STAGE.w - 52), bar > 0.0 ? fs_beats_to_phrase() : -1.0, 2, 1, 16, 28, 4, 5, true)) col = mark;
	// top left: said plainly when there is no beat to follow
	bool noBeat = sound && fs(FS_CONFIDENCE) < 0.3;
	if (noBeat && box(q, STAGE.x + 24, STAGE.y + 24, 76, 20)) col = uInk.rgb;
	inkText = noBeat && box(q, STAGE.x + 24, STAGE.y + 24, 76, 20) ? 2.0 : box(q, STAGE.x + 24, STAGE.y + 24, 76, 20) ? 0.0 : sound ? 3.0 : 1.0;
	return col;
}

// the score. t: seconds from now at this pixel, the past negative
vec3 score(ivec2 q, vec3 col, vec3 dim, vec3 faint)
{
	int y = q.y - SC_Y;
	float t = (float(q.x) + 0.5 - float(SC_NOW)) / SC_PPS;
	float ago = -t;
	bool past = q.x < SC_NOW;
	// lanes, from the top: the spectrum (64 rows, one a band), tension (20), then the hits named hat, snare, kick and bass (9 each)
	if (y == 87 || y == 127) col = faint;
	// under the hits, a line for as long as the low end was in
	if (past && y == 127 && fs_history(FS_H_LOW_END, ago) > 0.5) col = uMagenta.rgb;
	if (past)
	{
		if (y < 64)
		{
			float v = fs_row(FS_ROW_SPECTROGRAM + 63 - y, ago);
			col = glow(v * v);
		}
		else if (y >= 66 && y < 86)
		{
			float v = fs_history(FS_H_TENSION, ago);
			if (float(85 - y) < v * 20.0) col = heat(v);
			if (fs_history(FS_H_WARNING, ago) > 0.5 && y < 68) col = uOrange.rgb;
		}
		else if (y >= 88 && y < 127 && (y - 88) % 10 < 9)
		{
			int k = (y - 88) / 10, ly = 8 - (y - 88) % 10;
			// a column of history is under three pixels wide, and a hit fills its column: a block as tall as it was hard,
			// dim under HARD. the column's edges fall between pixels as the score scrolls, so each pixel takes four
			// readings across its own width: a mark keeps its width and its edges fade, where one reading made the mark
			// two pixels wide in one frame and three in the next
			vec3 c = bandColour(SCORE_BAND[k]), sum = vec3(0.0);
			for (int s = 0; s < 4; s++)
			{
				int ci = int(fs_column(ago + (float(s) - 1.5) * 0.25 / SC_PPS));
				float v = ci >= 0 ? fs_px(min(ci, FS_TEX_W - 1), FS_ROW_HIST + SCORE_ROW[k]) : 0.0;
				sum += v > 0.0 && ly < 2 + int(v * 7.0 + 0.5) ? (v >= HARD ? c : mix(uInk.rgb, c, 0.4)) : col;
			}
			col = sum * 0.25;
		}
	}
	// what is expected: on each coming sixteenth, a low block in an instrument's row where the bars before had a hit
	// named so, brighter the more of the last four did
	else if (y >= 88 && y < 127 && (y - 88) % 10 >= 5 && (y - 88) % 10 < 9)
	{
		int k = (y - 88) / 10, n = min(fs_expect_count(), FS_EXPECT_STEPS);
		for (int i = 0; i < n; i++)
		{
			float sure = fs_expect(SCORE_INST[k], i);
			if (sure > 0.0 && abs(t - fs_expect_in(i)) * SC_PPS < 1.5) col = mix(uInk.rgb, bandColour(SCORE_BAND[k]), 0.15 + 0.45 * sure);
		}
	}
	// beats: the ones that sounded, then the ones the clock expects
	float period = fs_period();
	if (y >= 66 && y < 127 && period > 0.0)
	{
		float px = 1000.0, num = 0.0, pbar = 0.0;
		if (past)
		{
			int n = min(fs_beat_count(), 40);
			for (int i = 0; i < n; i++)
			{
				vec3 b = fs_beat_at(i);
				float dx = abs(b.x - ago) * SC_PPS;
				if (dx < px) { px = dx; num = b.y; pbar = b.z; }
				if (b.x > ago + 1.0) break;
			}
		}
		else
		{
			float k = floor((t - fs(FS_BEAT_NEXT)) / period + 0.5);
			if (k >= 0.0)
			{
				px = abs(t - fs(FS_BEAT_NEXT) - k * period) * SC_PPS;
				num = mod(fs(FS_BEAT_IN_BAR) + k, 4.0) + 1.0;
				pbar = num == 1.0 && abs(t - fs(FS_PHRASE_NEXT)) * SC_PPS < 1.5 ? 1.0 : 0.0;
			}
		}
		if (px < 0.5)
		{
			bool one = num == 1.0, phraseStart = one && pbar == 1.0;
			if (phraseStart) col = uOrange.rgb;
			else if (one) col = y >= 88 ? dim : col;
			else if (y >= 122) col = dim;
		}
	}
	// the moment a warning points at, in what is expected
	if (!past && fs(FS_WARNING) > 0.5 && y < 127 && abs(t - fs(FS_WARNING_NEXT)) * SC_PPS < 3.0) col = uOrange.rgb;
	// big moments that sounded: a block over the tension lane, orange if a warning said so
	if (past && y >= 64 && y < 66)
	{
		int n = min(fs_mark_count(), 16);
		for (int i = 0; i < n; i++)
		{
			vec3 m = fs_mark(i);
			if (abs(m.x - ago) * SC_PPS < 3.0) col = m.y == 0.0 ? uPaper.rgb : m.y == 1.0 ? uOrange.rgb : m.y == 2.0 ? uViolet.rgb : uMagenta.rgb;
		}
	}
	// now
	if (q.x >= SC_NOW && q.x < SC_NOW + 2) col = uPaper.rgb;
	if (q.x == SC_X1 - 1 || ((y == 0 || y == 63) && !past)) col = faint;
	return col;
}

void main()
{
	ivec2 q = ivec2(int(gl_FragCoord.x), RES.y - 1 - int(gl_FragCoord.y));
	vec2 p = vec2(q) + 0.5;
	vec3 ink = uInk.rgb, paper = uPaper.rgb;
	vec3 dim = mix(ink, paper, 0.52), faint = mix(ink, paper, 0.10), line = mix(ink, paper, 0.26);
	vec3 col = ink;
	float text = 1.0;      // how the label layer is coloured here: 1 dim, 2 paper, 3 ink, 0 hidden

	float bpm = fs(FS_BPM), phase = fs_beat(), inBar = fs(FS_BEAT_IN_BAR), bar = fs(FS_BAR), pbar = fs(FS_PHRASE_BAR);

	// ---- header
	if (q.y < 56)
	{
		if (box(q, 24, 16, 8, 24)) col = uOrange.rgb;
		if (q.y == 55 && q.x >= 24 && q.x < 1256) col = line;
		if (number(q, ivec2(1076, 21), fs(FS_TIME), 4, 1, 8, 14, 2, 3, false)) col = paper;
		if (number(q, ivec2(1206, 21), fs(FS_LOST), 2, 2, 8, 14, 2, 3, false)) col = fs(FS_LOST) > 0.0 ? uOrange.rgb : dim;
	}
	// ---- the clock, left
	else if (q.x < 304 && q.y < 448)
	{
		if (number(q, ivec2(24, 86), bpm > 0.0 ? bpm : -1.0, 3, 1, 40, 72, 9, 10, true)) col = bpm > 0.0 ? paper : line;
		// confidence: 24 steps
		if (box(q, 24, 192, 264, 10) && (q.x - 24) % 11 < 9)
			col = float((q.x - 24) / 11) < fs(FS_CONFIDENCE) * 24.0 - 0.5 ? paper : faint;
		if (number(q, ivec2(24, 234), bpm > 0.0 ? bar : -1.0, 4, 0, 16, 28, 4, 5, true)) col = bpm > 0.0 ? paper : line;
		// the beat in the bar: four squares
		for (int i = 0; i < 4; i++)
		{
			int x = 136 + i * 38;
			bool on = inBar == float(i + 1);
			if (box(q, x, 232, 32, 32)) col = on ? (i == 0 ? uOrange.rgb : paper) : frame(q, x, 232, 32, 32) ? line : col;
			if (bars(DIGIT[i + 1], ivec2(q.x - x - 12, 232 + 23 - q.y), 8, 14, 2)) col = on ? ink : dim;
		}
		// the bar in the phrase: eight blocks
		if (box(q, 24, 300, 266, 16) && (q.x - 24) % 34 < 28)
		{
			int i = (q.x - 24) / 34;
			col = float(i + 1) < pbar ? paper : float(i + 1) == pbar ? uOrange.rgb : frame(q, 24 + i * 34, 300, 28, 16) ? line : col;
		}
		// how often the listener changed its mind about the bar and the phrase
		if (number(q, ivec2(24, 352), fs(FS_BAR_MOVES), 3, 0, 8, 14, 2, 3, true)) col = dim;
		if (number(q, ivec2(160, 352), fs(FS_PHRASE_MOVES), 3, 0, 8, 14, 2, 3, true)) col = dim;
		// a big moment expected: its plate, and the seconds to go
		bool warn = fs(FS_WARNING) > 0.5;
		if (box(q, 24, 400, 272, 40))
		{
			col = warn ? uOrange.rgb : frame(q, 24, 400, 272, 40) ? line : col;
			if (number(q, ivec2(196, 406), warn ? fs(FS_WARNING_NEXT) : -1.0, 2, 1, 16, 28, 4, 5, false)) col = warn ? ink : dim;
			text = warn ? 3.0 : 1.0;
		}
	}
	// ---- the sound, right
	else if (q.x >= 976 && q.y < 448)
	{
		// level: all of it, then the four bands, fifteen steps each
		if (box(q, 984, 80, 272, 105) && (q.x - 984) % 58 < 40 && (q.y - 80) % 7 < 5)
		{
			int i = (q.x - 984) / 58, stp = 14 - (q.y - 80) / 7;
			vec3 c = i == 0 ? paper : bandColour(i - 1);
			col = float(stp) < fs(FS_LEVEL + i) * 15.0 - 0.5 ? c : mix(ink, c, 0.16);
		}
		// place: a mark per band from left to right, high band on top, and under them a bar for how wide the sound is
		if (box(q, 1024, 228, 232, 48))
		{
			int ly = q.y - 228, row = ly / 9;
			if (q.x == 1140 && ly < 37) col = line;
			if (ly == 37) col = line;
			if (frame(q, 1024, 228, 232, 48)) col = line;
			if (row < 4 && ly % 9 >= 2 && ly % 9 < 8)
			{
				int x = 1140 + int(fs(FS_PAN_LOW + (3 - row)) * 108.0);
				if (abs(q.x - x) <= 5) col = bandColour(3 - row);
			}
			if (ly >= 40 && ly < 46 && abs(q.x - 1140) <= int(fs(FS_WIDTH) * 112.0)) col = paper;
		}
		// the twelve note classes: the strongest in orange, the bass note underlined
		if (box(q, 984, 306, 271, 35) && (q.x - 984) % 23 < 18)
		{
			int i = (q.x - 984) / 23;
			float v = fs_note(i);
			if (q.y < 334) col = float(333 - q.y) < v * 28.0 ? (fs(FS_NOTE) == float(i) ? uOrange.rgb : paper) : faint;
			else if (q.y >= 337 && q.y < 340 && fs(FS_BASS_NOTE) == float(i)) col = uMagenta.rgb;
		}
		// six small scales: bright, noisy, edge, change, density (to 16 hits a beat), pump
		if (box(q, 1064, 366, 192, 72) && (q.y - 366) % 12 < 9)
		{
			int i = (q.y - 366) / 12, ly = (q.y - 366) % 12;
			float v = i == 0 ? fs(FS_BRIGHT) : i == 1 ? fs(FS_NOISY) : i == 2 ? fs(FS_EDGE) : i == 3 ? fs(FS_CHANGE) : i == 4 ? fs(FS_DENSITY) / 16.0 : fs(FS_PUMP);
			int x = 1064 + int(clamp(v, 0.0, 1.0) * 190.0);
			if (ly == 4) col = line;
			if (q.x <= x && ly >= 2 && ly < 7) col = i < 4 ? uCyan.rgb : uViolet.rgb;
			if (q.x >= x && q.x <= x + 1) col = paper;
		}
	}
	// ---- the stage
	else if (box(q, STAGE.x, STAGE.y, STAGE.z, STAGE.w))
	{
		col = stage(q, p, dim, text);
	}
	// ---- lamps: on or off, nothing between
	else if (box(q, 24, 452, 1232, 28) && (q.x - 24) % 95 < 86 && (q.x - 24) / 95 < 13)
	{
		int i = (q.x - 24) / 95;
		float beats = bpm > 0.0 ? max(inBar - 1.0, 0.0) + phase : 9.0;
		bool on = false;
		vec3 c = paper;
		if (i == 0) on = bpm > 0.0 && phase < 0.25;
		else if (i == 1) on = inBar == 1.0 && phase < 0.5;
		else if (i == 2) { on = pbar == 1.0 && beats < 1.0; c = uOrange.rgb; }
		else if (i < 7)
		{
			// kick, snare, hat, bass: lit for the eight columns (0.19 s) after a hit was named so
			int ci = int(fs_column(0.0));
			for (int k = 0; k < 8; k++) on = on || (ci - k >= 0 && fs_px(min(ci - k, FS_TEX_W - 1), FS_ROW_HIST + LAMP_ROW[i - 3]) > 0.0);
			c = bandColour(LAMP_BAND[i - 3]);
		}
		else if (i == 7) { on = fs(FS_LOW_END) > 0.5; c = uMagenta.rgb; }
		else if (i == 8) { on = fs_last_mark(3.0).x < 0.5; c = uMagenta.rgb; }
		else if (i == 9) { on = fs(FS_WARNING) > 0.5 && fract(fs(FS_TIME) * 4.0) < 0.6; c = uOrange.rgb; }
		else if (i == 10) on = fs_last_mark(0.0).x < 0.35;
		else if (i == 11) { on = fs_last_mark(1.0).x < 0.7; c = uOrange.rgb; }
		else { on = fs_last_mark(2.0).x < 0.7; c = uViolet.rgb; }
		col = on ? c : frame(q, 24 + i * 95, 452, 86, 28) ? line : col;
		text = on ? 3.0 : 1.0;
	}
	// ---- the spectrum now: 64 bands, eight to the octave
	else if (box(q, 32, 492, 1216, 68))
	{
		int k = (q.x - 32) / 19;
		if ((q.x - 32) % 19 < 15)
		{
			float v = fs_band(k);
			col = float(559 - q.y) < v * 68.0 ? bandColour(bandOf(k)) : (559 - q.y) % 17 == 0 ? faint : col;
		}
	}
	else if (q.y == 560 && q.x >= 32 && q.x < 1248 && (q.x - 32) % 152 < 1) col = line;
	// ---- the score
	else if (box(q, SC_X0, SC_Y, SC_X1 - SC_X0, 128)) col = score(q, col, dim, faint);

	// the text over it all
	ivec2 f = ivec2(gl_FragCoord.xy);
	float a = text == 0.0 ? 0.0 : texelFetch(sTD2DInputs[1], f, 0).a;
	col = mix(col, text == 2.0 ? paper : text == 3.0 ? ink : dim, a);
	col = mix(col, paper, texelFetch(sTD2DInputs[2], f, 0).a);
	col = mix(col, dim, texelFetch(sTD2DInputs[3], f, 0).a);
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
