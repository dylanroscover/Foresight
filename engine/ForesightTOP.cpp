// foresight as a touchdesigner operator: listens to the audio chop named in its Audio parameter and publishes
// what it hears three ways: info chop channels, one texture of floats, and the last hits as an info dat table.
// the listening is all in foresight_core.h and what gets shown in foresight_publish.h; this file only feeds
// the audio in once and hands the result over, per cook.
// every channel and parameter name is a placeholder (engine/notes.md).

#include "TOP_CPlusPlusBase.h"
#include "foresight_publish.h"
#include <chrono>
#include <cstdio>
#include <cstring>
#include <memory>

using namespace TD;
using foresight::N_CHANS;

// the table's columns, and the row of the texture's event block each one comes from
static const int EVENT_N = foresight::EVENT_ROWS;
static const char* EVENT_COLS[EVENT_N] = { "number", "age", "lane", "strength", "size", "novelty", "step", "pan", "length", "open", "kick", "snare", "hat", "bass" };
static const int EVENT_FIELD[EVENT_N] = { 9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13 };

class ForesightTOP : public TOP_CPlusPlusBase
{
public:
	ForesightTOP(const OP_NodeInfo*, TOP_Context* c) : ctx(c) {}

	void getGeneralInfo(TOP_GeneralInfo* g, const OP_Inputs*, void*) override
	{
		// must hear audio even when nobody is looking at the texture
		g->cookEveryFrame = true;
	}

	void execute(TOP_Output* out, const OP_Inputs* in, void*) override
	{
		warning = nullptr;
		// time since this operator last cooked. a stall shows here; a paused player does not, because the
		// operator keeps cooking while no new audio arrives
		const auto wall = std::chrono::steady_clock::now();
		const double sinceCook = cooked ? std::chrono::duration<double>(wall - lastWall).count() : 0.0;
		lastWall = wall;
		cooked = true;
		const OP_CHOPInput* c = in->getParCHOP("Audio");
		if (!c || c->numChannels < 1)
			warning = "Set Audio to the CHOP that carries the sound.";
		// the same slice is handed over again when the source did not cook, so each one is taken once.
		// startIndex is no use as a counter: it restarts when the timeline loops
		else if (in->getParInt("Active") && c->numSamples > 0 && (!started || c->totalCooks != srcCooks))
		{
			if (!engine || c->sampleRate != rate)
			{
				rate = c->sampleRate;
				engine.reset(new foresight::Engine(rate));
				pub.reset();
				lost = 0;
				started = false;
			}
			if (!engine->supported())
				warning = "Audio must be at 44,100 or 48,000 Hz.";
			else
			{
				// touchdesigner hands over at most 0.2 s per cook; what a longer stall swallowed is counted, not hidden
				const double got = c->numSamples / rate;
				if (started && sinceCook - got > 0.05) lost += sinceCook - got;
				started = true;
				srcCooks = c->totalCooks;

				engine->autoBar = in->getParInt("Autobar") != 0;
				engine->armTension = in->getParDouble("Armtension");
				engine->armBeats = in->getParDouble("Armbeats");
				engine->armSure = in->getParDouble("Armsure");
				engine->sensitivity = in->getParDouble("Sensitivity");
				engine->clearNew();
				const auto t0 = std::chrono::steady_clock::now();
				engine->push(c->getChannelData(0), c->numChannels > 1 ? c->getChannelData(1) : nullptr, c->numSamples);
				ease(cost[0], t0);
			}
		}
		const auto t1 = std::chrono::steady_clock::now();
		if (engine && engine->supported())
		{
			pub.delay = in->getParDouble("Delay") / 1000.0;
			pub.lead = in->getParDouble("Lead") / 1000.0;
			pub.update(*engine, lost);
		}
		// its own cost, as of the cook before
		for (int k = 0; k < 3; k++) pub.tex[foresight::M_COST_LISTEN + k] = (float)cost[k];
		ease(cost[1], t1);
		const auto t2 = std::chrono::steady_clock::now();

		TOP_UploadInfo info;
		info.textureDesc.width = foresight::TEX_W;
		info.textureDesc.height = foresight::TEX_H;
		info.textureDesc.texDim = OP_TexDim::e2D;
		info.textureDesc.pixelFormat = OP_PixelFormat::Mono32Float;
		const size_t bytes = pub.tex.size() * sizeof(float);
		OP_SmartRef<TOP_Buffer> buf = ctx->createOutputBuffer(bytes, TOP_BufferFlags::None, nullptr);
		memcpy(buf->data, pub.tex.data(), bytes);
		out->uploadBuffer(&buf, info, nullptr);
		ease(cost[2], t2);
	}

	int32_t getNumInfoCHOPChans(void*) override { return N_CHANS; }

	void getInfoCHOPChan(int32_t i, OP_InfoCHOPChan* ch, void*) override
	{
		ch->name->setString(foresight::CHAN_NAMES[i]);
		ch->value = pub.chan[i];
	}

	// the last hits shown, newest first, one row each under a row of names
	bool getInfoDATSize(OP_InfoDATSize* size, void*) override
	{
		size->rows = 1 + pub.eventCount();
		size->cols = EVENT_N;
		size->byColumn = false;
		return true;
	}

	void getInfoDATEntries(int32_t index, int32_t nEntries, OP_InfoDATEntries* entries, void*) override
	{
		char text[32];
		for (int32_t k = 0; k < nEntries && k < EVENT_N; k++)
		{
			if (index == 0) { entries->values[k]->setString(EVENT_COLS[k]); continue; }
			snprintf(text, sizeof(text), "%.6g", pub.event(index - 1, EVENT_FIELD[k]));
			entries->values[k]->setString(text);
		}
	}

