// foresight engine core: beat, bar and phrase, hits, tension and key moments from audio fed in order,
// a block at a time.
// a port of sndviz-lab/scripts/demo_live.py. the algorithm and its constants are frozen there
// (sndviz-lab/demo/notes.md); this file must give the same numbers, so it follows that code's
// order of operations rather than reading well on its own. no touchdesigner code in here.
//
// every value has two times: when it happened and when the engine could first say it.
// time is the engine's own: seconds of audio heard since reset.
#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <deque>
#include <map>
#include <set>
#include <vector>

namespace foresight {

static const double PI = 3.14159265358979323846;
static const int OHOP = 128;               // hop of the hit curves
static const int HOP = 512;                // hop of the slow features
static const int STEPS = 16;               // sixteenths per bar
static const double NOISE_FLOOR = 0.003;   // about -50 dB re full scale
static const double CHANGE_FLOOR = 0.05;
static const double SALIENCE_MIN = 0.3;
static const int FIT_BEATS = 16, N_EPS = 41, N_BPM = 241;
static const double RELEASE_SIZE = 0.45;
static const double ARM_TENSION = 0.6;     // tension over this, within ARM_BEATS of the expected phrase start, warns
static const int ARM_BEATS = 4;
static const double SURE_AT = 0.8;         // the last seconds repeating this well at the beat reads as a confidence of 1; SALIENCE_MIN reads as 0
static const double CONFIRM_WAIT = 0.15;   // a low hit is known up to about 60 ms late; wait this long before judging a landing
// big moments from an energy jump (not in the python version; notes.md, 2026-12-16). energy: the mean of loudness and
// fullness (the mean of the four bands' levels), in db. the last half bar's energy against the median of the four bars
// before it, judged against the song's range (its top from the last minute). with no beat to follow, a beat counts as
// half a second
static const double JUMP_NOW = 2.0;        // beats of energy judged against the bars before (half a bar: evens out the swing from beat to beat)
static const double JUMP_DB = 3.0;         // that at least this many db over the bars before
static const double JUMP_USUAL = 2.25;     // and at least this many times the song's usual jump (the 75th percentile of its size so far)
static const double JUMP_HIGH = 0.5;       // and at least this far up the song's range: from its floor (the 10th percentile of those energies
                                           // since the song began, up to the last 16384 frames: about six minutes) to its top (their 98th
                                           // percentile over the last JUMP_MEMORY)
static const double JUMP_FROM = 0.6;       // from bars no higher than this in that range, or in the span up to the new level when it tops the range:
                                           // an arrival, not a swell in a part already full
static const double JUMP_HOLD = 0.75;      // beats it must hold before it counts, unless a big moment on a bar start comes with it
static const double JUMP_BONUS = 0.25;     // that bar start's size, times this, is added to the jump's
static const double JUMP_FULL = 3.0;       // a jump this many times the least that counts is as big as jumps get
static const double JUMP_REST = 8.0;       // seconds after a big moment before the next can come, unless it is JUMP_BIGGER
static const double JUMP_SONG = 20.0;      // seconds of a song before its first big moment: its range needs that long to mean something
static const double JUMP_MEMORY = 60.0;    // seconds the range's top and the ranks remember: live, songs follow each other with no silence,
                                           // and a louder song before would hold the top up
static const double RANGE_MIN = 6.0;       // db the range spans at least, so a steady minute does not shrink it to nothing
static const double JUMP_SETTLE = 12.0;    // seconds into a song before its range and usual jump are gathered: not its fade-in or a crossfade
static const double JUMP_BODY = 0.5;       // the fullness must rise at least this much as fast as the loudness: an arrival has body, a riser has not
static const double JUMP_BIGGER = 1.5;     // within JUMP_REST, an arrival this many times bigger than the last marks too
// the music back after a short break (2026-12-16, round 2): the last quarter second fell under the bars before it by
// BREAK_DB or BREAK_USUAL times the song's usual jump, from high in its range, and came back
static const double BREAK_DB = 8.0;        // db under the bars before, at least
static const double BREAK_USUAL = 7.0;     // and this many times the usual jump: in music that moves a lot (strummed, plucked) a gap is no break
static const double BREAK_BACK = 3.0;      // back within this many db of it
static const double BREAK_RISE = 0.4;      // seconds from half that depth to all of it, and back: a cut and a slam, not a fade and a swell
static const double BREAK_MIN = 0.2, BREAK_MAX = 6.0;   // seconds the break lasted; longer is a breakdown, for the jump
static const double BREAK_HOLD = 0.75;     // beats it must stay back: the music returned, not one strum
static const double BREAK_REST = 4.0;      // seconds after any big moment or drop before one of these
static const double BREAK_FULL = 4.0;      // seconds of break that make the size as large as length makes it

// scipy.signal.resample_poly(x, 1, 2): firwin(41, 0.5, kaiser 5.0). first 21 taps, the rest mirror them
static const double DECIMATE_TAPS[21] = {
	-7.1589709508864592e-19, -0.0010514587726751215, 1.8542998243319002e-18, 0.0025089668121477146,
	-3.4941452339509681e-18, -0.0048948343392875709, 5.6064511623748102e-18, 0.0085565590024814057,
	-8.091013094452998e-18, -0.013989973238435149, 1.0781132014374604e-17, 0.022023120574074614,
	-1.3459677422897392e-17, -0.034340179881744919, 1.5884600682954174e-17, 0.055288283911857021,
	-1.78202070879486e-17, -0.10093019739773386, 1.9069296838463637e-17, 0.31670034568030075, 0.50025873529803011 };

inline long long pmod(long long a, long long b) { return ((a % b) + b) % b; }   // python's %
inline long long fdiv(long long a, long long b) { return (a - pmod(a, b)) / b; }   // python's //

// the last 'cap' values of a series, addressed by their place in the whole series
template <class T> struct Hist
{
	std::vector<T> v;
	long long n = 0;
	explicit Hist(size_t cap = 1) : v(cap) {}
	void push(const T& x) { v[(size_t)(n % (long long)v.size())] = x; n++; }
	const T& at(long long i) const { return v[(size_t)(i % (long long)v.size())]; }
	void clear() { n = 0; }
};

// |fft(frame x periodic hann)|, as librosa.stft(center=False) gives it
struct FFT
{
	int n;
	std::vector<int> rev;
	std::vector<double> cs, sn, win, win2, re, im;
	explicit FFT(int size) : n(size), rev(size), cs(size / 2), sn(size / 2), win(size), win2(size), re(size), im(size)
	{
		int bits = 0;
		while ((1 << bits) < n) bits++;
		for (int i = 0; i < n; i++)
		{
			int r = 0;
			for (int b = 0; b < bits; b++) if (i & (1 << b)) r |= 1 << (bits - 1 - b);
			rev[i] = r;
			win[i] = 0.5 - 0.5 * cos(2.0 * PI * i / n);
		}
		for (int i = 0; i < n / 2; i++) { cs[i] = cos(2.0 * PI * i / n); sn[i] = -sin(2.0 * PI * i / n); }
	}
	void mags(const float* x, float* out)
	{
		for (int i = 0; i < n; i++) { re[rev[i]] = (double)x[i] * win[i]; im[rev[i]] = 0.0; }
		run();
		for (int k = 0; k <= n / 2; k++) out[k] = (float)sqrt(re[k] * re[k] + im[k] * im[k]);
	}
	// the transform alone; re and im hold it until the next call
	void spectrum(const float* x)
	{
		for (int i = 0; i < n; i++) { re[rev[i]] = (double)x[i] * win[i]; im[rev[i]] = 0.0; }
		run();
	}
	// how well a series matches itself moved by 0..maxLag places: sum of x[t] * x[t + lag]. two transforms
	// instead of count x maxLag multiplications. needs count + maxLag <= n so nothing wraps around
	void selfMatch(const double* x, int count, int maxLag, double* out)
	{
		for (int i = 0; i < n; i++) { re[rev[i]] = i < count ? x[i] : 0.0; im[rev[i]] = 0.0; }
		run();
		for (int i = 0; i < n; i++) win2[i] = re[i] * re[i] + im[i] * im[i];
		for (int i = 0; i < n; i++) { re[rev[i]] = win2[i]; im[rev[i]] = 0.0; }
		run();
		for (int L = 0; L <= maxLag; L++) out[L] = re[L] / n;
	}
	void run()   // in place, on values already stored in bit-reversed order
	{
		for (int len = 2; len <= n; len <<= 1)
		{
			const int half = len / 2, stride = n / len;
			for (int s = 0; s < n; s += len)
				for (int k = 0; k < half; k++)
				{
					const double wr = cs[k * stride], wi = sn[k * stride];
					const double xr = re[s + k + half] * wr - im[s + k + half] * wi, xi = re[s + k + half] * wi + im[s + k + half] * wr;
					re[s + k + half] = re[s + k] - xr; im[s + k + half] = im[s + k] - xi;
					re[s + k] += xr; im[s + k] += xi;
				}
		}
	}
};

// pan: -1 left to +1 right. length: seconds the sound lasted, still growing while open. id counts from 1 since reset.
// inst: the namer's answers, 0 to 1, for kick, snare, hat and bass; named: when it gave them (0: not yet).
// g16: its sixteenth, counted on from the first beat (four to a beat; -1 while there is no beat)
struct Hit { double time, known; int lane; double strength, size; long long bar; int step; double novelty; double pan, length; long long id; int open; float inst[4]; double named; long long g16; };
struct Moment { double time, known, size; };   // a big moment (an energy jump, or one on a bar start): when it sounded, when it was known
struct Beat { double time, decided, period; long long n; int d, beat; long long bar; int phraseBar; double contrast; };
// a warning that a big moment is due on the next phrase start. result: 0 open, 1 confirmed, 2 cancelled
struct Arm { double t0, t1, judged, landed; long long target; int result; };

// how loud a series has been getting, from the past only: the 98th percentile of the last minute, refreshed
// once a second, and never under half of a slowly fading peak, which covers the start
struct Level
{
	Hist<float> e;
	double p98 = 0, pk = 0;
	std::vector<float> scratch;
	Level() : e(16384) {}
	void clear() { e.clear(); p98 = pk = 0; }
	double update(float v, int step, int W, double g)
	{
		const long long i = e.n;
		if (i >= step && i % step == 0)
		{
			const long long a = std::max<long long>(0, i - W);
			scratch.resize((size_t)(i - a));
			for (long long j = a; j < i; j++) scratch[(size_t)(j - a)] = e.at(j);
			const double r = 0.98 * (double)(scratch.size() - 1);
			const size_t lo = (size_t)floor(r);
			std::nth_element(scratch.begin(), scratch.begin() + lo, scratch.end());
			const float s0 = scratch[lo];
			float s1 = s0;
			if (lo + 1 < scratch.size()) s1 = *std::min_element(scratch.begin() + lo + 1, scratch.end());
			p98 = (double)(float)(s0 + (s1 - s0) * (r - (double)lo));
		}
		e.push(v);
		pk = std::max((double)v, pk * g);
		return std::max(p98, 0.5 * pk);
	}
};

}  // namespace foresight
#include "foresight_extras.h"
#include "foresight_inst.h"
namespace foresight {

// one band's hit curve and its picker
struct Band
{
	Level lvl;
	float e[3] = { 0, 0, 0 };      // the three frames before this one
	double d[5] = { 0, 0, 0, 0, 0 };   // the curve, newest last
	long long n = 0, last = -1000000000;
	void clear() { lvl.clear(); e[0] = e[1] = e[2] = 0; for (double& x : d) x = 0; n = 0; last = -1000000000; }
	// returns the curve's new value
	double curve(float E, double fullRef, double floorRef, int step, int W, double g)
	{
		const double ref = std::max(std::max(lvl.update(E, step, W, g), fullRef), floorRef);
		const double v = n >= 3 ? (double)std::max(E - e[0], 0.0f) / ref : 0.0;
		e[0] = e[1]; e[1] = e[2]; e[2] = E;
		for (int k = 0; k < 4; k++) d[k] = d[k + 1];
		d[4] = v;
		n++;
		return v;
	}
	// a hit fires at the first frame that tops the three before it and is not topped by the next one. kept as fired.
	// returns the frame of the hit, or -1
	long long pick(double delta, int wait)
	{
		const long long c = n - 2;
		if (c < 3) return -1;
		if (d[3] > delta && c - last >= wait && d[3] >= std::max(d[0], std::max(d[1], d[2])) && d[3] >= d[4]) { last = c; return c; }
		return -1;
	}
};

// which beat, one in k, lasting changes begin on (k = 4: the beat that starts the bar; k = 32: the phrase).
// see Starts in demo_live.py
struct Starts
{
	int k, span, window, best = 0;
	long long first = 0, count = 0;      // count = items so far
	std::vector<double> a;
	std::deque<std::array<double, 16>> items;   // the last 2 x span of them
	std::map<long long, double> steps;
	double fade;
	Starts(int k_, int span_, int window_) : k(k_), span(span_), window(window_), a(k_, 0.0), fade(pow(0.5, 1.0 / 128.0)) {}
	const std::array<double, 16>& item(long long i) const { return items[(size_t)(i - (count - (long long)items.size()))]; }
	int add(const std::array<double, 16>& x, bool mayMove)
	{
		items.push_back(x);
		count++;
		while ((int)items.size() > 2 * span) items.pop_front();
		for (double& v : a) v *= fade;
		const int sp = span, rc = span / 2;
		long long m = count - sp;
		if (m >= sp)
		{
			double sum = 0;
			for (int c = 0; c < 16; c++)
			{
				double after = 0, before = 0;
				for (int j = 0; j < sp; j++) { after += item(m + j)[c]; before += item(m - sp + j)[c]; }
				const double df = after / sp - before / sp;
				sum += df * df;
			}
			steps[m] = sqrt(sum);
		}
		m -= rc;
		if (steps.count(m - rc))
		{
			const double sm = steps[m];
			bool peak = true;
			for (long long j = m - rc; j <= m + rc; j++) if (steps[j] > sm) peak = false;
			if (peak)
			{
				std::vector<double> past;
				for (long long j = m - sp + 1 - window; j < m - sp + 1; j++) if (steps.count(j)) past.push_back(steps[j]);
				double usual = 0;
				if (!past.empty())
				{
					std::sort(past.begin(), past.end());
					usual = past.size() % 2 ? past[past.size() / 2] : 0.5 * (past[past.size() / 2 - 1] + past[past.size() / 2]);
				}
				usual = std::max(usual, CHANGE_FLOOR);
				a[(size_t)pmod(m + first, k)] += std::min(std::max(sm / usual - 1.5, 0.0), 2.0);
				const int b = (int)(std::max_element(a.begin(), a.end()) - a.begin());
				if (mayMove && b != best && a[b] > 1.5 * a[best]) best = b;
			}
			steps.erase(steps.begin(), steps.lower_bound(m - sp - window - 2));
		}
		return best;
	}
	void restart(long long first_) { std::fill(a.begin(), a.end(), 0.0); items.clear(); steps.clear(); count = 0; first = first_; }
};

struct LaneMemory
{
	double mem[STEPS], cur[STEPS];
	long long bar = 0;
	int quiet = 99, d = 0;
	bool hasBar = false, hasD = false;
	LaneMemory() { for (int i = 0; i < STEPS; i++) mem[i] = cur[i] = 0; }
};

struct Trace   // filled only when Engine::keep is set: the comparison against the python run reads it
{
	std::vector<double> dLow, dMid, dHigh, tension;
	std::vector<std::array<double, 18>> slow;   // low, lowmid, mid, high, total, centroid, 12 pitch classes
	std::vector<Beat> beats;
	std::vector<Hit> hits;
	std::vector<std::array<double, 3>> tempo;   // now, coarse bpm, salience
	std::vector<Arm> arms;
	std::vector<std::array<double, 2>> moments;   // big moments on a bar start: when known, size
	std::vector<std::array<double, 4>> marks;     // big moments and drops as published: when it sounded, when known, kind (0 or 3), size
	std::vector<float> bands;                      // the namer's bands, frame after frame, when Engine::keepBands is set
};

class Engine
{
public:
	bool autoBar = true;      // let the votes move the bar start
	bool keep = false;        // keep everything in 'trace'
	bool keepBands = false;   // keep the namer's bands of every frame in 'trace' too
	Trace trace;
	std::vector<Hit> newHits;      // what became known since clearNew()
	std::vector<Beat> newBeats;
	std::vector<Arm> newArms;      // warnings judged
	std::vector<double> newMoments;   // big moments on a bar start: the size each had when it first counted as big (not published)
	// beside the port: what the sound is, and the last of everything for whoever publishes it
	Extras extras;
	std::deque<Hit> events;           // the last 256 hits, in the order they became known
	std::deque<Beat> beats;           // the last 64 beats
	std::deque<Arm> armLog;           // the last 16 warnings, open ones included
	std::deque<Moment> momentLog;     // the last 16 big moments (energy jumps)
	double armTension = ARM_TENSION;  // tension over this, within armBeats of the expected phrase start, warns
	double armBeats = ARM_BEATS;
	double armSure = 0.3;             // no warning while the clock's confidence is under this (not in the python version)
	double sensitivity = 0.5;         // big moments: 0 the fewest, 1 the most. each step of 0.5 halves or doubles the jump asked for

