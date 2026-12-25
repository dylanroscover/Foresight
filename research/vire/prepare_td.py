"""Prepare a local replay inside an empty isolated TouchDesigner test directory.

Run with an existing packet of per-row features, never a production project.
"""
import argparse
from pathlib import Path
import json
import os
import shutil
import sys
import numpy as np
from verse_chime_prismpalettegl import pack, shaders

here = Path(__file__).resolve().parent
prefix = 'verse_chime_prism'


def prepare(source, weights, target):
    target = target.resolve()
    if target.exists():
        raise FileExistsError(target)
    with np.load(source,allow_pickle=False) as archive:
        fields = {k:archive[k] for k in ['band','fine','q','heard','det','quiet','muted']}
    n = len(fields['q'])
    for key, width in [('q',4),('band',32),('fine',192),('heard',4),('det',4)]:
        assert fields[key].shape == (n,width) and np.isfinite(fields[key]).all()
    assert n>=64 and fields['quiet'].shape==fields['muted'].shape==(n,)
    models=[]
    for arm in ('control','guided'):
        with np.load(weights/arm/'net2.npz',allow_pickle=False) as f:
            models.append(dict(f))
    for p in [here/'verse_scorelab_listener.py',here/(prefix+'paletterelayworker.py')]:
        if not p.is_file():
            raise FileNotFoundError(p)
    target.mkdir(parents=True)
    for src,dst in [('staggerring.py','ring.py'),('trailring.py','persistent.py'),
                    ('recoverring.py','missing.py'),('palettering.py','canvas.py'),
                    ('paletterelaytd.py','build.py'),('roll.glsl','recurrence.glsl')]:
        shutil.copyfile(here/(prefix+src),target/dst)
    (target/'layers.json').write_text(json.dumps(shaders()),encoding='utf8')
    np.savez(target/'input.npz',**fields)
    np.savez(target/'learned.npz',**{k:np.stack([m[k] for m in models]) for k in models[0]})
    np.savez(target/'weights.npz',image=pack(models))
    worker = here/(prefix+'paletterelayworker.py')
    command = dict(call=[sys.executable,'-B','-u','-E',str(worker)],cwd=str(Path.cwd()))
    (target/'command.json').write_text(json.dumps(command),encoding='utf8')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    for name in ('features','palette','target'):
        p.add_argument(name,type=Path)
    args=p.parse_args()
    prepare(args.features,args.palette,args.target)