	void getWarningString(OP_String* w, void*) override
	{
		if (warning) w->setString(warning);
	}

	void setupParameters(OP_ParameterManager* m, void*) override
	{
		OP_StringParameter audio;
		audio.name = "Audio";
		audio.label = "Audio";
		audio.page = "Listen";
		audio.help = "The CHOP that carries the sound to listen to, at 44,100 or 48,000 Hz. One channel is heard as mono, the first two as left and right.";
		m->appendCHOP(audio);
		toggle(m, "Active", "Active", "Listen", "Listen and publish. Off holds the last values and stops the cost.");
		pulse(m, "Reset", "Reset", "Listen", "Forget everything heard so far: tempo, bar start, patterns and loudness. Use at the start of a new set.");

		toggle(m, "Autobar", "Find Bar and Phrase", "Clock", "Let the listener decide which beat starts the bar and which bar starts the phrase, and change its mind. Off: only the taps move them.");
		pulse(m, "Tapbar", "Tap Beat One", "Clock", "Press on the first beat of a bar. The nearest beat becomes beat one, and bar_moves starts counting again from 0.");
		pulse(m, "Tapphrase", "Tap Phrase Start", "Clock", "Press where a phrase starts, for example where the drop lands. The nearest beat becomes beat one of the first bar of an eight-bar phrase, and phrase_moves starts counting again from 0.");
		number(m, "Lead", "Clock Lead", "Clock", 0.0, 0.0, 200.0, "Milliseconds to show the clock early: beat, bar and phrase, and the time to the next of each. A beat that is due can be shown before it sounds; hits and levels cannot.");
		number(m, "Delay", "Delay", "Clock", 0.0, 0.0, 500.0, "Milliseconds to hold everything back, so a picture lines up with speakers that play later than the listener hears. From about 70 on, a hit shows exactly at its own time.");

		number(m, "Armtension", "Warn Above Tension", "Moments", foresight::ARM_TENSION, 0.0, 1.0, "Tension above which a coming phrase start gets a warning.");
		number(m, "Armbeats", "Warn Within Beats", "Moments", foresight::ARM_BEATS, 1.0, 16.0, "How many beats before a phrase start a warning may begin.");
		number(m, "Armsure", "Warn When Sure", "Moments", 0.3, 0.0, 1.0, "No warning while the clock's confidence is under this. 0 warns even on music with no beat.");
		number(m, "Sensitivity", "Big Moment Sensitivity", "Moments", 0.5, 0.0, 1.0, "How readily a jump in energy, or the music slamming back after a short break, counts as a big moment, and how readily a drop with no beat gets through. 0.5 is the tuned middle; each 0.5 down asks for twice as much, each 0.5 up for half.");
	}

	void pulsePressed(const char* name, void*) override
	{
		if (!engine) return;
		if (!strcmp(name, "Tapbar")) engine->tapBar();
		else if (!strcmp(name, "Tapphrase")) engine->tapPhrase();
		else if (!strcmp(name, "Reset"))
		{
			engine->reset();
			pub.reset();
			lost = 0;
			started = false;
		}
	}

private:
	static void toggle(OP_ParameterManager* m, const char* name, const char* label, const char* page, const char* help)
	{
		OP_NumericParameter p;
		p.name = name; p.label = label; p.page = page; p.help = help;
		p.defaultValues[0] = 1.0;
		m->appendToggle(p);
	}

	static void pulse(OP_ParameterManager* m, const char* name, const char* label, const char* page, const char* help)
	{
		OP_NumericParameter p;
		p.name = name; p.label = label; p.page = page; p.help = help;
		m->appendPulse(p);
	}

	static void number(OP_ParameterManager* m, const char* name, const char* label, const char* page, double def, double lo, double hi, const char* help)
	{
		OP_NumericParameter p;
		p.name = name; p.label = label; p.page = page; p.help = help;
		p.defaultValues[0] = def;
		p.minValues[0] = p.minSliders[0] = lo;
		p.maxValues[0] = p.maxSliders[0] = hi;
		p.clampMins[0] = p.clampMaxes[0] = true;
		m->appendFloat(p);
	}

	// milliseconds since 'from', eased over about thirty cooks
	static void ease(double& v, std::chrono::steady_clock::time_point from)
	{
		v += 0.03 * (std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - from).count() - v);
	}

	TOP_Context* ctx;
	double cost[3] = { 0, 0, 0 };      // listening, working out what to show, handing the texture over
	std::unique_ptr<foresight::Engine> engine;
	foresight::Publisher pub;
	double rate = 0, lost = 0;
	int64_t srcCooks = 0;
	bool started = false, cooked = false;
	std::chrono::steady_clock::time_point lastWall;
	const char* warning = nullptr;
};

extern "C"
{

DLLEXPORT void FillTOPPluginInfo(TOP_PluginInfo* info)
{
	if (!info->setAPIVersion(TOPCPlusPlusAPIVersion))
		return;
	info->executeMode = TOP_ExecuteMode::CPUMem;
	info->customOPInfo.opType->setString("Foresight");
	info->customOPInfo.opLabel->setString("Foresight");
	info->customOPInfo.opIcon->setString("FSG");
	info->customOPInfo.authorName->setString("Foresight");
	info->customOPInfo.authorEmail->setString("");
	info->customOPInfo.minInputs = 0;
	info->customOPInfo.maxInputs = 0;
}

DLLEXPORT TOP_CPlusPlusBase* CreateTOPInstance(const OP_NodeInfo* info, TOP_Context* context)
{
	return new ForesightTOP(info, context);
}

DLLEXPORT void DestroyTOPInstance(TOP_CPlusPlusBase* instance, TOP_Context*)
{
	delete (ForesightTOP*)instance;
}

};