	explicit Engine(double inputRate)
		: inRate(inputRate), SR(inputRate / 2.0), FPS(SR / OHOP), SFPS(SR / HOP),
		  extras(inputRate / 2.0), fft512(512), fft1024(1024), fft2048(2048), fft4096(4096),
		  y(8192), ys(8192), oHist(4096), osHist(4096), oAll(2048), slowRows(256),
		  cLow(16384), cLoud(16384), cCent(16384), low2Hist(16384), loudNow(16384), centNow(16384), densNow(16384),
		  barAt(4, 4, 16), phraseAt(32, 16, 32)
	{
		levelStep = (int)nearbyint(1.0 * FPS);
		levelW = (int)(60.0 * FPS);
		levelG = pow(0.5, 1.0 / (60.0 * FPS));
		tempoEvery = (int)nearbyint(0.5 * FPS);
		tempoFirst = (int)(4.0 * FPS);
		tempoW = (int)(8.0 * FPS);
		waitShort = (int)nearbyint(0.055 * FPS);
		waitLow = (int)nearbyint(0.10 * FPS);
		// the hit timing corrections were measured at 22,050 hz; they scale with the window's length in time
		biasShort = 0.005 * 22050.0 / SR;
		biasLow = 0.0075 * 22050.0 / SR;
		// band edges in bins. hit curves: low under 150 hz (1024 window), mid 150 to 4000, high above (512 window)
		for (int k = 0; k <= 256; k++) { const double f = k * SR / 512; if (f >= 150 && f < 4000) { if (midLo < 0) midLo = k; midHi = k + 1; } }
		for (int k = 0; k <= 512; k++) if (k * SR / 1024 < 150) lowHi = k + 1;
		const double edges[5] = { 0, 150, 800, 4000, 11025 };
		for (int b = 0; b < 4; b++)
		{
			slowLo[b] = slowHi[b] = 0;
			bool any = false;
			for (int k = 0; k <= 1024; k++)
			{
				const double f = k * SR / 2048;
				if (f >= edges[b] && f < edges[b + 1]) { if (!any) { slowLo[b] = k; any = true; } slowHi[b] = k + 1; }
			}
		}
		for (int i = 0; i < N_EPS; i++) fitEps[i] = -0.02 + 0.04 * i / (N_EPS - 1);
		for (int k = 0; k < FIT_BEATS; k++) fitW[k] = pow(0.9, k + 1);
		for (int i = 0; i < N_BPM; i++) { bpms[i] = 70.0 + 0.5 * i; prior[i] = exp(-0.5 * pow(log2(bpms[i] / 120.0) / 0.6, 2)); }
		buildChroma();
		reset();
	}

