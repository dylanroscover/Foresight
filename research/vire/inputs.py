"""Create the Palette training arrays from existing, authorized feature exports.

Each main example has five synchronized views in order
dry kit, main mix, alternate mix, kit removed, quiet.
Each broad example has one view. All label times are absolute sample offsets
in the view at 44100 Hz. Apply the dataset's documented offsets before packing.
"""
from pathlib import Path
import argparse
import numpy as np
import torch
from visual import encode
from verse_scorelab_listener import Listener


def targets(samples, times, rounded_gap=False):
    y = np.sort(np.asarray(samples, dtype=np.float64))
    assert np.isfinite(y).all()
    lo = np.searchsorted(y, times-2205-.0000441)
    hi = np.searchsorted(y, times+2205+.0000441, side="right")
    j = np.searchsorted(y, times)
    gap = np.minimum(np.r_[y,np.inf][j]-times, times-np.r_[-np.inf,y][j])
    if rounded_gap:
        gap = np.rint(gap.clip(0,32767))
    return np.stack([(hi-lo).clip(0,3),
                     np.rint(np.clip(1.28-.54*gap/441.,0,1)*255),
                     np.rint(np.clip(1.45-gap/1860.,0,1)*255)],-1).astype('u1')


def dump(path, **values):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('xb') as out:
        np.savez(out, **values)


@torch.inference_mode()
def pack(source, destination):
    # Each archive has uint8 features [views, frames, 256] and four y vectors.
    # Input features are unmodified rows from verse_scorelab_listener._features.
    # Score on other performers and compositions. Never use scoring inputs here.
    reader = Listener()
    main, broad, first, second, same, lengths = [], [], [], [], [], []
    for prefix,total in [('main',132), ('broad',555)]:
        primary = prefix=='main'
        for i in range(total):
            with np.load(source/prefix/f'{i}.npz',allow_pickle=False) as z:
                x = z['x']
                n = x.shape[1]
                assert x.dtype==np.uint8 and x.shape==(5 if primary else 1,n,256)
                assert n==2475 if primary else n>=1000
                ticks = z['stamp'] if 'stamp' in z else np.arange(1,n+1)*882
                assert ticks.shape==(n,) and (np.diff(ticks)>0).all()
                labels = np.zeros((n,4,3),'u1')
                for lane in range(3 if primary or i<468 else 4):
                    labels[:,lane] = targets(z[f'y{lane}'],ticks,not primary)
            rows=[]
            for frame in x:
                h = reader.observe_features(frame).numpy()[:,4:7]
                rows.append(encode(frame[:,:192],h,[n]))
                if not primary and i<468:
                    same.append(np.rint(h.astype('f2').astype('f')*128).astype('u1')+64)
            if primary:
                main.append(np.stack(rows))
                first.append(labels)
            else:
                broad.append(rows[0])
                second.append(labels)
                lengths.append(n)
    assert sum(lengths)==1643828
    sizes = np.array(lengths,'i8')
    dump(destination/'recovery/main.npz',x=np.stack(main))
    dump(destination/'recovery/broad.npz',x=np.concatenate(broad),n=sizes)
    dump(destination/'ordinal/target.npz',first=np.stack(first),second=np.concatenate(second),n=sizes)
    dump(destination/'stitch/same.npz',h=np.concatenate(same))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source',type=Path)
    parser.add_argument('destination',type=Path)
    args = parser.parse_args()
    pack(args.source,args.destination)
