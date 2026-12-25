"""Compare fixed input arrays without writing audio, model outputs or reference events."""
import ctypes as ct
from pathlib import Path
import numpy as np
from scoring import cardinality, readout, leads
from predict import Predictor


def measure(x,library):
    if x.dtype!=np.float32 or x.ndim!=1 or len(x)>2**30 or not x.flags.c_contiguous:
        raise ValueError("Expected contiguous float32 mono")
    dll=ct.CDLL(str(Path(library).resolve(strict=True)))
    run=dll.measure
    run.argtypes=[ct.c_void_p,ct.c_int,ct.c_void_p,ct.c_void_p,ct.c_int,ct.c_void_p]
    run.restype=ct.c_int
    length=len(x)//50+6000
    meta=np.empty((length,5),'i4')
    result=np.empty((length,2),'f8')
    cover=np.zeros(5,'i4')
    n=run(x.ctypes.data,len(x),result.ctypes.data,meta.ctypes.data,length,cover.ctypes.data)
    assert 0<=n<=length,n
    lines=meta[:n].copy();calls=result[:n].copy()
    assert np.all(np.isin(calls[:,1],[.5,.75,1.]))
    assert np.all(np.diff(lines[:,3])>=0)
    assert np.all(calls[:,0]-lines[:,3]>=np.array([4410,22050,44100,88200,176400])[lines[:,1]]-.0000441)
    return lines,calls,cover

names=['Production','Production 55 ms spare','Production 160 ms spare','Production first view','Adjusted B','Palette']
def hits(ref,due,released,h,end):
    # Sort intervals by their last admissible time, then take the earliest available point.
    # This also works if phase drift causes target order to differ from release order.
    eps=.0000441
    valid=(due<=end+eps)&(due-released>=h-eps)
    keep=np.flatnonzero(valid)
    keep=keep[np.argsort(due[keep])]
    left=np.searchsorted(ref,np.maximum(due[keep]-2205,released[keep]+h)-eps)
    right=np.searchsorted(ref,due[keep]+2205+eps,'right')
    used=np.zeros(len(ref),bool)
    for a,b in zip(left,right):
        while a<b and used[a]:a+=1
        if a<b:used[a]=True
    maximum=cardinality(ref,due-4410-h,released,h,end)
    assert maximum==int(used.sum())
    return maximum
def give(x):
    total=x.sum(0)
    hit,n,y=total.transpose(5,0,1,2,3,4)
    precision=100*hit/n.clip(1);recall=100*hit/y.clip(1)
    f1=200*hit/(y+n).clip(1)
    rates=np.stack([precision,recall,f1],axis=-1)
    both=(5*hit>4*np.maximum(n,y)).all(0)
    def stats(a):return np.round(a.mean((0,3,4)),5).tolist()
    return dict(all=stats(rates),common=stats(rates[:,:,:,:3,:3]),short=stats(rates[:,:,:,:3]),drums=stats(rates[...,:3,:]),passed=both.sum((2,3)).tolist(),cells=both.tolist(),raw=total.tolist())


def evaluate(model,mono,refs,library):
    """Pass 3 or 4 sorted vectors of reference sample indices. Supply a trusted DLL."""
    assert len(refs) in (3,4)
    meta, values, _ = measure(mono,library)
    t, calls, lock = model.replay(mono)
    end = len(mono)
    published = readout(t,end)
    counts = np.zeros((4,6,5,len(refs),3),dtype=np.int64)
    for k, lane in enumerate(refs):
        labels = np.asarray(lane,dtype=float)
        assert labels.ndim==1 and np.all(np.diff(labels)>=0)
        for j,h in enumerate(leads):
            for m in range(6):
                if m<4:
                    pick=(meta[:,0]==m)&(meta[:,1]==j)&(meta[:,2]==k)
                    due=values[pick,0]
                    release=meta[pick,3]
                else:
                    mask=calls[m-4,:,j,k]
                    due=t[mask]+4410+h
                    release=published[mask]
                for w,cut in enumerate([lock,0,lock+441000,lock+882000]):
                    truth=labels[labels>=cut+h-.0000441] if cut else labels
                    actual=truth[(truth>=0)&(truth<=end+.0000441)]
                    use=release>=cut
                    matched=hits(actual,due[use],release[use],h,end)
                    counts[w,m,j,k]=matched,use.sum(),len(truth)
    return counts