	// 44,100 and 48,000 hz are halved to the analysis rate. other rates are not supported in this version
	bool supported() const { return inRate == 44100.0 || inRate == 48000.0; }
	double analysisRate() const { return SR; }

	void reset()
	{
		for (double& v : inRing) v = 0;
		for (double& v : inRingS) v = 0;
		inCount = 0; nY = 0;
		y.clear(); ys.clear();
		extras.reset();
		events.clear(); beats.clear(); armLog.clear(); momentLog.clear();
		nextId = 1; nMoments = 0; stereo = false; beatSure = 0;
		for (auto& l : laneE) for (float& v : l) v = 0;
		for (auto& l : sideE) for (auto& c : l) for (float& v : c) v = 0;
		for (OpenHit& o : openHit) o = OpenHit();
		bandHist.clear(); toName.clear(); namedFrame = -1;
		for (long long& t : instTag) t = -1;
		low.clear(); mid.clear(); high.clear(); full512.clear(); full1024.clear();
		oHist.clear(); osHist.clear(); oAll.clear();
		oPrev1 = oPrev2 = 0;
		midEvents.clear();
		slowRows.clear(); nSlow = 0;
		for (double& b : belief) b = 0;
		haveP = false; P = B = 0;
		refined = false; decided = 0; disagree = 0; typ = 0; contrast = 0;
		nBeats = 0; haveBeat = false; d = 0;
		barAt.restart(0); phraseAt.restart(0); barAt.best = phraseAt.best = 0;
		haveF = false; barNo = -1; barN = 0; moves = 0;
		for (LaneMemory& m : lanes) m = LaneMemory();
		moments.clear(); releasePending = false; knownTimes.clear();
		arms.clear(); armedFor.clear(); phraseShifts = 0;
		cLow.clear(); cLoud.clear(); cCent.clear(); low2Hist.clear(); loudNow.clear(); centNow.clear(); densNow.clear();
		cLow.push(0.0); cLoud.push(0.0); cCent.push(0.0);
		acc = 0; since = 1000000000; tensionNow = 0;
		clearJump(); dropsSeen = 0;
		clearNew();
		trace = Trace();
	}

	void clearNew() { newHits.clear(); newBeats.clear(); newArms.clear(); newMoments.clear(); }

	// feed audio in order. right may be null for mono
	void push(const float* left, const float* right, int n)
	{
		stereo = right != nullptr;
		for (int i = 0; i < n; i++)
		{
			inRing[inCount % 64] = right ? 0.5 * ((double)left[i] + (double)right[i]) : (double)left[i];
			inRingS[inCount % 64] = right ? 0.5 * ((double)left[i] - (double)right[i]) : 0.0;
			inCount++;
			// output sample m sits at input sample 2m and reads 20 samples either side
			const long long k = inCount - 21;
			if (k >= 0 && (k & 1) == 0)
			{
				const long long c = k;     // centre, in input samples
				double acc2 = DECIMATE_TAPS[20] * inAt(c);
				for (int j = 1; j <= 20; j++) acc2 += DECIMATE_TAPS[20 - j] * (inAt(c - j) + inAt(c + j));
				y.push((float)acc2);
				double accS = 0;
				if (stereo)
				{
					accS = DECIMATE_TAPS[20] * sideAt(c);
					for (int j = 1; j <= 20; j++) accS += DECIMATE_TAPS[20 - j] * (sideAt(c - j) + sideAt(c + j));
				}
				ys.push((float)accS);
				nY++;
				if (nY >= 512 && (nY - 512) % OHOP == 0) step();
			}
		}
	}

	// "this is beat one": snaps to the nearest beat and replaces the automatic answer
	void tapBar()
	{
		if (!haveBeat) return;
		const long long nt = phase() < 0.5 ? last.n : last.n + 1;
		const int nd = (int)pmod(nt, 4);
		std::fill(barAt.a.begin(), barAt.a.end(), 0.0);
		barAt.a[nd] = 4.0;      // two full votes: the finder needs more than 6 in fresh votes to move it
		barAt.best = nd;
		d = nd;
		moves = 0;
		if (nt == last.n && last.beat != 1) { barNo++; barN = last.n; last.bar = barNo; }
		last.d = nd;
		last.beat = (int)pmod(last.n - nd, 4) + 1;
		if (!beats.empty()) beats.back() = last;
	}

	// "a phrase starts here": the nearest beat becomes beat one of the first bar of a phrase
	void tapPhrase()
	{
		if (!haveBeat) return;
		const long long nt = phase() < 0.5 ? last.n : last.n + 1;
		tapBar();
		std::fill(phraseAt.a.begin(), phraseAt.a.end(), 0.0);
		phraseAt.best = (int)pmod(nt, 32);
		phraseAt.a[phraseAt.best] = 4.0;
		phraseShifts = 0;
		last.phraseBar = nt == last.n ? 1 : 8;
		if (!beats.empty()) beats.back() = last;
	}

	double time() const { return (double)nY / SR; }
	bool hasBeat() const { return haveBeat; }
	double bpm() const { return haveP ? 60.0 / P : 0.0; }
	double nextBeat() const { return haveP ? std::max(B - time(), 0.0) : 0.0; }
	double phase() const { return haveP ? std::min(std::max(1.0 - (B - time()) / P, 0.0), 1.0) : 0.0; }
	double tension() const { return tensionNow; }
	int beatInBar() const { return haveBeat ? last.beat : 0; }
	long long bar() const { return haveBeat ? last.bar + 1 : 0; }
	int barMoves() const { return moves; }
	int phraseBar() const { return haveBeat ? last.phraseBar : 0; }
	int phraseMoves() const { return phraseShifts; }
	// seconds until the next phrase is expected to start; 0 until a bar has been counted
	double nextPhrase() const
	{
		if (!haveBeat || last.bar < 0) return 0.0;
		return std::max(last.time + beatsToPhrase() * last.period - time(), 0.0);
	}
	bool warning() const { return !arms.empty(); }
	// seconds until the moment the open warning expects; 0 from that beat until the verdict
	double warningNext() const
	{
		double t = 1e9;
		for (const Arm& a : arms) t = std::min(t, a.t1);
		return arms.empty() ? 0.0 : std::max(t - time(), 0.0);
	}
	double evidence() const { return contrast; }
	// how sure the clock is that there is a beat to follow, 0 to 1
	double confidence() const { return beatSure; }
	// the clock as it stands: whether a tempo is held, seconds per beat, when the next beat is due, the last one that sounded
	bool hasTempo() const { return haveP; }
	double period() const { return P; }
	double nextBeatTime() const { return B; }
	const Beat& lastBeat() const { return last; }
	// how sure a hit of instrument k (kick, snare, hat, bass) is on sixteenth g, counted as Hit::g16: the share of
	// the four bars before that had one there, and 0 when fewer than two of them did
	float expected(int k, long long g) const
	{
		int n = 0;
		for (int b = 1; b <= 4; b++)
		{
			const long long s = g - 16 * b;
			if (s >= 0 && instTag[s & (INST_SLOTS - 1)] == s && instMem[k][s & (INST_SLOTS - 1)] > 0) n++;
		}
		return n >= 2 ? n / 4.0f : 0.0f;
	}
	long long momentCount() const { return nMoments; }      // big moments since reset; momentLog holds the last of them
	// hits known over the last bar, per beat
	double density() const { return densityNow; }

private:
	double inAt(long long i) const { return i < 0 ? 0.0 : inRing[i % 64]; }
	double sideAt(long long i) const { return i < 0 ? 0.0 : inRingS[i % 64]; }

	void buildChroma()   // librosa.filters.chroma(sr, n_fft=4096), base c, weighted around octave 5
	{
		const int nfft = 4096, nc = 12, cols = nfft / 2 + 1;
		std::vector<double> frq(nfft), width(nfft);
		for (int i = 1; i < nfft; i++) frq[i] = nc * log2((i * SR / nfft) / (440.0 / 16.0));
		frq[0] = frq[1] - 1.5 * nc;
		for (int i = 0; i < nfft - 1; i++) width[i] = std::max(frq[i + 1] - frq[i], 1.0);
		width[nfft - 1] = 1.0;
		chromaW.assign((size_t)nc * cols, 0.0f);
		for (int i = 0; i < cols; i++)
		{
			double col[12], norm = 0;
			for (int c = 0; c < nc; c++)
			{
				double D = frq[i] - c;
				D = fmod(D + 6.0 + 10.0 * nc, (double)nc);
				if (D < 0) D += nc;
				D -= 6.0;
				col[c] = exp(-0.5 * pow(2.0 * D / width[i], 2));
				norm += col[c] * col[c];
			}
			norm = sqrt(norm);
			const double oct = exp(-0.5 * pow((frq[i] / nc - 5.0) / 2.0, 2));
			for (int c = 0; c < nc; c++)
				chromaW[(size_t)pmod(c - 3, nc) * cols + i] = (float)(col[c] / norm * oct);
		}
	}

	void frame(int n, float* out) const   // the newest n samples
	{
		for (int i = 0; i < n; i++) out[i] = y.at(nY - n + i);
	}

