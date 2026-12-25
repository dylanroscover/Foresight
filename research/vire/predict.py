"""Reference replay from 44.1 kHz mono. Real-time transport is measured separately."""
from pathlib import Path
import numpy as np
import torch
from verse_scorelab_listener import _spans, _features, _ROOT
from verse_chime_prismrecoversparse import build
import verse_chime_prismrecovercompiled as clock
from scoring import readout, trace
from visual import (
    Quad, Split, early_detector, encode, paired, candidates, altered, revise, span
)


def load(net, path):
    with np.load(path, allow_pickle=False) as archive:
        net.load_state_dict({k: torch.from_numpy(archive[k]) for k in archive.files})
    return net.eval()


class Predictor:
    def __init__(self, palette=None):
        folder = _ROOT / 'verse' / 'chime'
        if palette is None:
            palette = folder / 'prismrebuild' / 'palette'
        clock.start()
        self.reader = clock.listener
        self.engine = clock.Engine()
        self.engine.fast = build(self.engine)
        self.early = load(Quad(), folder / 'willow' / 'guided' / 'net1.npz')
        self.models = [load(Split(2), Path(palette) / arm / 'net2.npz')
                       for arm in ('control', 'guided')]

    @torch.inference_mode()
    def features(self, mono):
        """Iterate contiguous spans. The TD sender applies the delays to these rows."""
        if mono.ndim != 1 or mono.dtype != np.float32:
            raise ValueError('Expected float32 mono')
        for raw, quiet, ticks, _ in _spans(mono):
            q = self.reader._observe(raw).numpy()
            h = q[:, [4, 5, 6, 3]]
            base = _features(raw)[:, :192]
            bands = base[:, :128].reshape(len(q), 32, 4).max(-1)
            d = early_detector(bands, h, [self.early])[1] if len(q) > 16 else h.copy()
            if len(q) >= 49:
                d[43:-5] = np.maximum(d[43:-5], np.rint(h[43:-5]*127).clip(0,127)*(.8/127.))
            meter = self.reader._rest(44100)
            mute = np.array([meter.update(u, h[i,3]) for i,u in enumerate(raw.reshape(-1,882))])
            yield ticks, dict(q=q[:,:4], heard=h, det=d, band=bands, quiet=quiet,
                              muted=mute, fine=encode(base,h,np.array([len(q)])))

    @torch.inference_mode()
    def forecast(self, q, heard, det, band, quiet, muted, fine):
        """Return Adjusted B and Palette schedules. Every eight rows form one refresh."""
        n = len(q)
        delayed = np.zeros((n,12),np.float32)
        delayed[:,:4] = q
        delayed[4:,4:8] = heard[:-4]
        delayed[17:,8:] = det[:-17]
        buf = np.pad(delayed, ((7,0),(0,0)))
        self.engine.reset()
        p = np.concatenate([self.engine.step(buf[t:t+8]) for t in range(0,n,8)])[:n]
        revised = det
        if n >= span:
            image = torch.from_numpy(np.ascontiguousarray(fine[None]))
            levels = torch.stack([m(image)[0][0].sigmoid() for m in self.models]).mean(0)
            raw = np.zeros((1,n,4),np.float32)
            raw[0,span-1:] = levels.numpy()
            revised = altered(raw,det,arm=0)
        bank = paired(torch.from_numpy(band))[1] if n>64 else None
        ok = np.broadcast_to(quiet[:,None,None]<3,p.shape).copy()
        ok[muted.astype(bool),:,3] = False
        def calls(obs):
            score = candidates(p,obs,bank)[1] if bank is not None else p
            return revise(ok,score,obs)
        return np.stack([calls(det),calls(revised)])

    def replay(self, mono):
        times, calls = [], []
        lock = 0
        for ticks, fields in self.features(mono):
            times.append(ticks)
            calls.append(self.forecast(**fields))
            if not lock:
                found = trace(fields['heard'][:,:3],[len(ticks)])
                if found:
                    lock = int(readout(ticks[found['tick']],len(mono)))
        if not times:
            return np.empty(0,dtype='i8'), np.zeros((2,0,5,4),bool), 0
        return np.concatenate(times), np.concatenate(calls,axis=1), lock
