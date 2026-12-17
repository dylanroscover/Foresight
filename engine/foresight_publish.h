// what the operator shows of the music: the channels, and one texture of floats that carries the same values,
// the spectrum, the last beats, hits and key moments, and the last seconds of everything.
// all of it is given as of display time: 'delay' seconds behind what was heard, so that a picture can wait for
// speakers that are slower than the listener. the clock alone can run 'lead' seconds ahead of that, because a
// beat that is due can be shown before it sounds; a hit cannot.
// with a delay, a hit shows at its own time plus the delay, not when it was found: the wait hides the finding.
// no touchdesigner code in here.
#pragma once
#include "foresight_core.h"
#include <cstring>

namespace foresight {

enum {
#define X(n) C_##n,
#include "fs_channels.inc"
#undef X
	N_CHANS };
static const char* const CHAN_NAMES[N_CHANS] = {
#define X(n) #n,
#include "fs_channels.inc"
#undef X
};

// the texture: one float per pixel, rows counted from the bottom (td/foresight.glsl reads it: keep the two in step)
static const int TEX_W = 512, TEX_H = 140;
static const int ROW_NOW = 0;             // the channels, in order, then from META on what only the texture carries
static const int ROW_SPECTRUM = 1;        // NB bands, low to high
static const int ROW_BEATS = 2;           // 3 rows, newest first: seconds since the beat, its number in the bar, its bar in the phrase
static const int ROW_MARKS = 5;           // 3 rows, newest first: seconds since it showed (when it sounded, or later when it was known later; a landing as old as the moment or drop it confirms), kind (0 big moment, 1 warned and landed, 2 warned and nothing came, 3 the low end came back), size
static const int ROW_EVENTS = 8;          // 14 rows, newest first: seconds since it sounded, lane, strength, size, novelty, place in the bar (0..15), pan, length, still sounding, number, and the namer's answers for kick, snare, hat and bass (0 until it has named the hit)
static const int ROW_EXPECT = 22;         // 2 rows: seconds until each of the coming sixteenths; under it, per instrument (kick, snare, hat, bass: EXPECT_STEPS columns each), how sure a hit on each is
static const int ROW_HIST = 24;           // N_HIST rows, one column per slow frame, the newest at the right edge
static const int ROW_SPECTROGRAM = 76;    // NB rows of the same
static const int MAX_EVENTS = 128, MAX_BEATS = 64, MAX_MARKS = 32, EVENT_ROWS = 14, EXPECT_STEPS = 16;
static const double SAME_CALL = 0.05;     // hits named the same instrument within this many seconds are one call of it
static const double SAME_EVENT = 0.5;     // a landing on a beat this close to a big moment or drop already shown, from when it sounded
                                          // to when it was sure, confirms it
// the last three are the operator's own cost per cook in milliseconds, eased: listening, working this out, handing the texture over
enum { META = 96, M_HIST_AGE = META, M_HIST_RATE, M_EVENTS, M_BEATS, M_MARKS, M_DELAY, M_LEAD, M_PERIOD, M_COST_LISTEN, M_COST_SHOW, M_COST_UPLOAD, M_EXPECT };

class Publisher
{
public:
	double delay = 0, lead = 0;      // seconds
	float chan[N_CHANS];
	std::vector<float> tex;

	Publisher() : tex((size_t)TEX_W * TEX_H, 0.0f) { reset(); }

	void reset()
	{
		for (float& v : chan) v = 0;
		std::fill(tex.begin(), tex.end(), 0.0f);
		pending.clear(); unnamed.clear(); shown.clear(); marks.clear(); judged.clear();
		shownMarks = 0;
		for (double& t : lastCall) t = -1e9;
		seenId = 0; count = 0; momentsShown = 0; dropsShown = 0; beatShown = -1; heard = 0;
	}