	// ---- one instant: nY samples heard, a hit-curve frame ends here
	void step()
	{
		const long long i = (nY - 512) / OHOP;          // frame of the mid and high curves
		const long long il = i - 4;                      // frame of the low curve that ends at the same sample
		const bool slowNow = nY >= 2048 && (nY - 2048) % HOP == 0;
		if (slowNow) slowFrame();

		float buf[1024], m[513];
		if (il >= 0) frame(1024, buf);       // the low curve's window is twice as long and starts four frames later
		else frame(512, buf + 512);
		fft512.mags(buf + 512, m);
		double eMid = 0, eHigh = 0, eFull = 0;
		for (int k = 0; k <= 256; k++) { eFull += m[k]; if (k >= midLo && k < midHi) eMid += m[k]; else if (k >= midHi) eHigh += m[k]; }
		laneE[1][i & 7] = (float)eMid; laneE[2][i & 7] = (float)eHigh;
		if (stereo)
		{
			float sbuf[1024];
			sideFrame(512, sbuf);
			sides(fft512, sbuf, midLo, midHi, sideE[1], i);
			sides(fft512, sbuf, midHi, 257, sideE[2], i, false);
		}
		const double fullRef = 0.02 * full512.update((float)eFull, levelStep, levelW, levelG);
		const double dMid = mid.curve((float)eMid, fullRef, NOISE_FLOOR * 512 / 4, levelStep, levelW, levelG);
		const double dHigh = high.curve((float)eHigh, fullRef, NOISE_FLOOR * 512 / 4, levelStep, levelW, levelG);
		double dLow = 0;
		if (il >= 0)
		{
			fft1024.mags(buf, m);
			std::array<float, IB> row;
			instBands.pool(m, row.data());
			bandHist.push(row);
			if (keepBands) trace.bands.insert(trace.bands.end(), row.begin(), row.end());
			double eLow = 0, eFullL = 0;
			for (int k = 0; k <= 512; k++) { eFullL += m[k]; if (k < lowHi) eLow += m[k]; }
			laneE[0][il & 7] = (float)eLow;
			if (stereo)
			{
				float sbuf[1024];
				sideFrame(1024, sbuf);
				sides(fft1024, sbuf, 0, lowHi, sideE[0], il);
			}
			const double fullRefL = 0.02 * full1024.update((float)eFullL, levelStep, levelW, levelG);
			dLow = low.curve((float)eLow, fullRefL, NOISE_FLOOR * 1024 / 4, levelStep, levelW, levelG);
		}
		if (keep) { trace.dMid.push_back(dMid); trace.dHigh.push_back(dHigh); if (il >= 0) trace.dLow.push_back(dLow); }

		// the clock reads the mid curve, smoothed over three frames; the smoothed value of frame i-1 needs frame i
		const double o = std::min(dMid, 1.0);
		if (i >= 1) osHist.push(0.25 * oPrev2 + 0.5 * oPrev1 + 0.25 * o);
		oPrev2 = oPrev1; oPrev1 = o;
		oHist.push(o);
		oAll.push(o + std::min(dHigh, 1.0) + (il >= 0 ? std::min(dLow, 1.0) : 0.0));

		const double now = 512.0 / SR + (double)i / FPS;
		clock(i, now);

		// hits that become known at this instant. the mid one first: a low hit is stamped back onto it
		const long long cm = mid.pick(0.15, waitShort), ch = high.pick(0.15, waitShort), cl = il >= 0 ? low.pick(0.15, waitLow) : -1;
		Hit hLow{}, hMid{}, hHigh{};
		if (cm >= 0)
		{
			hMid = { (cm * OHOP + 256) / SR - biasShort, ((cm + 1) * OHOP + 512) / SR, 1, std::min(mid.d[3], 1.0), 0, 0, 0, 0 };
			hMid.pan = hitPan(1, cm);
			midEvents.push_back({ hMid.time, hMid.known });
			while (!midEvents.empty() && midEvents.front().first < hMid.time - 2.0) midEvents.pop_front();
		}
		if (ch >= 0)
		{
			hHigh = { (ch * OHOP + 256) / SR - biasShort, ((ch + 1) * OHOP + 512) / SR, 2, std::min(high.d[3], 1.0), 0, 0, 0, 0 };
			hHigh.pan = hitPan(2, ch);
		}
		if (cl >= 0)
		{
			hLow = { (cl * OHOP + 512) / SR - biasLow, ((cl + 1) * OHOP + 1024) / SR, 0, std::min(low.d[3], 1.0), 0, 0, 0, 0 };
			hLow.pan = hitPan(0, cl);
			// the sharp onset just before it (up to 90 ms), or failing that just after (12 ms)
			double early = 0, firstIn = 0;
			bool anyEarly = false, any = false;
			for (const auto& e : midEvents)
				if (e.first >= hLow.time - 0.09 && e.first <= hLow.time + 0.012)
				{
					if (!any) { firstIn = e.first; any = true; }
					if (e.first <= hLow.time + 1e-9) { early = e.first; anyEarly = true; }
				}
			if (any) hLow.time = anyEarly ? early : firstIn;
		}
		// a landing is judged on what was known by then: hits known at this instant count only if it is the instant
		judge(now, false);
		// a sound's length: the lane's energy is followed from its hit; the next hit in the lane ends it at the latest
		if (il >= 0) follow(0, il, (il * OHOP + 512) / SR);
		follow(1, i, (i * OHOP + 256) / SR);
		follow(2, i, (i * OHOP + 256) / SR);
		if (cl >= 0) { sizeHit(hLow); open(0, hLow, cl); }
		if (cm >= 0) { sizeHit(hMid); open(1, hMid, cm); }
		if (ch >= 0) { sizeHit(hHigh); open(2, hHigh, ch); }
		judge(now, true);
		nameHits(il);

		if (slowNow)
		{
			tensionFrame();
			arm(now);
			jumpFrame();
			// the slow frame's own moment is the middle of its window: where in the beat that was
			const double ct = extras.columnTime(extras.n), x = haveBeat ? (ct - last.time) / last.period : 0.0;
			extras.slow(slowRows.at(nSlow - 1), slowP2.data(), nSlow > 4 ? slowP4.data() : nullptr, slowMr.data(), slowMi.data(),
				fft2048.re.data(), stereo ? fft2048.im.data() : nullptr, slowLo, slowHi, haveBeat ? x - floor(x) : -1.0, haveBeat ? last.period : 0.0,
				tensionNow, densityNow, !arms.empty(), beatSure, jumpPass);
			if (extras.dropCount > dropsSeen)
			{
				dropsSeen = extras.dropCount;
				if (keep) trace.marks.push_back({ extras.drops.back().time, time(), 3.0, extras.drops.back().size });
			}
		}
	}

	// ---- beside the port: the place and the length of a hit
	void sideFrame(int n, float* out) const
	{
		for (int i = 0; i < n; i++) out[i] = ys.at(nY - n + i);
	}

	// the energy of the left and of the right side in bins k0 up to k1, from the middle's spectrum still held by the
	// transform and the side's. left = middle + side, right = middle - side
	void sides(FFT& f, const float* side, int k0, int k1, float (*out)[8], long long frame, bool fresh = true)
	{
		if (fresh)
		{
			for (int k = 0; k <= f.n / 2; k++) { stepMr[k] = f.re[k]; stepMi[k] = f.im[k]; }
			f.spectrum(side);
		}
		double L = 0, R = 0;
		for (int k = k0; k < k1; k++)
		{
			const double lr = stepMr[k] + f.re[k], li = stepMi[k] + f.im[k], rr = stepMr[k] - f.re[k], ri = stepMi[k] - f.im[k];
			L += sqrt(lr * lr + li * li);
			R += sqrt(rr * rr + ri * ri);
		}
		out[0][frame & 7] = (float)L;
		out[1][frame & 7] = (float)R;
	}

	// which side a hit came from: how much each side's energy in its band rose over the three frames before it
	double hitPan(int lane, long long c) const
	{
		if (!stereo) return 0.0;
		const double dl = std::max(sideE[lane][0][c & 7] - sideE[lane][0][(c - 3) & 7], 0.0f);
		const double dr = std::max(sideE[lane][1][c & 7] - sideE[lane][1][(c - 3) & 7], 0.0f);
		return dl + dr > 0 ? (dr - dl) / (dl + dr) : 0.0;
	}

	struct OpenHit { long long id = 0, frame = 0; double time = 0; float pre = 0, peak = 0; };

	// a hit waits until the bands reach NM_AHEAD frames past its own, then is named where it is stored
	void nameHits(long long il)
	{
		for (size_t k = 0; k < toName.size();)
		{
			const long long id = toName[k].first, f = toName[k].second;
			if (f + NM_AHEAD > il) { k++; continue; }
			if (f >= NM_PRE && !events.empty() && id >= events.front().id)
			{
				Hit& h = events[(size_t)(id - events.front().id)];
				// hits of several bands that start in one frame are one sound: it is named once
				if (f != namedFrame) { nameHit(bandHist, f, lastNames); namedFrame = f; }
				for (int k = 0; k < NM_INST; k++) h.inst[k] = lastNames[k];
				h.named = time();
				for (int k = 0; k < NM_INST; k++) if (h.inst[k] >= NM_LINE[k]) extras.mark(H_KICK + k, h.time, (float)h.strength);
				// and it is remembered on its sixteenth, for what to expect a bar on
				if (h.g16 >= 0)
				{
					const int slot = (int)(h.g16 & (INST_SLOTS - 1));
					if (instTag[slot] != h.g16) { instTag[slot] = h.g16; for (int k = 0; k < NM_INST; k++) instMem[k][slot] = 0; }
					for (int k = 0; k < NM_INST; k++) if (h.inst[k] >= NM_LINE[k]) instMem[k][slot] = std::max(instMem[k][slot], (float)h.strength);
				}
				if (keep) trace.hits[(size_t)(id - 1)] = h;
			}
			toName.erase(toName.begin() + k);
		}
	}

