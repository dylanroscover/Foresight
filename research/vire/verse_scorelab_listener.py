"""Audio-only replay of the frozen KeyDrums and ChapterMix listeners.

Rows are issue ticks, columns are 100/500/1000/2000/4000 ms, and lanes are
kick, snare, hat, bass. Times are seconds. Keep calls beyond the recording.
"""
from pathlib import Path

import numpy as np


NAMES = ("KeyDrums", "Chapter + bass check")
import os
_ROOT = Path(os.environ.get("VIRE_DATA", "overnight"))
_RATE = 44100
_HOP = 882
_BLOCK = 735
_LEADS = np.array([100, 500, 1000, 2000, 4000]) * .001


def _spans(mono):
    """verse_absent_test.timing, scanning bounded chunks during long rests."""
    from vme_data import spectrum

    start = 0
    while start + _HOP <= len(mono):
        n = (len(mono) - start) // _HOP
        quiet = np.empty(n, dtype=np.int64)
        last = 0
        for i in range(0, n, 500):
            # The 2048-sample silence detector needs two preceding hops.
            left = max(0, i - 2)
            end = min(n, i + 500)
            audio = mono[start + left * _HOP:start + end * _HOP]
            active = spectrum(audio, _RATE)[i-left:].any(axis=1)
            t = np.arange(i + 1, end + 1)
            seen = np.maximum.accumulate(np.where(active, t, last))
            quiet[i:end] = t - seen
            last = seen[-1]
            resets = np.flatnonzero(quiet[i:end] == 100)
            if resets.size:
                n = i + int(resets[0]) + 1
                break
        stamp = start + np.arange(1, n + 1) * _HOP
        blocks = (stamp + _BLOCK - 1) // _BLOCK * _BLOCK
        yield mono[start:stamp[-1]], quiet[:n], stamp, blocks
        # A reset discards the unconsumed remainder of that physical block.
        start = blocks[-1]


def _features(audio):
    """reed_build.features without the catalog or training imports."""
    from coda_audio import CodaAudio
    from iso_band import edges
    from reed_audio import ReedAudio

    low, short = ReedAudio(_RATE), CodaAudio(_RATE)

    def frames(size):
        padded = np.pad(audio, (size - _HOP, 0))
        return np.lib.stride_tricks.sliding_window_view(padded, size)[::_HOP]

    full, bass = frames(2048), frames(len(low.win))
    window = np.hanning(2048).astype("f")
    bins = edges(_RATE)
    parts = []
    for i in range(0, len(full), 500):
        f = full[i:i+500]
        mag = abs(np.fft.rfft(f * window))
        band = np.sqrt(np.add.reduceat(mag * mag, bins, axis=1))
        z = np.clip(26 * np.log1p(10 * band), 0, 255).round().astype("u1")
        parts.append(np.column_stack((z, short.detail(f[:, -_HOP:]), low.low(bass[i:i+500]))))
    return np.concatenate(parts)


def _emit(p, quiet):
    # The center at r is only confirmed at r+1 (reprise_direct.emit).
    fire = np.zeros(p.shape, dtype=bool)
    c = p[:, 2:-1]
    fire[:, 3:] = ((c >= .56) & (c >= p[:, :-3]) & (c > p[:, 1:-2])
                   & (c >= p[:, 3:]) & (quiet[None, 3:, None, None] < 3))
    return fire