	// once per cook, after the engine has been fed (or not: display time moves on only with the sound)
	void update(const Engine& e, double lost)
	{
		const double now = e.time();
		if (now < heard) reset();      // the engine started again
		heard = now;
		const double T = now - delay, Tc = T + lead;
		const Extras& x = e.extras;
		float* v = chan;
		// pulses last one cook
		v[C_beat] = v[C_moment] = v[C_confirmed] = v[C_cancelled] = v[C_surprise] = v[C_drop] = 0;
		v[C_kick] = v[C_snare] = v[C_hat] = v[C_bass] = 0;
		for (int k = C_hit_low; k <= C_hit_high_strength; k++) v[k] = 0;

		// ---- the clock, as of Tc
		const double P = e.period();
		long long n = -1;      // the beat Tc falls in, as the engine counts them
		double phase = 0, next = 0;
		int inBar = 0, phraseBar = 0;
		long long bar = 0, ahead = 0;
		if (e.hasBeat())
		{
			const Beat& last = e.lastBeat();
			if (Tc >= last.time)
			{
				// past the last beat that sounded: the coming ones lie where the clock expects them
				const double B = e.nextBeatTime();
				ahead = Tc < B ? 0 : (long long)floor((Tc - B) / P) + 1;
				phase = ahead ? (Tc - B) / P - (double)(ahead - 1) : std::min(std::max(1.0 - (B - Tc) / P, 0.0), 1.0);
				next = B + ahead * P - Tc;
				n = last.n + ahead;
				const long long q = (last.beat - 1) + ahead;
				inBar = (int)(q % 4) + 1;
				bar = last.bar + 1 + q / 4;
				phraseBar = last.phraseBar ? (int)((last.phraseBar - 1 + q / 4) % 8) + 1 : 0;
			}
			else
			{
				// behind it: the beats as they were counted
				for (size_t j = e.beats.size(); j-- > 0;)
					if (e.beats[j].time <= Tc)
					{
						const Beat& b = e.beats[j];
						const double t1 = e.beats[j + 1].time;      // exists: Tc is before the last beat
						phase = (Tc - b.time) / (t1 - b.time);
						next = t1 - Tc;
						n = b.n; inBar = b.beat; bar = b.bar + 1; phraseBar = b.phraseBar;
						break;
					}
			}
			// a clock that runs ahead can be corrected under it: the count never steps back
			if (n < beatShown) { n = beatShown; phase = 0; }
			if (n > beatShown) { v[C_beat] = 1; beatShown = n; }
		}
		else if (e.hasTempo())
		{
			phase = std::min(std::max(1.0 - (e.nextBeatTime() - Tc) / P, 0.0), 1.0);
			next = std::max(e.nextBeatTime() - Tc, 0.0);
		}
		v[C_time] = (float)now;
		v[C_bpm] = (float)e.bpm();
		v[C_beat_phase] = (float)phase;
		v[C_beat_next] = (float)next;
		v[C_beat_in_bar] = (float)inBar;
		v[C_bar] = (float)bar;
		v[C_bar_moves] = (float)e.barMoves();
		v[C_phrase_bar] = (float)phraseBar;
		v[C_phrase_moves] = (float)e.phraseMoves();
		double toPhrase = e.nextPhrase();
		if (toPhrase > 0)
		{
			toPhrase -= Tc - now;
			if (toPhrase < 0) toPhrase += 32 * P;
			else if (toPhrase > 32 * P) toPhrase -= 32 * P;
		}
		v[C_phrase_next] = (float)toPhrase;
		v[C_lost] = (float)lost;

		// ---- hits: each shows once, when display time reaches its own time
		for (const Hit& h : e.events) if (h.id > seenId) { pending.push_back(h.id); unnamed.push_back(h.id); seenId = h.id; }
		std::vector<const Hit*> due;
		for (size_t k = 0; k < pending.size();)
		{
			const Hit* h = find(e, pending[k]);
			if (h && h->time > T) { k++; continue; }
			if (h) due.push_back(h);
			pending.erase(pending.begin() + k);
		}
		std::sort(due.begin(), due.end(), [](const Hit* a, const Hit* b) { return a->time < b->time || (a->time == b->time && a->id < b->id); });
		for (const Hit* h : due)
		{
			shown.push_front({ h->id, ++count });
			// one cook can hold several hits in a band: the biggest one speaks for it
			if ((float)h->size >= v[C_hit_low + h->lane])
			{
				v[C_hit_low + h->lane] = (float)h->size;
				v[C_hit_low_strength + h->lane] = (float)h->strength;
				v[C_hit_low_pan + h->lane] = (float)h->pan;
			}
			// how much of what was just heard is new for its place in the bar
			v[C_surprise] += (float)(h->strength * h->novelty);
		}
		while (shown.size() > MAX_EVENTS) shown.pop_back();
		v[C_events] = (float)count;
		// the instruments: a hit speaks for one once display time has reached it and the namer has named it, which
		// takes 70 ms or so longer than finding it. the value is how hard the hit was
		for (size_t k = 0; k < unnamed.size();)
		{
			const Hit* h = find(e, unnamed[k]);
			if (h && (h->time > T || h->named == 0)) { k++; continue; }
			if (h)
				for (int i = 0; i < NM_INST; i++)
					if (h->inst[i] >= NM_LINE[i] && fabs(h->time - lastCall[i]) > SAME_CALL)
					{
						v[C_kick + i] = std::max(v[C_kick + i], (float)h->strength);
						lastCall[i] = h->time;
					}
			unnamed.erase(unnamed.begin() + k);
		}

		// ---- key moments. each shows from the display time it is first shown at, as early as the delay allows and never
		// before it sounded: one known later than that starts fresh, so what follows its age is not cut short
		while (momentsShown < e.momentCount())
		{
			const long long i = momentsShown - (e.momentCount() - (long long)e.momentLog.size());
			if (i >= 0)
			{
				const Moment& m = e.momentLog[(size_t)i];
				if (m.time > T) break;
				v[C_moment] = std::max(v[C_moment], (float)m.size);
				marks.push_front({ std::max(m.time, T), m.time, m.known, 0, m.size });
				shownMarks++;
			}
			momentsShown++;
		}
		// the low end: in or out as of T, since when, and the times it came back
		bool lowIn = false;
		double lowSince = 0;
		for (const LowChange& c : x.lowLog) if (c.time <= T) { lowIn = c.in; lowSince = c.time; }
		v[C_low_end] = lowIn ? 1.0f : 0.0f;
		v[C_low_end_age] = (float)std::max(T - lowSince, 0.0);
		while (dropsShown < x.dropCount)
		{
			const long long i = dropsShown - (x.dropCount - (long long)x.drops.size());
			if (i >= 0)
			{
				const Drop& d = x.drops[(size_t)i];
				if (d.time > T) break;
				v[C_drop] = std::max(v[C_drop], (float)d.size);
				marks.push_front({ std::max(d.time, T), d.time, d.time, 3, d.size });
				shownMarks++;
			}
			dropsShown++;
		}
		// a warning shows from the moment it was given until its verdict is shown, which waits for the landing. a landing
		// that confirms a big moment or drop already shown is the same event: it takes that mark's time, so the looks
		// reacting to it do not start again (after the moments and drops above, so one shown in this block counts)
		bool warn = false;
		double warnNext = 1e9;
		for (const Arm& a : e.armLog)
		{
			if (a.t0 > T || std::find(judged.begin(), judged.end(), a.target) != judged.end()) continue;
			if (a.result && a.t1 <= T)
			{
				if (a.result == 1) v[C_confirmed] = std::max(v[C_confirmed], (float)a.landed);
				else v[C_cancelled] = 1;
				double from = std::max(a.t1, T);
				if (a.result == 1)
					for (const Mark& k : marks)
						if ((k.kind == 0 || k.kind == 3) && a.t1 >= k.at - SAME_EVENT && a.t1 <= k.known + SAME_EVENT) { from = k.time; break; }
				marks.push_front({ from, a.t1, a.judged, a.result, a.landed });
				shownMarks++;
				judged.push_back(a.target);
				if (judged.size() > 32) judged.pop_front();
				continue;
			}
			warn = true;
			warnNext = std::min(warnNext, a.t1);
		}
		// what is expected: the sixteenths coming after display time, about a bar of them, and for each instrument how sure
		// a hit on each is, from what the four bars before had there. first the beats that sounded, then the ones the clock expects
		float expIn[EXPECT_STEPS], expSure[NM_INST][EXPECT_STEPS];
		int nExp = 0;
		for (int k = 0; k < NM_INST; k++) v[C_kick_next + k] = -1;
		if (e.hasBeat() && P > 0)
		{
			auto sixteenth = [&](double when, long long g)
			{
				if (when <= T || nExp >= EXPECT_STEPS) return;
				expIn[nExp] = (float)(when - T);
				for (int k = 0; k < NM_INST; k++)
				{
					expSure[k][nExp] = e.expected(k, g);
					if (expSure[k][nExp] > 0 && v[C_kick_next + k] < 0) v[C_kick_next + k] = (float)(when - T);
				}
				nExp++;
			};
			for (size_t j = 0; j + 1 < e.beats.size(); j++)
				if (e.beats[j + 1].time > T)
					for (int s = 0; s < 4; s++) sixteenth(e.beats[j].time + s * (e.beats[j + 1].time - e.beats[j].time) / 4, e.beats[j].n * 4 + s);
			const Beat& last = e.lastBeat();
			const double B = e.nextBeatTime();
			for (int s = 0; s < 4; s++) sixteenth(last.time + s * (B - last.time) / 4, last.n * 4 + s);
			for (int j = 1; j <= 8 && nExp < EXPECT_STEPS; j++)
				for (int s = 0; s < 4; s++) sixteenth(B + (j - 1) * P + s * P / 4, (last.n + j) * 4 + s);
		}
		while (marks.size() > MAX_MARKS) marks.pop_back();
		v[C_warning] = warn ? 1.0f : 0.0f;
		v[C_warning_next] = warn ? (float)std::max(warnNext - T, 0.0) : 0.0f;

		// ---- what the sound is, from the slow frame display time falls in
		const long long cT = std::min((long long)floor((T * e.analysisRate() - 1024.0) / HOP), x.n - 1 + AHEAD);
		const bool have = cT >= 0 && x.n > 0;
		auto at = [&](int row) { return have ? x.get(row, cT) : 0.0f; };
		static const int from[][2] = { { C_tension, H_TENSION }, { C_confidence, H_CONFIDENCE }, { C_sound, H_SOUND },
			{ C_level, H_LEVEL }, { C_level_low, H_LEVEL_LOW }, { C_level_lowmid, H_LEVEL_LOWMID }, { C_level_mid, H_LEVEL_MID }, { C_level_high, H_LEVEL_HIGH },
			{ C_bright, H_BRIGHT }, { C_noisy, H_NOISY }, { C_edge, H_EDGE }, { C_change, H_CHANGE },
			{ C_note, H_NOTE }, { C_note_strength, H_NOTE_STRENGTH }, { C_bass_note, H_BASS_NOTE },
			{ C_pan, H_PAN }, { C_width, H_WIDTH }, { C_pan_low, H_PAN_LOW }, { C_pan_lowmid, H_PAN_LOWMID }, { C_pan_mid, H_PAN_MID }, { C_pan_high, H_PAN_HIGH },
			{ C_density, H_DENSITY }, { C_pump, H_PUMP }, { C_energy, H_ENERGY } };
		for (const auto& f : from) v[f[0]] = at(f[1]);
		for (int c = 0; c < 12; c++) v[C_note_c + c] = at(H_CHROMA + c);
		if (!have) v[C_note] = v[C_bass_note] = -1;
		v[C_silence] = v[C_sound] > 0 ? 0.0f : (float)std::max(x.silence - delay, 0.0);

		// ---- the texture
		float* t = tex.data();
		std::fill(t, t + (size_t)TEX_W * ROW_HIST, 0.0f);
		float* r0 = t + (size_t)TEX_W * ROW_NOW;
		for (int k = 0; k < N_CHANS; k++) r0[k] = v[k];
		r0[M_HIST_AGE] = cT >= 0 ? (float)(T - x.columnTime(cT)) : 0.0f;
		r0[M_HIST_RATE] = (float)(e.analysisRate() / HOP);
		r0[M_DELAY] = (float)delay;
		r0[M_LEAD] = (float)lead;
		r0[M_PERIOD] = (float)P;
		for (int k = 0; k < NB; k++) t[(size_t)TEX_W * ROW_SPECTRUM + k] = at(N_HIST + k);
		// beats, newest first: the ones the clock expects between the last that sounded and Tc, then the ones that sounded
		int nb = 0;
		auto beatRow = [&](double age, int number, int inPhrase)
		{
			t[(size_t)TEX_W * ROW_BEATS + nb] = (float)age;
			t[(size_t)TEX_W * (ROW_BEATS + 1) + nb] = (float)number;
			t[(size_t)TEX_W * (ROW_BEATS + 2) + nb] = (float)inPhrase;
			nb++;
		};
		if (e.hasBeat())
		{
			const Beat& last = e.lastBeat();
			for (long long k = std::min<long long>(ahead, 8); k >= 1; k--)
			{
				const long long q = (last.beat - 1) + k;
				beatRow(Tc - (e.nextBeatTime() + (k - 1) * P), (int)(q % 4) + 1, last.phraseBar ? (int)((last.phraseBar - 1 + q / 4) % 8) + 1 : 0);
			}
			for (size_t j = e.beats.size(); j-- > 0 && nb < MAX_BEATS;)
				if (e.beats[j].time <= Tc) beatRow(Tc - e.beats[j].time, e.beats[j].beat, e.beats[j].phraseBar);
		}
		r0[M_BEATS] = (float)nb;
		int nm = 0;
		for (const Mark& m : marks)
		{
			t[(size_t)TEX_W * ROW_MARKS + nm] = (float)(T - m.time);
			t[(size_t)TEX_W * (ROW_MARKS + 1) + nm] = (float)m.kind;
			t[(size_t)TEX_W * (ROW_MARKS + 2) + nm] = (float)m.size;
			nm++;
		}
		r0[M_MARKS] = (float)nm;
		int ne = 0;
		for (const Shown& s : shown)
		{
			const Hit* h = find(e, s.id);
			if (!h) break;      // older than the engine remembers
			const float row[EVENT_ROWS] = { (float)(T - h->time), (float)h->lane, (float)h->strength, (float)h->size, (float)h->novelty, (float)h->step,
				(float)h->pan, (float)(h->open ? std::max(T - h->time, 0.0) : h->length), (float)h->open, (float)s.number,
				h->inst[0], h->inst[1], h->inst[2], h->inst[3] };
			for (int f = 0; f < EVENT_ROWS; f++) t[(size_t)TEX_W * (ROW_EVENTS + f) + ne] = row[f];
			ne++;
		}
		r0[M_EVENTS] = (float)ne;
		r0[M_EXPECT] = (float)nExp;
		for (int i = 0; i < nExp; i++)
		{
			t[(size_t)TEX_W * ROW_EXPECT + i] = expIn[i];
			for (int k = 0; k < NM_INST; k++) t[(size_t)TEX_W * (ROW_EXPECT + 1) + EXPECT_STEPS * k + i] = expSure[k][i];
		}
		// the history, unrolled: the column of display time at the right edge
		const long long c0 = cT - (TEX_W - 1);      // the column at the left edge; before the first one there is nothing
		const int blank = have ? (int)std::min<long long>(std::max<long long>(-c0, 0), TEX_W) : TEX_W;
		const size_t first = (size_t)pmod(c0 + blank, HIST), run = std::min((size_t)(TEX_W - blank), (size_t)HIST - first);
		for (int row = 0; row < N_HIST + NB; row++)
		{
			float* dst = t + (size_t)TEX_W * ((row < N_HIST ? ROW_HIST : ROW_SPECTROGRAM - N_HIST) + row);
			const float* src = x.hist.data() + (size_t)row * HIST;
			std::fill(dst, dst + blank, 0.0f);
			memcpy(dst + blank, src + first, run * sizeof(float));
			memcpy(dst + blank + run, src, ((size_t)(TEX_W - blank) - run) * sizeof(float));
		}
	}