	void close(int lane, double length)
	{
		OpenHit& o = openHit[lane];
		if (o.id && !events.empty() && o.id >= events.front().id)
		{
			Hit& h = events[(size_t)(o.id - events.front().id)];
			h.length = std::max(length, 0.005);
			h.open = 0;
			if (keep) trace.hits[(size_t)(o.id - 1)] = h;
		}
		o.id = 0;
	}

	void open(int lane, const Hit& h, long long c)
	{
		close(lane, h.time - openHit[lane].time);
		openHit[lane] = { h.id, c, h.time, laneE[lane][(c - 3) & 7], std::max(laneE[lane][c & 7], laneE[lane][(c + 1) & 7]) };
	}

	// the sound is over once its lane's energy has fallen half way back to where it was before the hit.
	// 'middle' is the middle of the window that just ended, where that energy sits in time
	void follow(int lane, long long f, double middle)
	{
		OpenHit& o = openHit[lane];
		if (!o.id) return;
		const float E = laneE[lane][f & 7];
		if (f - o.frame <= 4) o.peak = std::max(o.peak, E);
		if ((f - o.frame >= 2 && E < o.pre + 0.5f * (o.peak - o.pre)) || middle - o.time > 8.0) close(lane, middle - o.time);
	}

	// ---- slow features: four band levels, loudness, brightness and twelve pitch classes per 23 ms
	void slowFrame()
	{
		float buf[4096], m[2049];
		frame(2048, buf);
		fft2048.mags(buf, m);
		SlowRow r{};
		double total = 0, cent = 0;
		for (int k = 0; k <= 1024; k++) { slowMr[k] = fft2048.re[k]; slowMi[k] = fft2048.im[k]; }
		for (int k = 0; k <= 1024; k++)
		{
			const float p = m[k] * m[k];
			slowP2[k] = p;
			total += p;
			cent += (double)p * (k * SR / 2048);
			for (int b = 0; b < 4; b++) if (k >= slowLo[b] && k < slowHi[b]) r.band[b] += p;
		}
		r.total = (double)(float)total;
		r.cent = cent / ((double)(float)total + 1e-12);
		for (int b = 0; b < 4; b++) r.band[b] = (double)(float)r.band[b];
		if (nSlow >= 4)     // the 186 ms window that ends at the same instant
		{
			frame(4096, buf);
			fft4096.mags(buf, m);
			for (int k = 0; k <= 2048; k++) slowP4[k] = m[k] = m[k] * m[k];
			for (int c = 0; c < 12; c++)
			{
				double s = 0;
				const float* w = &chromaW[(size_t)c * 2049];
				for (int k = 0; k <= 2048; k++) s += (double)w[k] * m[k];
				r.chroma[c] = (float)s;
			}
		}
		slowRows.push(r);
		// the side's spectrum stays in the transform until the extras have read it
		if (stereo) { sideFrame(2048, buf); fft2048.spectrum(buf); }
		if (keep)
		{
			std::array<double, 18> t;
			for (int b = 0; b < 4; b++) t[b] = r.band[b];
			t[4] = r.total; t[5] = r.cent;
			for (int c = 0; c < 12; c++) t[6 + c] = r.chroma[c];
			trace.slow.push_back(t);
		}
		nSlow++;
	}

	bool beatFeature(double ta, double tb, std::array<double, 16>& out) const
	{
		double band[4] = { 0, 0, 0, 0 }, ch[12] = { 0 };
		int cnt = 0;
		for (long long s = nSlow - 1; s >= 0 && s > nSlow - 250; s--)
		{
			const double happened = (s * HOP + 1024) / SR;
			if (happened < ta) break;
			if (happened >= tb) continue;
			const SlowRow& r = slowRows.at(s);
			for (int b = 0; b < 4; b++) band[b] += r.band[b];
			for (int c = 0; c < 12; c++) ch[c] += r.chroma[c];
			cnt++;
		}
		if (!cnt) return false;
		const double floorPow = pow(NOISE_FLOOR * 2048 / 4, 2);
		double norm = 0;
		for (int c = 0; c < 12; c++) { ch[c] /= cnt; norm += ch[c] * ch[c]; }
		norm = sqrt(norm) + 1e-12;
		for (int b = 0; b < 4; b++) out[b] = log10(band[b] / cnt + floorPow);
		for (int c = 0; c < 12; c++) out[4 + c] = ch[c] / norm;
		return true;
	}

	// ---- the clock
	static double peak3(const double* a, int n, int i)
	{
		if (i <= 0 || i >= n - 1) return 0.0;
		const double den = a[i - 1] - 2 * a[i] + a[i + 1];
		return den < 0 ? std::min(std::max(0.5 * (a[i - 1] - a[i + 1]) / den, -0.5), 0.5) : 0.0;
	}

	// slide a beat grid over the hit curve heard so far: the sixteen beat positions before the coming beat.
	// the curve is read as np.interp reads it, and counts as zero outside what is known
	void gridFit(long long lastIdx, double t0, double P0, double B0, bool anywhere, double& Pout, double& Bout, double& sRaw, double& contrastOut)
	{
		const double fitStep = 0.25 / FPS, stepPhi = fitStep / P0;
		const int nphi = (int)ceil(1.0 / stepPhi);
		fitS.assign((size_t)N_EPS * nphi, 0.0);
		fitSw.assign((size_t)N_EPS * nphi, 0.0);
		std::vector<double> dphi(nphi), wphi(nphi), Bd(nphi);
		for (int b = 0; b < nphi; b++)
		{
			dphi[b] = (-0.5 + b * stepPhi) * P0;
			wphi[b] = anywhere ? 1.0 : 0.5 + 0.5 * exp(-0.5 * pow(dphi[b] / (0.1 * P0), 2));
			Bd[b] = B0 + dphi[b];
		}
		// up to 217,000 lookups follow, so the stretch of the curve the grids can reach is copied out of the ring once
		const double lowest = ((B0 - 0.5 * P0) - FIT_BEATS * P0 * 1.02 - t0) * FPS;
		const long long j0 = std::max(std::max<long long>(0, (long long)floor(lowest) - 1), osHist.n - (long long)osHist.v.size());
		fitCurve.resize((size_t)std::max<long long>(lastIdx - j0 + 1, 1));
		double highest = 0;
		for (long long j = j0; j <= lastIdx; j++) { fitCurve[(size_t)(j - j0)] = osHist.at(j); highest = std::max(highest, fitCurve[(size_t)(j - j0)]); }
		const double* cv = fitCurve.data();
		const double first = (double)j0, lastD = (double)lastIdx;
		double weps[N_EPS], wsum = 0;
		for (int a = 0; a < N_EPS; a++) weps[a] = exp(-0.5 * pow(fitEps[a] / 0.01, 2));
		for (int k = 0; k < FIT_BEATS; k++) wsum += fitW[k];
		fitDone.assign((size_t)N_EPS * nphi, 0);
		// one grid: period P0 x (1 + eps[a]), next beat at Bd[b]
		auto grid = [&](int a, int b) -> double
		{
			const size_t ix = (size_t)a * nphi + b;
			if (!fitDone[ix])
			{
				const double Pc = P0 * (1 + fitEps[a]);
				double sum = 0;
				for (int k = 1; k <= FIT_BEATS; k++)
				{
					const double idx = ((Bd[b] - k * Pc) - t0) * FPS;
					if (idx < first || idx > lastD) continue;
					const long long lo = (long long)idx;
					const double* q = cv + (lo - j0);
					sum += (lo >= lastIdx ? q[0] : q[0] + (q[1] - q[0]) * (idx - (double)lo)) * fitW[k - 1];
				}
				fitS[ix] = sum;
				fitSw[ix] = sum * wphi[b] * weps[a];
				fitDone[ix] = 1;
			}
			return fitSw[ix];
		};
		// the best grid is wanted, and most cannot be it: a grid scores at most 'cap' times its two weights, so
		// once a good one is found the far ones are skipped unread. the search starts where the weights are
		// highest. numpy's argmax keeps the first of equals, which matters when the curve is all zero: grid (0, 0)
		const double cap = highest * wsum;
		int ba = 0, bb = 0;
		double best = grid(0, 0);
		const int a0 = N_EPS / 2, b0 = nphi / 2;
		for (int da = 0; da <= a0; da++)
			for (int sa = 0; sa < (da ? 2 : 1); sa++)
			{
				const int a = sa ? a0 + da : a0 - da;
				if (a < 0 || a >= N_EPS || cap * weps[a] <= best) continue;
				for (int db = 0; db <= nphi - b0; db++)
					for (int sb = 0; sb < (db ? 2 : 1); sb++)
					{
						const int b = sb ? b0 + db : b0 - db;
						if (b < 0 || b >= nphi || cap * weps[a] * wphi[b] <= best) continue;
						const double sw = grid(a, b);
						if (sw > best) { best = sw; ba = a; bb = b; }
					}
			}
		// what the answer still needs: the best grid's neighbours, and its whole row for the contrast
		for (int b = 0; b < nphi; b++) grid(ba, b);
		std::vector<double> colA(N_EPS, 0.0);
		for (int a = std::max(ba - 1, 0); a <= std::min(ba + 1, N_EPS - 1); a++) colA[a] = grid(a, bb);
		const double eps = fitEps[ba] + peak3(colA.data(), N_EPS, ba) * (fitEps[1] - fitEps[0]);
		const double dp = dphi[bb] + peak3(&fitSw[(size_t)ba * nphi], nphi, bb) * fitStep;
		double mean = 0;
		for (int b = 0; b < nphi; b++) mean += fitS[(size_t)ba * nphi + b];
		mean /= nphi;
		Pout = P0 * (1 + eps);
		Bout = B0 + dp;
		sRaw = fitS[(size_t)ba * nphi + bb];
		contrastOut = sRaw / (mean + 1e-9);
	}

	void forget()   // the beat count lost its place in the music: the votes no longer fit
	{
		barAt.restart(nBeats);
		phraseAt.restart(nBeats);
	}

