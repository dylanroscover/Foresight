// what the sound is, beside when things happen: levels, a pitch-spaced spectrum, colour, note classes, stereo
// place, groove, and the last seconds of all of it. new code, not part of the port of demo_live.py: nothing in
// here may change what foresight_core.h decides about beats, hits, sizes, tension or warnings.
// included by foresight_core.h, which feeds it once per slow frame (23 ms).
#pragma once

namespace foresight {

static const int NB = 64;              // spectrum bands, eight to the octave
static const double BAND0 = 40.0;      // hz, centre of the lowest band; the pitch axis runs from here over eight octaves
static const double SPEC_DB = 40.0;    // the spectrum's 0 to 1 covers this many db under the loudest band
static const int HIST = 768;           // slow frames of history kept: 17.8 s at 44,100 hz
static const int AHEAD = 3;            // a hit is stamped up to this many slow frames past the newest one
// moments. the low end (kick, bass) is in while strong low frames keep coming, and out once none has come for
// LOW_BARS bars of the beat, or LOW_HOLD seconds while there is no beat (the clock's confidence under BEAT_SURE).
// a strong low frame: the low band at LOW_STRONG of its usual loudest, holding LOW_SHARE of the power
static const double LOW_STRONG = 0.4, LOW_SHARE = 0.1, LOW_BARS = 2.0, LOW_HOLD = 2.0;
static const double BEAT_SURE = 0.3;   // the clock's confidence from which there counts as a beat to follow
static const double DROP_FULL = 16.0;  // a drop is as big as the low end was long out, full at this many seconds
static const double DROP_DUCK = 6.0;   // db the bands above the low end may fall, against their last second, as it comes back
static const double DROP_LOOK = 0.04;  // seconds they are watched for that before the drop counts (two frames): a riser ducks them within that
static const double RESTART = 2.0;     // a silence this long is the music stopping, not a gap in it

// rows of the history, one value per slow frame. the spectrum's NB rows follow them
// (td/foresight.glsl names the same rows: keep the two in step)
enum { H_LEVEL, H_LEVEL_LOW, H_LEVEL_LOWMID, H_LEVEL_MID, H_LEVEL_HIGH, H_TENSION, H_BRIGHT, H_NOISY, H_EDGE, H_CHANGE,
	H_PAN, H_PAN_LOW, H_PAN_LOWMID, H_PAN_MID, H_PAN_HIGH, H_WIDTH, H_CONFIDENCE, H_DENSITY, H_PUMP, H_SOUND, H_WARNING,
	H_NOTE, H_NOTE_STRENGTH, H_BASS_NOTE, H_ENERGY, H_LOW_END, H_CHROMA,
	H_SURPRISE = H_CHROMA + 12, H_HIT_LOW, H_HIT_MID, H_HIT_HIGH, H_SIZE_LOW, H_SIZE_MID, H_SIZE_HIGH, H_MOMENT,
	H_KICK, H_SNARE, H_HAT, H_BASS, N_HIST };
static const int H_EVENTS0 = H_SURPRISE;      // rows from here on are written by events, not by the slow frame

struct SlowRow { double band[4], total, cent; float chroma[12]; };
struct LowChange { double time; bool in; };      // the low end came in or went out, and when
struct Drop { double time, size; };              // the low end came back: when, and how long it had been out, 0 to 1

inline float clamp01(double v) { return (float)std::min(std::max(v, 0.0), 1.0); }
// where a frequency sits on the pitch axis: 40 hz is 0, 10.24 khz is 1
inline float pitchPos(double hz) { return clamp01(log2(std::max(hz, 1.0) / BAND0) / 8.0); }

struct Extras
{
	// as of the newest slow frame
	float level[5] = {};        // all, low, low mid, mid, high: 0 to 1, where 1 is as loud as this music has been getting
	float bright = 0, noisy = 0, edge = 0, change = 0;
	float chroma[12] = {}, noteStrength = 0;
	int note = -1, bassNote = -1;
	float pan[5] = {}, width = 0;      // -1 left to +1 right; 0 one source, 0.5 unrelated sides, 1 opposite sides
	float pump = 0;
	float energy = 0;           // how loud the music is, eased over about a second
	bool lowIn = false;         // the low end is in
	std::deque<LowChange> lowLog;      // its last changes
	std::deque<Drop> drops;            // the last times it came back
	long long dropCount = 0;           // how many times so far
	double dropAt = -1;                // it came back here and waits (until dropBy at most) to be told it is a drop (-1: nothing waits)
	float spectrum[NB] = {};    // 0 to 1 over 40 db, 1 at the loudest band this music has been reaching
	bool sound = false;
	double silence = 0;         // seconds without sound
	long long n = 0;            // slow frames so far
	std::vector<float> hist;    // (N_HIST + NB) rows of HIST columns, a ring: slow frame i sits in column i % HIST

