"""Verify source on CPU without recordings. Optional local replay with restored weights."""
import argparse
import importlib
from pathlib import Path
import numpy as np
import torch
from inputs import targets
from predict import Predictor
import scoring
from verse_chime_prismpalettenet import test, Split
from verse_chime_prismpalettegl import shaders, pack
from verse_chime_prismpalettering import Canvas


def smoke():
    for script in sorted(Path(__file__).parent.glob('train_*.py')):
        importlib.import_module(script.stem)
    scoring.test()
    test()
    assert len(shaders()['mesh'])==8
    ticks = np.arange(1,80)*882
    assert not targets([],ticks).any()
    assert targets([ticks[1]],ticks)[1,1]==255
    np.testing.assert_equal(scoring.recount(ticks,np.zeros(len(ticks),bool),np.array([.6]),72000,0,0),[0,0,1])
    with torch.inference_mode():
        models = [Split(2).eval(), Split(2).eval()]
        blob = [{k:v.numpy() for k,v in net.state_dict().items()} for net in models]
        assert pack(blob).shape==(192,385,4)
        canvas = Canvas({k:np.stack([d[k] for d in blob]) for k in blob[0]})
        x = torch.randint(0,190,(1,490,192),dtype=torch.uint8)
        ys = [m(x) for m in models]
        truth = torch.stack([q[0].sigmoid()[0] for q in ys]).mean(0).numpy()
        raw = torch.stack([q[1][0] for q in ys],1).numpy()
        seen = []
        for i,row in enumerate(x[0].numpy()):
            if canvas.pixel(i,row) is not None:
                seen.append(canvas.decode(raw[i-30]))
        np.testing.assert_allclose(seen,truth,atol=2.e-5,rtol=0)
    print('CPU checks passed')


def replay(folder):
    model = Predictor()
    with np.load(folder/'input.npz',allow_pickle=False) as z:
        calls = model.forecast(**dict(z))[1]
    with np.load(folder/'returned.npz',allow_pickle=False) as z:
        np.testing.assert_array_equal(calls,z['issued'])
        np.testing.assert_array_equal(calls.reshape(len(calls),20),z['outputs'][:,1:21])
        assert (z['ready_frame']<z['public_frame']).all()
        assert (z['entry']<=z['finish']).all() and (z['finish']<z['fence']).all()
        assert (z['fence']<=z['published']).all()
        ms = (z['published']-.02*np.arange(1,len(calls)+1))*1000
        assert (ms>0).all()
        print('Calls',int(calls.sum()),'late for nominal target',int(calls[ms>100.000001].sum()))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--replay',type=Path)
    args = parser.parse_args()
    if args.replay:
        replay(args.replay)
    else:
        smoke()