	void clock(long long i, double now)
	{
		const double t0 = 256.0 / SR - biasShort;
		if (i >= tempoFirst && i % tempoEvery == 0)
		{
			// for each candidate tempo: how well the last seconds repeat at that beat and its multiples
			const int n = (int)std::min<long long>(i + 1, tempoW);
			std::vector<double> x(n);
			double mean = 0;
			for (int t = 0; t < n; t++) { x[t] = oAll.at(i + 1 - n + t); mean += x[t]; }
			mean /= n;
			for (double& v : x) v -= mean;
			const int maxLag = std::min(n - 1, (int)ceil(4 * 60.0 * FPS / 70.0) + 1);
			std::vector<double> acf(maxLag + 1);
			fft4096.selfMatch(x.data(), n, maxLag, acf.data());
			for (int L = 0; L <= maxLag; L++) acf[L] /= (n - L);
			double c[N_BPM], sc[N_BPM], scMax = 0;
			for (int b = 0; b < N_BPM; b++)
			{
				const double lag = 60.0 * FPS / bpms[b];
				double s = 0;
				for (int k = 1; k <= 4; k++)
				{
					const double xi = std::min(k * lag, (double)maxLag);
					const int lo = std::min((int)floor(xi), maxLag - 1);
					s += (acf[lo] + (acf[lo + 1] - acf[lo]) * (xi - lo)) / k;
				}
				c[b] = std::max(s, 0.0);
				sc[b] = c[b] * prior[b];
				scMax = std::max(scMax, sc[b]);
			}
			double sure = 0;
			if (scMax > 0)
			{
				int j = 0;
				for (int b = 0; b < N_BPM; b++) { belief[b] = 0.8 * belief[b] + 0.2 * sc[b] / scMax; if (belief[b] > belief[j]) j = b; }
				const double coarse = bpms[j] + peak3(belief, N_BPM, j) * 0.5;
				const double sal = c[j] / (acf[0] + 1e-12);
				sure = std::min(std::max((sal - SALIENCE_MIN) / (SURE_AT - SALIENCE_MIN), 0.0), 1.0);
				if (keep) trace.tempo.push_back({ now, coarse, sal });
				double s_;
				if (!haveP)
				{
					gridFit(i - 1, t0, 60.0 / coarse, now + 30.0 / coarse, true, P, B, s_, contrast);
					haveP = true; refined = true; decided = now;
				}
				else
				{
					// half or double the current tempo is the same grid, not a new tempo
					const double r = log2(coarse * P / 60.0);
					const double off = std::min(fabs(r + 1), std::min(fabs(r), fabs(r - 1)));
					if (off > log2(1.03) && sal >= SALIENCE_MIN)
					{
						if (++disagree >= 4)      // two seconds of a clearly different tempo: start the grid again
						{
							gridFit(i - 1, t0, 60.0 / coarse, now + 30.0 / coarse, true, P, B, s_, contrast);
							if (haveBeat && B - last.time < 0.5 * P) B += P;
							refined = true; decided = now; disagree = 0;
							forget();
						}
					}
					else disagree = 0;
				}
			}
			// beside the port: how sure the clock is, from how well the last seconds repeat at its tempo, eased over about two seconds
			beatSure += 0.25 * (sure - beatSure);
		}
		if (!haveP) return;
		if (!refined && now >= B - P / 2)
		{
			double P2, B2, sRaw, con;
			gridFit(i - 1, t0, P, B, false, P2, B2, sRaw, con);
			if (sRaw >= 0.25 * typ && sRaw > 1e-6)     // too little on the grid: coast on the last tempo and phase
			{
				contrast = con;
				if (fabs(B2 - B) > 0.25 * P) forget();
				P = P2;
				B = B2 >= now - 2 / FPS ? B2 : B2 + P2;
				typ = 0.9 * typ + 0.1 * sRaw;
			}
			else contrast = 0.0;
			refined = true; decided = now;
		}
		if (now >= B)
		{
			const long long n = nBeats;
			if (n >= 1)
			{
				std::array<double, 16> F;
				if (beatFeature(last.time, B, F)) { lastF = F; haveF = true; }
				if (haveF)
				{
					if (barAt.count == 0) barAt.first = phraseAt.first = n - 1;
					const int was = d;
					d = barAt.add(lastF, autoBar);
					if (d != was) moves++;
					const int wasP = phraseAt.best;
					if (phraseAt.add(lastF, autoBar) != wasP) phraseShifts++;
				}
			}
			const int bib = (int)pmod(n - d, 4);
			if (bib == 0)
			{
				barNo++;
				if (barNo == 0) phraseAt.best = (int)pmod(n, 32);    // until the music says otherwise, the first bar heard starts a phrase
				barN = n;
			}
			last = { B, decided, P, n, d, bib + 1, barNo, barNo >= 0 ? (int)(pmod(barN - phraseAt.best, 32) / 4) + 1 : 0, contrast };
			haveBeat = true;
			nBeats++;
			newBeats.push_back(last);
			beats.push_back(last);
			if (beats.size() > 64) beats.pop_front();
			if (keep) trace.beats.push_back(last);
			B += P;
			refined = false;
		}
	}

	// ---- size: how hard, times how strong the position is, times how new for this lane at this point in the bar
	void sizeHit(Hit& h)
	{
		knownTimes.push_back(h.known);
		const double s = h.strength;
		if (!haveBeat)
		{
			h.size = s * 0.22; h.bar = -1; h.step = 0; h.novelty = 1.0; h.g16 = -1;
		}
		else
		{
			const Beat& b = last;
			LaneMemory& st = lanes[h.lane];
			const long long q = (long long)nearbyint((h.time - b.time) / (b.period / 4));
			const long long g = b.n * 4 + q;
			const long long sib = (b.beat - 1) * 4 + q;
			const long long bar = b.bar + fdiv(sib, STEPS);
			int pb = b.phraseBar;
			if (sib >= STEPS) pb = pb % 8 + 1;
			const int stepIdx = (int)pmod(sib, STEPS);
			if (st.hasD && b.d != st.d)     // the bar start moved: what was remembered moves with it
			{
				const int k = -4 * (int)pmod(b.d - st.d, 4);
				double m2[STEPS], c2[STEPS];
				for (int x = 0; x < STEPS; x++) { m2[x] = st.mem[pmod(x - k, STEPS)]; c2[x] = st.cur[pmod(x - k, STEPS)]; }
				for (int x = 0; x < STEPS; x++) { st.mem[x] = m2[x]; st.cur[x] = c2[x]; }
			}
			st.d = b.d; st.hasD = true;
			if (!st.hasBar) { st.bar = bar; st.hasBar = true; }
			while (st.bar < bar)
			{
				double mx = 0;
				for (int x = 0; x < STEPS; x++) mx = std::max(mx, st.cur[x]);
				st.quiet = mx < 0.05 ? st.quiet + 1 : 0;
				for (int x = 0; x < STEPS; x++) { st.mem[x] = 0.5 * st.mem[x] + 0.5 * st.cur[x]; st.cur[x] = 0; }
				st.bar++;
			}
			double nov = std::min(std::max((s - st.mem[stepIdx]) / std::max(s, 1e-6), 0.0), 1.0);
			double mx = 0;
			for (int x = 0; x < STEPS; x++) mx = std::max(mx, st.cur[x]);
			if (st.quiet >= 2 && mx < 0.05) nov = 1.0;      // the lane comes back after two or more silent bars
			st.cur[stepIdx] = std::max(st.cur[stepIdx], s);
			double w;
			if (stepIdx == 0) w = ((pb == 1 && sib >= STEPS) || (pb == 1 && sib < STEPS && b.bar >= 0 && sib == 0)) ? 1.0 : 0.75;
			else w = stepIdx % 4 == 0 ? 0.5 : stepIdx % 2 == 0 ? 0.32 : 0.22;
			h.size = s * w * (0.35 + 0.65 * nov);
			h.bar = bar; h.step = stepIdx; h.novelty = nov; h.g16 = g;
			// a big moment on a bar start lets the tension go
			double& m = moments[g];
			const double was = m, nowSize = std::min(1.0, sqrt(was * was + h.size * h.size));
			m = nowSize;
			if (stepIdx == 0 && was < RELEASE_SIZE && RELEASE_SIZE <= nowSize)
			{
				releasePending = true;
				newMoments.push_back(nowSize);
				// no longer published alone: it gives an energy jump that comes with it its time and a larger size
				barStarts.push_back({ h.time, h.known, nowSize });
				if (barStarts.size() > 8) barStarts.pop_front();
				if (keep) trace.moments.push_back({ h.known, nowSize });
			}
			if (moments.size() > 256) moments.erase(moments.begin(), moments.lower_bound(g - 64));
		}
		h.id = nextId++;
		h.open = 1;
		toName.push_back({ h.id, (long long)floor((h.time * SR - 512.0) / OHOP + 0.5) });
		newHits.push_back(h);
		events.push_back(h);
		if (events.size() > 256) events.pop_front();
		extras.mark(H_HIT_LOW + h.lane, h.time, (float)h.strength);
		extras.mark(H_SIZE_LOW + h.lane, h.time, (float)h.size);
		extras.mark(H_SURPRISE, h.time, (float)(h.strength * h.novelty));
		if (keep) trace.hits.push_back(h);
	}

	// ---- the warning: see arm_live in demo_live.py
	long long beatsToPhrase() const   // from the last beat to the next phrase start
	{
		const int nxt = last.phraseBar % 8 + 1;
		return (5 - last.beat) + 4 * pmod(9 - nxt, 8);
	}