	explicit Extras(double SR_) : SR(SR_), SFPS(SR_ / HOP), hist((size_t)(N_HIST + NB) * HIST, 0.0f)
	{
		step = (int)nearbyint(SFPS);
		W = (int)(60.0 * SFPS);
		g = pow(0.5, 1.0 / (60.0 * SFPS));
		// each band is a triangle of bins around its centre, never narrower than one bin either side.
		// under 640 hz the 186 ms window resolves the bands; above, the 93 ms one keeps up with the music
		for (int k = 0; k < NB; k++)
		{
			Map& b = map[k];
			b.wide = k < NB / 2;
			const int N = b.wide ? 4096 : 2048;
			const double binHz = SR / N, f = BAND0 * pow(2.0, k / 8.0);
			const double half = std::max(f * (pow(2.0, 1.0 / 8.0) - 1.0), binHz);
			b.lo = std::max(1, (int)ceil((f - half) / binHz));
			const int hi = std::min(N / 2, (int)floor((f + half) / binHz));
			for (int j = b.lo; j <= hi; j++) b.w.push_back((float)(1.0 - fabs(j * binHz - f) / half));
		}
		reset();
	}

	void reset()
	{
		for (Level& l : ref) l.clear();
		specRef.clear();
		std::fill(hist.begin(), hist.end(), 0.0f);
		for (float& v : level) v = 0;
		for (float& v : chroma) v = 0;
		for (float& v : pan) v = 0;
		for (float& v : spectrum) v = 0;
		for (double& v : pumpBin) v = 0;
		for (int& v : pumpSeen) v = 0;
		bright = noisy = edge = change = noteStrength = width = pump = energy = 0;
		lowIn = false;
		lowLog.clear(); drops.clear();
		dropCount = 0;
		dropAt = -1;
		upperRef = 0;
		lastLow = sinceLow = playing = quiet = 0;
		note = bassNote = -1;
		sound = false;
		silence = 0;
		n = 0;
	}

	float& at(int row, long long col) { return hist[(size_t)row * HIST + (size_t)pmod(col, HIST)]; }
	float get(int row, long long col) const { return hist[(size_t)row * HIST + (size_t)pmod(col, HIST)]; }
	// the slow frame a moment in time falls in, and that frame's own moment (the middle of its window)
	long long column(double t) const { return (long long)floor((t * SR - 1024.0) / HOP + 0.5); }
	double columnTime(long long c) const { return (c * (double)HOP + 1024.0) / SR; }

	// an event leaves its mark in the column of its own time, which the slow frames may not have reached yet
	void mark(int row, double t, float v)
	{
		const long long c = column(t);
		if (c > n - HIST + AHEAD && c <= n + AHEAD) at(row, c) = std::max(at(row, c), v);
	}