	long long marksShown() const { return shownMarks; }      // key moments shown so far; the newest of them head ROW_MARKS

	// the hits shown so far, newest first, for a table: the fields of ROW_EVENTS in its order
	int eventCount() const { return (int)tex[(size_t)TEX_W * ROW_NOW + M_EVENTS]; }
	float event(int i, int field) const { return tex[(size_t)TEX_W * (ROW_EVENTS + field) + i]; }

private:
	struct Shown { long long id, number; };
	struct Mark { double time, at, known; int kind; double size; };      // shown from time; it sounded at at and was sure by known

	static const Hit* find(const Engine& e, long long id)
	{
		if (e.events.empty() || id < e.events.front().id || id > e.events.back().id) return nullptr;
		return &e.events[(size_t)(id - e.events.front().id)];
	}

	std::vector<long long> pending;      // hits heard and not shown yet
	std::vector<long long> unnamed;      // hits whose instruments have not been shown yet
	double lastCall[NM_INST];            // per instrument: the time of the hit that last spoke for it
	std::deque<Shown> shown;             // the last MAX_EVENTS shown, newest first
	std::deque<Mark> marks;
	std::deque<long long> judged;        // warnings whose verdict has been shown
	long long seenId = 0, count = 0, momentsShown = 0, dropsShown = 0, beatShown = -1, shownMarks = 0;
	double heard = 0;
};

}  // namespace foresight