	void arm(double now)
	{
		if (!haveBeat || last.bar < 0 || tensionNow < armTension || beatSure < armSure) return;
		const long long until = beatsToPhrase(), target = last.n + until;
		const double t1 = last.time + until * last.period;
		if (t1 - now > armBeats * last.period || armedFor.count(target)) return;
		armedFor.insert(target);
		armedFor.erase(armedFor.begin(), armedFor.lower_bound(target - 256));
		arms.push_back({ now, t1, t1 + CONFIRM_WAIT, 0.0, target, 0 });
		armLog.push_back(arms.back());
		if (armLog.size() > 16) armLog.pop_front();
	}

	void judge(double now, bool reached)
	{
		for (size_t k = 0; k < arms.size();)
		{
			Arm& a = arms[k];
			if (reached ? a.judged > now : a.judged >= now) { k++; continue; }
			const auto m = moments.find(a.target * 4);
			a.landed = m == moments.end() ? 0.0 : m->second;
			a.result = a.landed >= RELEASE_SIZE ? 1 : 2;
			for (Arm& l : armLog) if (l.target == a.target) l = a;
			newArms.push_back(a);
			if (keep) trace.arms.push_back(a);
			arms.erase(arms.begin() + k);
		}
	}

	// ---- big moments, once per slow frame (beside the port): an energy jump, or the music back after a short break
	void clearJump()
	{
		jumpPow.clear(); fullPow.clear(); jumpLevel.clear(); jumpFull.clear(); jumpSeen.clear(); jumpSize.clear();
		jumpZ.clear(); barStarts.clear();
		jumpFrom = jumpFirst = -1;
		jumpLo = jumpHi = jumpUsual = 0;
		jumpLast = -1e9; lastZ = 0;
		breakAt = -1;
		jumpPass = false;
	}

	// the p-th fraction of the last n values of a series
	double quantile(const Hist<float>& h, long long n, double p)
	{
		n = std::min(n, std::min(h.n, (long long)h.v.size()));
		jumpScratch.resize((size_t)n);
		for (long long j = 0; j < n; j++) jumpScratch[(size_t)j] = h.at(h.n - n + j);
		const size_t k = (size_t)(p * (double)(n - 1));
		std::nth_element(jumpScratch.begin(), jumpScratch.begin() + k, jumpScratch.end());
		return jumpScratch[k];
	}

	// the median of values a up to b of a series
	double median(const Hist<float>& h, long long a, long long b)
	{
		jumpScratch.resize((size_t)(b - a));
		for (long long j = a; j < b; j++) jumpScratch[(size_t)(j - a)] = h.at(j);
		std::nth_element(jumpScratch.begin(), jumpScratch.begin() + jumpScratch.size() / 2, jumpScratch.end());
		return jumpScratch[jumpScratch.size() / 2];
	}

	// the power mean, in db, of the last n values of a series of powers
	static double powerMean(const Hist<double>& h, long long n)
	{
		double p = 0;
		for (long long j = 0; j < n; j++) p += h.at(h.n - 1 - j);
		return 10 * log10(p / (double)n);
	}

	// the hardest hit known from a to b, or a when there is none
	double hardestHit(double a, double b) const
	{
		double when = a, top = -1;
		for (const Hit& h : events) if (h.time >= a && h.time <= b && h.strength > top) { top = h.strength; when = h.time; }
		return when;
	}

	void addMoment(double when, double t, double size)
	{
		momentLog.push_back({ when, t, size });
		if (momentLog.size() > 16) momentLog.pop_front();
		nMoments++;
		extras.mark(H_MOMENT, when, (float)size);
		if (keep) trace.marks.push_back({ when, t, 0.0, size });
	}

	// a drop marks the arrival from 'since' on already, or waits to be told the music jumped with it
	bool dropped(double since) const
	{
		return extras.dropAt >= since || (extras.dropCount && extras.drops.back().time >= since);
	}

	void jumpFrame()
	{
		const long long i = nSlow - 1;
		const double t = time();
		jumpPass = false;
		// a new song after a silence starts its own range
		if (extras.silence >= RESTART) { if (jumpFrom >= 0) clearJump(); return; }
		if (jumpFrom < 0) jumpFrom = i;
		const SlowRow& r = slowRows.at(i);
		const double fl = pow(NOISE_FLOOR * 2048 / 4, 2);      // as in beatFeature: a silent frame is the floor, not -90 db
		double full = 0;
		for (int b = 0; b < 4; b++) full += 10 * log10(r.band[b] + fl) / 4;
		jumpPow.push(pow(10.0, 0.05 * (10 * log10(r.total + fl) + full)));
		fullPow.push(pow(10.0, 0.1 * full));
		// energy as a power mean, so its hits speak for it and the gaps between them do not pull it down: over the last
		// half bar, which evens out the swing from beat to beat, and over a quarter second, to see a break
		const bool sure = haveBeat && beatSure >= BEAT_SURE;
		const double beat = sure ? last.period : 0.5;
		const long long n = i - jumpFrom + 1;      // frames of this song so far; jumpLevel.at(s) is the level of its frame s
		const long long nS = std::min(n, std::max<long long>(1, llround(JUMP_NOW * beat * SFPS))), nL = llround(16 * beat * SFPS);
		const double level = powerMean(jumpPow, nS), quarter = powerMean(jumpPow, std::min(n, llround(0.25 * SFPS)));
		jumpLevel.push((float)level);
		jumpFull.push((float)powerMean(fullPow, nS));
		// against the median of the four bars before
		const long long b0 = std::max<long long>(0, n - nS - nL), b1 = n - nS;
		if (b1 - b0 < nL / 2) return;
		const double before = median(jumpLevel, b0, b1), jump = level - before;
		const double fullBefore = median(jumpFull, b0, b1), body = jumpFull.at(n - 1) - fullBefore;
		// the song's range and its usual jump, gathered from JUMP_SETTLE into the song (not its fade-in or a crossfade), read
		// again once a second. the top forgets after JUMP_MEMORY; the floor and the usual jump keep the song so far
		if (t - (jumpFrom * HOP + 2048) / SR >= JUMP_SETTLE) { jumpSeen.push((float)level); jumpSize.push((float)fabs(jump)); }
		if (jumpSize.n && (jumpSize.n == 1 || n % (long long)SFPS == 0))
		{
			jumpHi = quantile(jumpSeen, llround(JUMP_MEMORY * SFPS), 0.98);
			jumpLo = std::min(quantile(jumpSeen, jumpSeen.n, 0.10), jumpHi - RANGE_MIN);
			jumpUsual = quantile(jumpSize, jumpSize.n, 0.75);
		}
		// the bars before, judged against the song's range or the new level when that tops it: early in a song the range is short
		const double range = std::max(jumpHi - jumpLo, 1e-6), high = (level - jumpLo) / range, from = (before - jumpLo) / std::max(range, level - jumpLo);
		const double f = pow(2.0, 1.0 - 2.0 * sensitivity);
		// jumping high in the song's range: a drop with no beat to follow needs this much
		jumpPass = jump >= f * JUMP_DB && jump >= f * JUMP_USUAL * jumpUsual && high >= JUMP_HIGH;
		if (t - (jumpFrom * HOP + 2048) / SR < JUMP_SONG) return;

		// the music back after a short break: it cut out (the last quarter second fell under the music before by BREAK_DB or
		// BREAK_USUAL times the song's usual jump, within BREAK_RISE of falling half that far), from high in the song's range, and slammed
		// back (within BREAK_BACK of it, within BREAK_RISE of being half that deep) for BREAK_HOLD beats. the break counts from
		// where it was half that deep, BREAK_MIN to BREAK_MAX long. the music before: the median of the bars before, which
		// a strummed or plucked part's peaks do not lift; high in the range is judged on it or the last half bar
		const double deep = std::max(BREAK_DB, BREAK_USUAL * jumpUsual) * f;
		if (breakAt < 0)
		{
			if (quarter < before - 0.5 * deep && (std::max(before, level) - jumpLo) / range >= JUMP_HIGH) { breakAt = breakDeep = t; breakRef = before; breakLow = quarter; breakCut = -1; backAt = -1; }
		}
		else
		{
			breakLow = std::min(breakLow, quarter);
			if (breakCut < 0 && quarter < breakRef - deep) breakCut = t;
			if (quarter <= breakRef - 0.5 * deep) { breakDeep = t; backAt = -1; }
			else if (quarter >= breakRef - BREAK_BACK) { if (backAt < 0) backAt = t; }
			else backAt = -1;
			if (breakCut < 0 ? t - breakAt > BREAK_RISE : breakCut - breakAt > BREAK_RISE) breakAt = -1;    // it faded: not a cut
			else if (backAt >= 0 && backAt - breakDeep > BREAK_RISE) breakAt = -1;          // it swelled back: not a slam
			else if ((backAt < 0 ? t : backAt) - breakAt > BREAK_MAX) breakAt = -1;         // a breakdown: the jump's business
			else if (backAt >= 0 && t - backAt >= BREAK_HOLD * beat)
			{
				const double len = backAt - breakAt, at = breakAt;
				breakAt = -1;
				if (len >= BREAK_MIN && t - jumpLast >= BREAK_REST && !dropped(at))
				{
					jumpLast = t;
					lastZ = 1;      // a jump right after it must be clearly bigger than the least that counts
					// as big as the break was long and deep
					addMoment(hardestHit(backAt - 0.15, backAt + 0.15), t, std::min(1.0, 0.4 + 0.3 * std::min(1.0, len / BREAK_FULL) + 0.3 * std::min(1.0, (breakRef - breakLow) / (3 * BREAK_DB))));
				}
			}
		}

		// an arrival: the jump with body (the fullness rising at least JUMP_BODY as much as the loudness), from bars no
		// higher than JUMP_FROM in the range. a riser or a boom is loud in one band; an arrival fills them
		if (!jumpPass || body < JUMP_BODY * (2 * jump - body) || from > JUMP_FROM) { jumpFirst = -1; return; }
		if (jumpFirst < 0) jumpFirst = i;
		const double t1 = (jumpFirst * HOP + 2048) / SR;
		const double z = jump / std::max(f * JUMP_USUAL * jumpUsual, f * JUMP_DB);
		// one arrival, one mark: the frames passing must have begun after the last mark, and a while after it unless this
		// is a clearly bigger arrival (a riser taken for one, then the drop)
		if (t1 <= jumpLast || (t1 - jumpLast < JUMP_REST && z < JUMP_BIGGER * lastZ)) return;
		// where it began: back from its first passing frame while the fullness there still stood well over the bars before
		const double firstBody = jumpFull.at(jumpFirst - jumpFrom) - fullBefore;
		long long j = jumpFirst;
		while (j > std::max(jumpFrom + 1, jumpFirst - nL / 2) && jumpFull.at(j - 1 - jumpFrom) - fullBefore > 0.25 * firstBody) j--;
		const double rise = ((j - 1) * HOP + 2048) / SR;
		// a big moment on a bar start where it began fires it at once; else it must hold
		const Moment* bar = nullptr;
		for (const Moment& bs : barStarts) if (bs.time >= rise - 0.5 * beat && bs.time <= t1 + 0.5 * beat && (!bar || bs.size > bar->size)) bar = &bs;
		if (!bar && (double)(i - jumpFirst) < JUMP_HOLD * beat * SFPS) return;
		if (extras.dropAt >= rise - beat) return;
		jumpLast = t;
		lastZ = z;
		if (dropped(rise - beat)) return;
		// its time: the hardest hit from where it began to where it first passed, or that bar start when it is close by
		double when = hardestHit(rise - 0.05, t1);
		if (bar && fabs(bar->time - when) <= 0.25 * beat) when = bar->time;
		// its size: its rank among the big moments of the last JUMP_MEMORY (the biggest is 1), a quarter of it from how far over what counts
		while (!jumpZ.empty() && jumpZ.front()[0] < t - JUMP_MEMORY) jumpZ.pop_front();
		double below = 1;
		for (const auto& x : jumpZ) if (x[1] <= z) below++;
		const double size = std::min(1.0, below / (double)(jumpZ.size() + 1) * (0.75 + 0.25 * std::min(1.0, (z - 1) / (JUMP_FULL - 1))) + (bar ? JUMP_BONUS * bar->size : 0.0));
		jumpZ.push_back({ t, z });
		addMoment(when, t, size);
	}