	// one slow frame. p2048: the 93 ms window's power per bin (1025). p4096: the 186 ms window's (2049), or null
	// in the first frames. mr, mi and sr, si: the 93 ms spectrum of the middle (l + r) / 2 and of the side (l - r) / 2,
	// si null when the sound came in on one channel. phase: 0..1 through the beat, or -1 with no beat yet; period: seconds a beat.
	// jump: the music is jumping to a high part of its own range (foresight_core.h), which a drop with no beat needs
	void slow(const SlowRow& r, const float* p2048, const float* p4096, const double* mr, const double* mi, const double* sr, const double* si,
		const int* bandLo, const int* bandHi, double phase, double period, double tension, double density, bool warning, double confidence, bool jump)
	{
		const double unit2 = 1.5 * 512.0 * 512.0, unit4 = 1.5 * 1024.0 * 1024.0;      // a sine of amplitude 1 reads 1
		const double amp[5] = { sqrt(r.total / unit2), sqrt(r.band[0] / unit2), sqrt(r.band[1] / unit2), sqrt(r.band[2] / unit2), sqrt(r.band[3] / unit2) };
		sound = amp[0] >= NOISE_FLOOR;
		silence = sound ? 0.0 : silence + 1.0 / SFPS;
		for (int b = 0; b < 5; b++) level[b] = clamp01(amp[b] / loud(ref[b], amp[b]));

		// moments
		const double t = columnTime(n);
		energy += (float)((level[0] - energy) / SFPS);
		// how long the music has been going since it last stopped: a short gap before a drop does not stop it
		if (sound) { playing += 1.0 / SFPS; quiet = 0; }
		else if ((quiet += 1.0 / SFPS) >= RESTART) playing = 0;
		const bool beat = phase >= 0 && confidence >= BEAT_SURE;
		const double fl = pow(NOISE_FLOOR * 2048 / 4, 2);
		const double upper = (10 * log10(r.band[1] + fl) + 10 * log10(r.band[2] + fl) + 10 * log10(r.band[3] + fl)) / 3;
		const double hold = beat ? LOW_BARS * 4 * period : LOW_HOLD;
		// the low end came back after the music had gone on without it: a drop, once DROP_LOOK has passed without the rest of
		// the music falling away (a riser or a boom ducks the rest; a drop does not). with no beat to follow, a low note
		// after a pause is no drop: there the music must also jump with it, within half a second
		if (dropAt >= 0 && upper < dropRef - DROP_DUCK) dropAt = -1;
		else if (dropAt >= 0 && t - dropAt >= DROP_LOOK && (dropBeat || jump)) { drops.push_back({ dropAt, dropSize }); dropCount++; dropAt = -1; }
		else if (dropAt >= 0 && t > dropBy) dropAt = -1;
		if (sound && level[1] >= LOW_STRONG && r.band[0] >= LOW_SHARE * r.total)
		{
			if (!lowIn)
			{
				lowIn = true;
				lowLog.push_back({ t, true });
				if (sinceLow >= hold && playing >= hold && upper >= upperRef - DROP_DUCK)
				{
					dropAt = t;
					dropSize = std::min(std::min(sinceLow, playing) / DROP_FULL, 1.0);
					dropRef = upperRef;
					dropBeat = beat;
					dropBy = t + std::max(beat ? period : 0.5, DROP_LOOK);
				}
			}
			lastLow = t;
			sinceLow = 0;
		}
		else
		{
			sinceLow += 1.0 / SFPS;
			if (lowIn && sinceLow > hold)
			{
				// known only now: it went out when the last strong frame passed, and the history says so from there
				lowIn = false;
				lowLog.push_back({ lastLow, false });
				for (long long c = column(lastLow) + 1; c < n; c++) at(H_LOW_END, c) = 0;
			}
		}
		upperRef += (upper - upperRef) / SFPS;      // the bands above the low end, eased over about a second
		while (lowLog.size() > 16) lowLog.pop_front();
		while (drops.size() > 16) drops.pop_front();

		// spectrum
		double a[NB], top = 0;
		for (int k = 0; k < NB; k++)
		{
			const Map& b = map[k];
			const float* p = b.wide ? p4096 : p2048;
			double s = 0;
			if (p) for (size_t j = 0; j < b.w.size(); j++) s += (double)b.w[j] * p[b.lo + j];
			a[k] = sqrt(s / (b.wide ? unit4 : unit2));
			top = std::max(top, a[k]);
		}
		const double sref = loud(specRef, top);
		double rise = 0;
		for (int k = 0; k < NB; k++)
		{
			const float v = clamp01(1.0 + 20.0 * log10(std::max(a[k], 1e-9) / sref) / SPEC_DB);
			rise += std::max(v - spectrum[k], 0.0f);
			spectrum[k] = v;
		}

		// colour
		bright = sound ? pitchPos(r.cent) : 0.0f;
		change = clamp01(4.0 * rise / NB);
		noisy = edge = 0;
		if (sound)
		{
			// tone against noise: the geometric over the arithmetic mean of the power, in groups of eight bins from 60 hz up
			double logSum = 0, sum = 0;
			int groups = 0;
			for (int j = 6; j + 8 <= 934; j += 8)
			{
				double q = 0;
				for (int i = 0; i < 8; i++) q += p2048[j + i];
				logSum += log(q + 1e-12);
				sum += q;
				groups++;
			}
			noisy = clamp01(exp(logSum / groups) / (sum / groups + 1e-12));
			// under which frequency 85 % of the power lies
			double run = 0;
			int j = 1;
			for (; j <= 1024; j++) { run += p2048[j]; if (run >= 0.85 * r.total) break; }
			edge = pitchPos(j * SR / 2048.0);
		}

		// note classes
		float cmax = 0, csum = 0;
		int best = 0;
		for (int c = 0; c < 12; c++) { csum += r.chroma[c]; if (r.chroma[c] > cmax) { cmax = r.chroma[c]; best = c; } }
		const bool notes = sound && cmax > 0;
		for (int c = 0; c < 12; c++) chroma[c] = notes ? r.chroma[c] / cmax : 0.0f;
		note = notes ? best : -1;
		noteStrength = notes ? clamp01(1.0 - (csum - cmax) / (11.0 * cmax)) : 0.0f;
		// the bass note: the strongest peak from 35 to 260 hz in the long window, placed between bins on a log scale
		bassNote = -1;
		if (p4096)
		{
			const double binHz = SR / 4096.0;
			const int j0 = (int)ceil(35.0 / binHz), j1 = (int)floor(260.0 / binHz);
			int j = j0;
			for (int i = j0; i <= j1; i++) if (p4096[i] > p4096[j]) j = i;
			if (sqrt(p4096[j] / (1024.0 * 1024.0)) >= NOISE_FLOOR && p4096[j] >= p4096[j - 1] && p4096[j] >= p4096[j + 1])
			{
				const double la = log(p4096[j - 1] + 1e-12), lb = log(p4096[j] + 1e-12), lc = log(p4096[j + 1] + 1e-12);
				const double den = la - 2 * lb + lc;
				const double f = (j + (den < 0 ? std::min(std::max(0.5 * (la - lc) / den, -0.5), 0.5) : 0.0)) * binHz;
				bassNote = (int)pmod((long long)nearbyint(12.0 * log2(f / 261.6255653)), 12);
			}
		}

		// place: left = middle + side, right = middle - side
		for (float& v : pan) v = 0;
		width = 0;
		if (si)      // opposite sides cancel in the middle, which is all the rest of the listener hears: place does not wait for 'sound'
		{
			double L[5] = {}, R[5] = {}, M = 0, S = 0;
			for (int b = 0; b < 4; b++)
				for (int k = bandLo[b]; k < bandHi[b]; k++)
				{
					const double lr = mr[k] + sr[k], li = mi[k] + si[k], rr = mr[k] - sr[k], ri = mi[k] - si[k];
					L[b + 1] += lr * lr + li * li;
					R[b + 1] += rr * rr + ri * ri;
					M += mr[k] * mr[k] + mi[k] * mi[k];
					S += sr[k] * sr[k] + si[k] * si[k];
				}
			for (int b = 1; b < 5; b++) { L[0] += L[b]; R[0] += R[b]; }
			const double quiet = unit2 * NOISE_FLOOR * NOISE_FLOOR * 0.01;      // 20 db under the noise floor: no place to speak of
			for (int b = 0; b < 5; b++) if (L[b] + R[b] > quiet) pan[b] = (float)((R[b] - L[b]) / (L[b] + R[b]));
			// how alike the two sides are: the same on both 0, unrelated 0.5, opposite 1
			if (L[0] > quiet && R[0] > quiet) width = clamp01(0.5 * (1.0 - (M - S) / sqrt(L[0] * R[0])));
		}

		// pump: how far the level between the hits climbs through the beat, as a ducked pad does
		if (phase >= 0 && sound)
		{
			const int bin = std::min((int)(phase * 8.0), 7);
			const double mid = sqrt((r.band[1] + r.band[2]) / unit2);
			pumpBin[bin] += 0.15 * (mid - pumpBin[bin]);
			pumpSeen[bin] = std::min(pumpSeen[bin] + 1, 1000);
			const double early = 0.5 * (pumpBin[1] + pumpBin[2]), late = 0.5 * (pumpBin[6] + pumpBin[7]);
			const int seen = std::min(std::min(pumpSeen[1], pumpSeen[2]), std::min(pumpSeen[6], pumpSeen[7]));
			pump = seen >= 4 ? clamp01((late - early) / (late + 1e-9)) : 0.0f;
		}
		else if (!sound) pump = 0;

		// the history: this frame's column, the same values held in the few columns past it that events may already
		// have marked, and the event rows of the next column to come into reach wiped clean
		float now[H_EVENTS0] = { level[0], level[1], level[2], level[3], level[4], (float)tension, bright, noisy, edge, change,
			pan[0], pan[1], pan[2], pan[3], pan[4], width, (float)confidence, (float)density, pump, sound ? 1.0f : 0.0f, warning ? 1.0f : 0.0f,
			(float)note, noteStrength, (float)bassNote, energy, lowIn ? 1.0f : 0.0f };
		for (int c = 0; c < 12; c++) now[H_CHROMA + c] = chroma[c];
		for (int a2 = 0; a2 <= AHEAD; a2++)
		{
			for (int row = 0; row < H_EVENTS0; row++) at(row, n + a2) = now[row];
			for (int k = 0; k < NB; k++) at(N_HIST + k, n + a2) = spectrum[k];
		}
		for (int row = H_EVENTS0; row < N_HIST; row++) at(row, n + AHEAD + 1) = 0;
		n++;
	}

private:
	struct Map { bool wide; int lo; std::vector<float> w; };
	// how loud a value has been getting: the level tracker's answer, and in its first second, before it has one, the peak
	double loud(Level& l, double v)
	{
		const double r = l.update((float)v, step, W, g);
		return std::max(l.p98 > 0 ? r : l.pk, NOISE_FLOOR);
	}
	const double SR, SFPS;
	int step, W;
	double g;
	Map map[NB];
	Level ref[5], specRef;
	double pumpBin[8];
	int pumpSeen[8];
	double lastLow = 0, sinceLow = 0;      // when the last strong low frame came, and the seconds since
	double dropSize = 0, dropBy = 0, dropRef = 0, upperRef = 0;      // a waiting drop's size, deadline and bands' level before; the bands above the low end, db, eased
	bool dropBeat = false;                 // a waiting drop came with a beat to follow
	double playing = 0, quiet = 0;         // seconds of sound since the music last stopped, and of the silence running now
};

}  // namespace foresight
