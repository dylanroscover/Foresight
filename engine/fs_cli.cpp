// feeds a raw 32-bit float file through the engine in blocks and writes what it found as json,
// in the shape of demo_live.live_pass, so the python checks can read it.
// usage: fs_cli <in.f32> <rate> <channels> <out.json> [--block n | --ragged | --all] [--tap seconds]... [--tapphrase seconds]... [--noauto] [--trace]
//        [--publish <delay> <lead> <out.f32>] [--bands <out.f32>] [--sensitivity 0..1]
// taps are given in time order. --publish also runs what the operator shows, once per block, and writes its channels
// as rows of floats, with the last texture beside them as <out.f32>.tex. --bands writes the namer's bands, IB floats
// per frame of the low curve; frame f is centred at (f * 128 + 512) / analysis rate
#include "foresight_publish.h"
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

using namespace foresight;

static void arr(FILE* f, const char* name, const std::vector<double>& v, bool last = false)
{
	fprintf(f, "\"%s\":[", name);
	for (size_t i = 0; i < v.size(); i++) fprintf(f, i ? ",%.9g" : "%.9g", v[i]);
	fprintf(f, last ? "]" : "],");
}

int main(int argc, char** argv)
{
	if (argc < 5) { fprintf(stderr, "usage: fs_cli <in.f32> <rate> <channels> <out.json> [--block n | --ragged | --all] [--tap s]... [--tapphrase s]... [--noauto] [--trace]\n"); return 2; }
	const double rate = atof(argv[2]);
	const int ch = atoi(argv[3]);
	int block = 735;
	bool ragged = false, all = false, traceOut = false, autoBar = true;
	double sensitivity = 0.5;
	const char* pubPath = nullptr;
	const char* bandsPath = nullptr;
	Publisher pub;
	std::vector<std::pair<double, bool>> taps;      // seconds, phrase tap
	for (int i = 5; i < argc; i++)
	{
		if (!strcmp(argv[i], "--block") && i + 1 < argc) block = atoi(argv[++i]);
		else if (!strcmp(argv[i], "--ragged")) ragged = true;
		else if (!strcmp(argv[i], "--all")) all = true;
		else if (!strcmp(argv[i], "--tap") && i + 1 < argc) taps.push_back({ atof(argv[++i]), false });
		else if (!strcmp(argv[i], "--tapphrase") && i + 1 < argc) taps.push_back({ atof(argv[++i]), true });
		else if (!strcmp(argv[i], "--noauto")) autoBar = false;
		else if (!strcmp(argv[i], "--sensitivity") && i + 1 < argc) sensitivity = atof(argv[++i]);
		else if (!strcmp(argv[i], "--trace")) traceOut = true;
		else if (!strcmp(argv[i], "--bands") && i + 1 < argc) bandsPath = argv[++i];
		else if (!strcmp(argv[i], "--publish") && i + 3 < argc) { pub.delay = atof(argv[++i]); pub.lead = atof(argv[++i]); pubPath = argv[++i]; }
	}
	FILE* in = fopen(argv[1], "rb");
	if (!in) { fprintf(stderr, "cannot open %s\n", argv[1]); return 1; }
	fseek(in, 0, SEEK_END);
	const long bytes = ftell(in);
	fseek(in, 0, SEEK_SET);
	const long frames = bytes / (long)(sizeof(float) * ch);
	std::vector<float> data((size_t)frames * ch);
	if (fread(data.data(), sizeof(float), data.size(), in) != data.size()) { fprintf(stderr, "short read\n"); return 1; }
	fclose(in);
	std::vector<float> L(frames), R(frames);
	for (long i = 0; i < frames; i++) { L[i] = data[(size_t)i * ch]; R[i] = ch > 1 ? data[(size_t)i * ch + 1] : 0.0f; }

	Engine e(rate);
	if (!e.supported()) { fprintf(stderr, "rate %g is not supported\n", rate); return 1; }
	e.keep = true;
	e.keepBands = bandsPath != nullptr;
	e.autoBar = autoBar;
	e.sensitivity = sensitivity;
	std::vector<std::array<double, 2>> tapLog;      // engine time, bar moves seen just before the tap
	size_t nextTap = 0;
	unsigned seed = 12345;
	std::vector<double> cost;      // milliseconds per block
	FILE* pubOut = pubPath ? fopen(pubPath, "wb") : nullptr;
	if (pubPath && !pubOut) { fprintf(stderr, "cannot write %s\n", pubPath); return 1; }
	// each key moment as the operator first shows it: engine time, its age then, kind, size
	std::vector<std::array<double, 4>> shownLog;
	long long shownSeen = 0;
	long pos = 0;
	while (pos < frames)
	{
		long n = all ? frames : block;
		if (ragged) { seed = seed * 1664525u + 1013904223u; n = 1 + (long)((seed >> 8) % 8820u); }
		// a tap lands on a block edge, as it would on a cook in touchdesigner
		if (nextTap < taps.size()) n = std::min(n, std::max(1L, (long)(taps[nextTap].first * rate) - pos));
		n = std::min(n, frames - pos);
		const auto t0 = std::chrono::steady_clock::now();
		e.push(&L[pos], ch > 1 ? &R[pos] : nullptr, (int)n);
		if (pubOut) pub.update(e, 0.0);
		cost.push_back(std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count());
		if (pubOut) fwrite(pub.chan, sizeof(float), N_CHANS, pubOut);
		for (long long k = pub.marksShown() - shownSeen - 1; pubOut && k >= 0 && k < MAX_MARKS; k--)
			shownLog.push_back({ e.time(), pub.tex[(size_t)TEX_W * ROW_MARKS + k], pub.tex[(size_t)TEX_W * (ROW_MARKS + 1) + k], pub.tex[(size_t)TEX_W * (ROW_MARKS + 2) + k] });
		shownSeen = pub.marksShown();
		pos += n;
		if (nextTap < taps.size() && pos >= (long)(taps[nextTap].first * rate))
		{
			tapLog.push_back({ e.time(), (double)e.barMoves() });
			if (taps[nextTap].second) e.tapPhrase(); else e.tapBar();
			nextTap++;
		}
	}

	if (pubOut)
	{
		fclose(pubOut);
		FILE* tx = fopen((std::string(pubPath) + ".tex").c_str(), "wb");
		if (tx) { fwrite(pub.tex.data(), sizeof(float), pub.tex.size(), tx); fclose(tx); }
	}
	const Trace& t = e.trace;
	if (bandsPath)
	{
		FILE* b = fopen(bandsPath, "wb");
		if (!b) { fprintf(stderr, "cannot write %s\n", bandsPath); return 1; }
		fwrite(t.bands.data(), sizeof(float), t.bands.size(), b);
		fclose(b);
	}
	FILE* f = fopen(argv[4], "w");
	if (!f) { fprintf(stderr, "cannot write %s\n", argv[4]); return 1; }
	const double SR = e.analysisRate();
	fprintf(f, "{\"note\":\"foresight c++ core\",\"frame_rate\":%.9g,\"frame_known0\":%.9g,\"n_frames\":%zu,\"analysis_rate\":%.9g,\"bar_moves\":%d,\"phrase_moves\":%d,",
		SR / HOP, 2048.0 / SR, t.tension.size(), SR, e.barMoves(), e.phraseMoves());
	fprintf(f, "\"beats\":[");
	for (size_t i = 0; i < t.beats.size(); i++)
	{
		const Beat& b = t.beats[i];
		fprintf(f, "%s[%.9g,%.9g,%.9g,%d,%lld,%d,%.6g]", i ? "," : "", b.time, b.decided, 60.0 / b.period, b.beat, b.bar, b.phraseBar, b.contrast);
	}
	fprintf(f, "],\"lanes\":[{\"id\":\"mix_low\",\"label\":\"Mix: low band\"},{\"id\":\"mix_mid\",\"label\":\"Mix: mid band\"},{\"id\":\"mix_high\",\"label\":\"Mix: high band\"}],");
	// in the order they became known; the python side sorts by time where it needs to
	fprintf(f, "\"events\":[");
	for (size_t i = 0; i < t.hits.size(); i++)
	{
		const Hit& h = t.hits[i];
		fprintf(f, "%s[%.9g,%.9g,%d,%.9g,%.9g,0,%lld,%d,%.9g]", i ? "," : "", h.time, h.known, h.lane, h.size, h.strength, h.bar, h.step, h.novelty);
	}
	// beside each event: pan, and its length as known when the file ended (0 and still open if it had not ended)
	fprintf(f, "],\"event_more\":[");
	for (size_t i = 0; i < t.hits.size(); i++) fprintf(f, "%s[%.6g,%.6g,%d]", i ? "," : "", t.hits[i].pan, t.hits[i].length, t.hits[i].open);
	// and the namer's answers: kick, snare, hat, bass, when they were given (0: never, the file ended or began too near), and the hit's sixteenth
	fprintf(f, "],\"event_names\":[");
	for (size_t i = 0; i < t.hits.size(); i++) fprintf(f, "%s[%.6g,%.6g,%.6g,%.6g,%.9g,%lld]", i ? "," : "", t.hits[i].inst[0], t.hits[i].inst[1], t.hits[i].inst[2], t.hits[i].inst[3], t.hits[i].named, t.hits[i].g16);
	fprintf(f, "],\"channels\":[");
	for (int i = 0; i < N_CHANS; i++) fprintf(f, "%s\"%s\"", i ? "," : "", CHAN_NAMES[i]);
	fprintf(f, "],\"taps\":[");
	for (size_t i = 0; i < tapLog.size(); i++) fprintf(f, "%s[%.9g,%g]", i ? "," : "", tapLog[i][0], tapLog[i][1]);
	fprintf(f, "],\"moments\":[],\"surprise\":[],\"arms\":[");
	for (size_t i = 0; i < t.arms.size(); i++)
	{
		const Arm& a = t.arms[i];
		fprintf(f, "%s{\"t0\":%.9g,\"t1\":%.9g,\"landed\":%.9g,\"judged\":%.9g,\"result\":\"%s\"}", i ? "," : "", a.t0, a.t1, a.landed, a.judged, a.result == 1 ? "confirmed" : "cancelled");
	}
	// big moments on a bar start: when known, the size each had when it first counted as big
	fprintf(f, "],\"big_moments\":[");
	for (size_t i = 0; i < t.moments.size(); i++) fprintf(f, "%s[%.9g,%.9g]", i ? "," : "", t.moments[i][0], t.moments[i][1]);
	// the marks the operator shows, warnings' verdicts included: [when it sounded, when it was known, kind, size]
	std::vector<std::array<double, 4>> marks = t.marks;
	for (const Arm& a : t.arms) marks.push_back({ a.t1, a.judged, (double)a.result, a.landed });
	fprintf(f, "],\"marks\":[");
	for (size_t i = 0; i < marks.size(); i++) fprintf(f, "%s[%.9g,%.9g,%g,%.6g]", i ? "," : "", marks[i][0], marks[i][1], marks[i][2], marks[i][3]);
	// with --publish: each mark as first shown, [engine time, its age then, kind, size]
	fprintf(f, "],\"shown\":[");
	for (size_t i = 0; i < shownLog.size(); i++) fprintf(f, "%s[%.9g,%.6g,%g,%.6g]", i ? "," : "", shownLog[i][0], shownLog[i][1], shownLog[i][2], shownLog[i][3]);
	fprintf(f, "],");
	if (traceOut)
	{
		fprintf(f, "\"trace\":{");
		arr(f, "d_low", t.dLow); arr(f, "d_mid", t.dMid); arr(f, "d_high", t.dHigh);
		fprintf(f, "\"slow\":[");
		for (size_t i = 0; i < t.slow.size(); i++)
		{
			fprintf(f, i ? ",[" : "[");
			for (int c = 0; c < 18; c++) fprintf(f, c ? ",%.9g" : "%.9g", t.slow[i][c]);
			fprintf(f, "]");
		}
		fprintf(f, "],\"tempo\":[");
		for (size_t i = 0; i < t.tempo.size(); i++) fprintf(f, "%s[%.9g,%.9g,%.9g]", i ? "," : "", t.tempo[i][0], t.tempo[i][1], t.tempo[i][2]);
		fprintf(f, "]},");
	}
	fprintf(f, "\"frames\":{");
	arr(f, "tension", t.tension, true);
	fprintf(f, "}}\n");
	fclose(f);
	printf("%ld samples at %g hz, %zu beats, %zu hits, %.2f bpm at the end, %d bar moves, %d phrase moves, %zu warnings, %zu big moments\n",
		frames, rate, t.beats.size(), t.hits.size(), e.bpm(), e.barMoves(), e.phraseMoves(), t.arms.size(), t.moments.size());
	if (!cost.empty())
	{
		double sum = 0;
		for (double c : cost) sum += c;
		std::sort(cost.begin(), cost.end());
		printf("cost per block: mean %.3f ms, median %.3f, 99th percentile %.3f, worst %.3f; %.2f %% of real time\n",
			sum / cost.size(), cost[cost.size() / 2], cost[(size_t)(cost.size() * 0.99)], cost.back(), 100.0 * sum / 1000.0 / (frames / rate));
	}
	return 0;
}