	// ---- tension: see mix_signals in demo_analyze.py and tension_live in demo_live.py
	double pastMean(const Hist<double>& c, long long i, long long frames) const
	{
		const long long a = std::max<long long>(i + 1 - frames, 0);
		return (c.at(i + 1) - c.at(a)) / (double)std::max<long long>(i + 1 - a, 1);
	}

	void tensionFrame()
	{
		const long long i = nSlow - 1;
		const SlowRow& r = slowRows.at(i);
		const double t = (i * HOP + 2048) / SR;
		const double per = haveBeat ? last.period : 0.5;
		// the histories hold about six minutes; a bar never comes near that
		const long long fpb = std::min<long long>(std::max<long long>(1, (long long)nearbyint(4 * per * SFPS)), 400);
		cLow.push(cLow.at(i) + sqrt(r.band[0]));
		cLoud.push(cLoud.at(i) + 10 * log10(r.total + 1e-9));
		cCent.push(cCent.at(i) + log2(r.cent + 1.0));
		const double lowFast = pastMean(cLow, i, fpb);
		low2Hist.push(pastMean(cLow, i, 2 * fpb));
		double lowRef = 0;
		for (long long j = std::max<long long>(0, i - 32 * fpb); j <= i; j++) lowRef = std::max(lowRef, low2Hist.at(j));
		const double withheld = lowRef > 1e-6 ? std::min(std::max(1.0 - lowFast / (lowRef + 1e-9), 0.0), 1.0) : 0.0;
		loudNow.push(pastMean(cLoud, i, fpb));
		centNow.push(pastMean(cCent, i, fpb));
		while (!knownTimes.empty() && knownTimes.front() <= t - 60.0) knownTimes.pop_front();
		double dn = 0;
		for (double k : knownTimes) if (k <= t && k > t - 4 * per) dn += 1;
		densNow.push(dn);
		densityNow = dn / 4.0;
		if (releasePending) { acc *= 0.2; since = 0; releasePending = false; }
		const long long lb = std::min(std::min(4 * fpb, since), i);
		double loudRise = 0, brightRise = 0, dens = 0;
		if (lb >= fpb / 2)
		{
			loudRise = std::min(1.0, std::max(0.0, (loudNow.at(i) - loudNow.at(i - lb)) / 6.0));
			brightRise = std::min(1.0, std::max(0.0, (centNow.at(i) - centNow.at(i - lb)) / 1.0));
			dens = std::min(1.0, std::max(0.0, (densNow.at(i) - densNow.at(i - lb)) / std::max(densNow.at(i - lb), 8.0)));
		}
		double raw = 0.45 * withheld + 0.2 * dens + 0.2 * brightRise + 0.15 * loudRise;
		raw *= std::min(1.0, (double)since / (2.0 * fpb));
		const double a = exp(-1.0 / fpb);
		acc = a * acc + (1 - a) * raw;
		since++;
		tensionNow = std::min(std::max(acc / 0.6, 0.0), 1.0);
		if (keep) trace.tension.push_back(tensionNow);
	}

	const double inRate, SR, FPS, SFPS;
	FFT fft512, fft1024, fft2048, fft4096;
	double inRing[64], inRingS[64];
	long long inCount = 0, nY = 0, nSlow = 0;
	Hist<float> y, ys;            // the sound at the analysis rate: the middle (l + r) / 2, and the side (l - r) / 2
	// beside the port
	bool stereo = false;
	long long nextId = 1, nMoments = 0;
	double densityNow = 0, beatSure = 0;
	float laneE[3][8] = {}, sideE[3][2][8] = {};      // the last eight frames of each lane's energy: whole, and left and right
	OpenHit openHit[3];
	InstBands instBands{ SR };
	Hist<std::array<float, IB>> bandHist = Hist<std::array<float, IB>>(64);      // the namer's bands of the last frames of the low curve
	std::deque<std::pair<long long, long long>> toName;      // hits not named yet: id, the frame of the bands they started in
	long long namedFrame = -1;      // the frame last named, and what it was named
	float lastNames[NM_INST] = {};
	// per instrument, how hard the hit named so on each of the last sixteenths was; instTag says which sixteenth a slot holds
	static const int INST_SLOTS = 128;
	long long instTag[INST_SLOTS];
	float instMem[NM_INST][INST_SLOTS];
	double stepMr[513], stepMi[513];
	std::vector<float> slowP2 = std::vector<float>(1025), slowP4 = std::vector<float>(2049);
	std::vector<double> slowMr = std::vector<double>(1025), slowMi = std::vector<double>(1025);
	int levelStep, levelW, tempoEvery, tempoFirst, tempoW, waitShort, waitLow;
	double levelG, biasShort, biasLow;
	int midLo = -1, midHi = 0, lowHi = 0, slowLo[4], slowHi[4];
	std::vector<float> chromaW;
	Band low, mid, high;
	Level full512, full1024;
	Hist<double> oHist, osHist, oAll;
	double oPrev1 = 0, oPrev2 = 0;
	std::deque<std::pair<double, double>> midEvents;
	Hist<SlowRow> slowRows;
	// clock
	double fitEps[N_EPS], fitW[FIT_BEATS], bpms[N_BPM], prior[N_BPM], belief[N_BPM];
	std::vector<double> fitS, fitSw, fitCurve;
	std::vector<char> fitDone;
	bool haveP = false, refined = false, haveBeat = false, haveF = false;
	double P = 0, B = 0, decided = 0, typ = 0, contrast = 0;
	int disagree = 0, d = 0, moves = 0, phraseShifts = 0;
	long long nBeats = 0, barNo = -1, barN = 0;
	Beat last{};
	std::array<double, 16> lastF{};
	Starts barAt, phraseAt;
	// sizes
	LaneMemory lanes[3];
	std::map<long long, double> moments;
	bool releasePending = false;
	std::deque<double> knownTimes;
	std::vector<Arm> arms;             // open warnings
	std::set<long long> armedFor;      // beats already warned about
	// tension
	Hist<double> cLow, cLoud, cCent, low2Hist, loudNow, centNow, densNow;
	double acc = 0, tensionNow = 0;
	long long since = 1000000000;
	// big moments from an energy jump, per slow frame of the song playing now
	Hist<double> jumpPow = Hist<double>(1024), fullPow = Hist<double>(1024);      // its energy and its fullness, as power
	Hist<float> jumpLevel = Hist<float>(1024), jumpFull = Hist<float>(1024);     // the same over the last half bar, db
	Hist<float> jumpSeen = Hist<float>(16384);        // that energy, from JUMP_SETTLE into the song: up to about six minutes
	Hist<float> jumpSize = Hist<float>(16384);        // how far it stood off the bars before, db
	std::vector<float> jumpScratch;
	std::deque<Moment> barStarts;                     // the last big moments on a bar start (the onset rule)
	std::deque<std::array<double, 2>> jumpZ;          // the recent jumps that marked: when, and the jump over what counts
	long long jumpFrom = -1, jumpFirst = -1, dropsSeen = 0;      // the song's first slow frame; the first of the frames passing now
	double jumpLo = 0, jumpHi = 0, jumpUsual = 0, jumpLast = -1e9, lastZ = 0;
	double breakAt = -1, breakCut = -1, breakDeep = 0, breakRef = 0, breakLow = 0, backAt = -1;   // a break: since, fully deep since, last half deep, the music before, its lowest, back since
	bool jumpPass = false;                            // this frame jumps high in the song's range (the first three tests): a drop with no beat needs it
};

}  // namespace foresight