class Listener:
    """Load once, then predict independent pieces sequentially on one CPU thread."""

    def __init__(self):
        import runpy
        import torch
        from threadpoolctl import threadpool_limits
        from verse_flank_net import Source, record
        from verse_hatshift_net import Shift
        from verse_sway_net import Sway
        from verse_staff_net import Dance, frozen

        torch.set_num_threads(1)
        if torch.get_num_interop_threads() != 1:
            torch.set_num_interop_threads(1)
        self._torch = torch
        self._limit = threadpool_limits
        # This standalone live fragment expects NumPy in its enclosing namespace.
        ring = Path(__file__).with_name("verse_chaptermix_ring.py")
        self._rest = runpy.run_path(str(ring), init_globals={"np": np})["RestMeter"]

        def path(name, index=1):
            return _ROOT / "verse" / name / "guided" / f"net{index}.npz"

        def weights(name, index=1):
            with np.load(path(name, index), allow_pickle=False) as f:
                return dict(f)

        def load(net, state, prefix=""):
            net.load_state_dict({k: torch.from_numpy(state[prefix + k]) for k in net.state_dict()})
            return net.requires_grad_(False).eval()

        # Payoff carries the exact Union clock, Polish readout and Staff weights
        # together. Use just the selected fit, without running any panel setup.
        with torch.random.fork_rng(devices=[]), torch.device("cpu"), self._limit(limits=1):
            payoff = weights("payoff")
            detector = weights("restrike")
            detector.update({"revise." + k[7:]: v for k, v in payoff.items() if k.startswith("polish.")})
            self._source = load(Source(), detector)
            self._shift = load(Shift(1), weights("hatshift"))
            self._clock = record(load(Dance(2), payoff))
            self._sequence, self._tempo = frozen(path("payoff"))
            self._staff = load(Sway(1), payoff, "staff.")
            self._key = weights("keyecho", 2)
            self._chapter = weights("chapter")
            if (payoff["payoff"].item(), self._key["keyecho"].item(),
                    self._chapter["chapter"].item()) != (1, 2, 1):
                raise ValueError("Unexpected frozen forecast checkpoints")

    def _observe(self, audio):
        return self.observe_features(_features(audio))

    def observe_features(self, features):
        torch = self._torch
        x = torch.from_numpy(features)[None]
        # Fixed shapes keep the same numerical path when a prefix is extended.
        # 192 past hops cover the detector convolutions, smoothing and HatShift.
        parts = []
        for start in range(0, x.size(1), 512):
            context = min(start, 192)
            # Preserve the four-hop revisions across chunk boundaries. Only
            # history() and the mature slice below can consume these channels.
            h = x[:, start-context:start+516]
            size = min(context + 512, h.size(1))
            h = torch.nn.functional.pad(h, (0, 0, 0, context + 516 - h.size(1)))
            q = self._shift.adjust(self._source(h), h)
            # Revised drums at r are used only from refresh r+4 onwards.
            parts.append(q[0, context:size])
        return torch.cat(parts)

    def _forecast(self, q):
        """One Payoff refresh produces eight estimates from 960 completed hops."""
        from verse_flank_net import history
        from verse_sequence_net import base_scores

        torch = self._torch
        windows = torch.nn.functional.pad(q.T, (959, 0)).unfold(1, 960, 8).permute(1, 2, 0)
        groups = []
        for batch in windows.split(22):
            # Batch entries are independent. Pad only the batch axis so the
            # final refresh uses the same kernels as in a longer replay.
            count = len(batch)
            if count < 22:
                batch = torch.nn.functional.pad(batch, (0, 0, 0, 0, 0, 22 - count))
            x = history(batch)
            prior = base_scores(self._clock, x)
            context = self._clock.summary[0]
            seq = self._sequence(x, context, prior)[0]
            logits = self._staff(x, self._clock.parts[0], context, prior, seq, self._tempo)
            groups.append(logits.permute(0, 3, 2, 1).sigmoid()[:count])
        return torch.cat(groups).numpy()

    def _listen(self, audio, quiet):
        from verse_keyecho_ring import KeyEchoHistory
        from verse_chapter_ring import ChapterHistory

        n = len(quiet)
        if (quiet > 0).all():
            return np.zeros((2, n, 5, 4), dtype=bool)
        q = self._observe(audio)
        key = KeyEchoHistory(self._key)
        chapter = ChapterHistory(self._chapter)
        meter = self._rest(_RATE)
        heard = np.pad(q[:, [4, 5, 6, 3]].numpy(), ((11, 0), (0, 0)))
        p = np.empty((2, n, 5, 4), dtype=np.float32)
        for i, raw in enumerate(self._forecast(q)):
            j = i * 8
            mature = heard[j:j+8]  # reset-local j-11 through j-4, inclusive
            base = raw.copy()
            base[:, :, :3] = key.apply(raw, mature)[:, :, :3]
            revised = chapter.apply(base, mature)
            p[0, j:j+8] = base[:n-j]
            p[1, j:j+8] = revised[:n-j]
        fire = _emit(p, quiet)
        for i, hop in enumerate(audio.reshape(n, _HOP)):
            if meter.update(hop, heard[11+i, 3]):
                fire[1, i, :, 3] = False
        return fire

    def predict(self, mono):
        """Return float64 due[t,5], available[t] and bool masks[2,t,5,4]."""
        if not isinstance(mono, np.ndarray) or mono.dtype != np.float32 or mono.ndim != 1:
            raise TypeError("Expected a one-dimensional float32 NumPy array at 44100 Hz")
        if len(mono) % 4410 or not 5 * _RATE <= len(mono) <= 125 * _RATE:
            raise ValueError("Expected 5 to 125 seconds in multiples of 4410 samples")
        times, delivery, masks = [], [], []
        with self._torch.inference_mode(), self._limit(limits=1):
            for audio, quiet, stamp, blocks in _spans(mono):
                times.append(stamp[:, None] / _RATE + .100 + _LEADS)
                delivery.append((blocks + _BLOCK) / _RATE)
                masks.append(self._listen(audio, quiet))
        return np.concatenate(times), np.concatenate(delivery), np.concatenate(masks, axis=1)
