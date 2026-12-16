// naming hits by instrument (kick, snare, hat, bass): the spectrum the namer reads.
// new code beside the port: nothing in here may change what foresight_core.h decides.
// included by foresight_core.h, which feeds it once per hit-curve frame (5.8 ms).
#pragma once

namespace foresight {

static const int IB = 40;                  // the namer's bands: 12 of 21.5 hz from 30 hz, then 28 evenly in pitch up to 10 khz
static const int IB_LINEAR = 12;
static const double IB_LOW = 30.0, IB_STEP = 21.5, IB_TOP = 10000.0;

// pools the 1024 window's magnitudes into bands set in hz, so 22,050 and 24,000 hz give the same picture.
// a bin counts toward a band by the share of its width that lies in the band
struct InstBands
{
	int first[IB], count[IB];
	std::vector<float> share;      // band after band, one value per bin it touches
	explicit InstBands(double SR)
	{
		const double df = SR / 1024.0, split = IB_LOW + IB_STEP * IB_LINEAR;
		double edge[IB + 1];
		for (int k = 0; k <= IB; k++)
			edge[k] = k <= IB_LINEAR ? IB_LOW + IB_STEP * k : split * pow(IB_TOP / split, (double)(k - IB_LINEAR) / (IB - IB_LINEAR));
		for (int k = 0; k < IB; k++)
		{
			first[k] = std::max(0, (int)floor(edge[k] / df + 0.5));
			const int last = std::min(512, (int)floor(edge[k + 1] / df + 0.5));
			count[k] = last - first[k] + 1;
			for (int b = first[k]; b <= last; b++)
				share.push_back((float)(std::max(0.0, std::min(edge[k + 1], (b + 0.5) * df) - std::max(edge[k], (b - 0.5) * df)) / df));
		}
	}
	void pool(const float* m, float* out) const
	{
		const float* s = share.data();
		for (int k = 0; k < IB; k++)
		{
			float a = 0;
			for (int j = 0; j < count[k]; j++) a += *s++ * m[first[k] + j];
			out[k] = a;
		}
	}
};

#include "fs_namer.inc"

static const int NM_INST = 4;                              // kick, snare, hat, bass
static const int NM_T = NM_PRE + 1 + NM_AHEAD;             // frames in a patch
static const int NM_F1 = IB / 2, NM_T2 = (NM_T + 1) / 2, NM_F2 = IB / 4;

// names a hit: what started at frame f, from the bands of frames f - NM_PRE to f + NM_AHEAD. out: 0 to 1 for each
// instrument. a small net (sndviz-lab/scripts/inst_train.py, shape 'small') reads two views of the patch: its level
// against its own loudest value, and how far each value stands over its band's level before the hit (the middle
// one of the first NM_BEFORE frames). a 3 x 3 convolution stepping 2 in pitch, one stepping 2 both ways, two full layers
template <class Bands> inline void nameHit(const Bands& bands, long long f, float out[NM_INST])
{
	static thread_local float x[2][NM_T + 2][IB + 2], a[NM_C1][NM_T + 2][NM_F1 + 2], b[NM_C2 * NM_T2 * NM_F2], h[NM_H];
	float top = -1e30f;
	for (int t = 0; t < NM_T; t++)
	{
		const auto& row = bands.at(f - NM_PRE + t);
		for (int k = 0; k < IB; k++) { x[0][t + 1][k + 1] = logf(row[k] + 1e-6f); top = std::max(top, x[0][t + 1][k + 1]); }
	}
	// the edges are padded with zeros, as the training pads them
	for (int t = 0; t < NM_T + 2; t++)
		for (int k = 0; k < IB + 2; k++)
			x[0][t][k] = t >= 1 && t <= NM_T && k >= 1 && k <= IB ? std::max((x[0][t][k] - top) / NM_RANGE + 1.0f, 0.0f) : 0.0f;
	for (int k = 0; k < IB + 2; k++)
	{
		float first[NM_BEFORE];
		for (int t = 0; t < NM_BEFORE; t++) first[t] = x[0][t + 1][k];
		std::sort(first, first + NM_BEFORE);
		const float before = first[(NM_BEFORE - 1) / 2];      // of an even count, the lower middle one
		for (int t = 0; t < NM_T + 2; t++)
			x[1][t][k] = t >= 1 && t <= NM_T && k >= 1 && k <= IB ? std::min(std::max((x[0][t][k] - before) * (NM_RANGE / NM_RISE), 0.0f), 1.0f) : 0.0f;
	}
	for (int c = 0; c < NM_C1; c++)
		for (int t = 0; t < NM_T + 2; t++)
			for (int j = 0; j < NM_F1 + 2; j++)
			{
				if (t == 0 || t > NM_T || j == 0 || j > NM_F1) { a[c][t][j] = 0; continue; }
				float s = NM_B1[c];
				for (int i = 0; i < 2; i++)
				{
					const float* w = NM_W1 + (c * 2 + i) * 9;
					for (int dt = 0; dt < 3; dt++)
						for (int df = 0; df < 3; df++) s += w[dt * 3 + df] * x[i][t - 1 + dt][2 * (j - 1) + df];
				}
				a[c][t][j] = std::max(s, 0.0f);
			}
	for (int c = 0; c < NM_C2; c++)
		for (int t = 0; t < NM_T2; t++)
			for (int j = 0; j < NM_F2; j++)
			{
				float s = NM_B2[c];
				for (int i = 0; i < NM_C1; i++)
				{
					const float* w = NM_W2 + (c * NM_C1 + i) * 9;
					for (int dt = 0; dt < 3; dt++)
						for (int df = 0; df < 3; df++) s += w[dt * 3 + df] * a[i][2 * t + dt][2 * j + df];
				}
				b[(c * NM_T2 + t) * NM_F2 + j] = std::max(s, 0.0f);
			}
	const int n = NM_C2 * NM_T2 * NM_F2;
	for (int k = 0; k < NM_H; k++)
	{
		float s = NM_B3[k];
		const float* w = NM_W3 + k * n;
		for (int i = 0; i < n; i++) s += w[i] * b[i];
		h[k] = std::max(s, 0.0f);
	}
	for (int k = 0; k < NM_INST; k++)
	{
		float s = NM_B4[k];
		for (int i = 0; i < NM_H; i++) s += NM_W4[k * NM_H + i] * h[i];
		out[k] = 1.0f / (1.0f + expf(-s));
	}
}

}   // namespace foresight
