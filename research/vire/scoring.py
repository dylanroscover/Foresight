"""Causal beat-lock monitor and full-lead, one-to-one event scoring."""
import numpy as np
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import maximum_bipartite_matching
from verse_chime_settle import BeatLock
leads = [4410, 22050, 44100, 88200, 176400]

def trace(h,lengths):
    pos=0
    for n in lengths:
        state=BeatLock()
        for r in h[pos:pos+max(0,n-17)]:
            m=state.step(r)
            if m is not None:return dict(m,tick=pos+int(m['tick']))
        pos+=n
    return None

def match(actual,due,delivered,lead,end,audit=False):
    # traverse labels in chronological order, use the first unclaimed eligible issue
    assert (np.diff(actual)>=0).all() and (np.diff(due)>=0).all() and (np.diff(delivered)>=-1.e-12).all()
    assert len(due)==len(delivered) and (actual>=0).all() and (actual<=end+1e-9).all()
    keep=(due<=end+1e-9)&(due-delivered>=lead-1e-9)
    ids=np.flatnonzero(keep)
    t=due[ids]
    # lower edge grows monotonically, hence skipping early notes is optimal
    lo=np.maximum(t-.050,delivered[ids]+lead)-1.e-9
    hi=t+.050000001
    left=np.searchsorted(hi,actual,side='left')
    right=np.searchsorted(lo,actual,side='right')
    pairs=[]
    j=0
    for i,(a,b) in enumerate(zip(left,right)):
        j=max(j,a)
        if j<b:
            pairs.append((i,ids[j]))
            j+=1
    if audit:
        # independent bipartite solver, no reliance on the chronological cursor
        cost=abs(actual[:,None]-due[None,:])
        valid=(cost<=.050000001)&(actual[:,None]-delivered>=lead-1e-9)&keep[None,:]
        if valid.size:
            best=maximum_bipartite_matching(csr_matrix(valid),perm_type='column')
            assert (best>=0).sum()==len(pairs)
            assert all(valid[i,j] for i,j in pairs)
    return np.array(pairs,dtype=int).reshape(-1,2)
def test():
    def n(y,t,at,lead=.1,end=2.):
        return len(match(np.array(y),np.array(t),np.array(at),lead,end,True))
    assert n([1.],[1.05],[.90])==1 and n([1.],[.95],[.85])==1
    assert n([1.],[1.050001],[.85])==0 and n([1.],[.949999],[.82])==0
    assert n([1.],[.98,1.02],[.80,.82])==1
    assert n([1.,1.02],[1.01],[.87])==1
    assert n([1.,1.05],[1.04,1.08],[.89,.9])==2
    assert n([1.],[1.03],[.91])==0 and n([1.],[.98],[.89])==0
    assert n([1.,1.05],[1.04],[.91])==1
    assert n([2.],[2.001],[1.8])==0 and n([.02],[.06],[0.])==0
    assert n([],[],[])==n([],[.3],[.12])==n([.3],[],[])==0
    rng=np.random.default_rng(1120)
    for j in range(256):
        y=np.sort(rng.integers(0,201,15)/100)
        t=np.sort(rng.integers(0,211,18)/100)
        n(y,t,np.maximum.accumulate(np.maximum(0,t-rng.uniform(.04,.23,len(t)))))

def cardinality(ref,t,stamp,h,end):
    limit=1.e-9*44100
    due=t+4410+h
    valid=(due<=end+limit)&(due-stamp>=h-limit)
    lo=np.searchsorted(ref,np.maximum(due-2205,stamp+h)-limit)
    hi=np.searchsorted(ref,due+2205+limit,'right')
    width=np.maximum(0,hi-lo)*valid
    if not width.any():return 0
    ptr=np.r_[0,width.cumsum()]
    col=np.arange(ptr[-1])+np.repeat(lo-ptr[:-1],width)
    g=csr_matrix((np.ones(len(col),'b'),col,ptr),shape=(len(t),len(ref)))
    m=maximum_bipartite_matching(g,perm_type='column')
    return int((m>=0).sum())

def readout(t,end):
    return np.minimum((t+734)//735*735,end)+735
def recount(t,mask,y,end,j,start,verify=True):
    lead=leads[j]
    pub=readout(t,end)
    calls=t[mask&(pub>=start)]
    released=readout(calls,end)
    truth=y[y*44100>=start+lead-1.e-9*44100] if start else y
    pairs=match(truth,(calls+4410+lead)/44100.,released/44100.,lead/44100.,end/44100.)
    if verify:
        n=cardinality(truth*44100,calls,released,lead,end)
        assert n==len(pairs)
    return [len(pairs),len(calls),len(truth)]
def summary(data):
    total=data.sum(0)
    hits=total[...,0]
    r=100*hits[...,None]/total[...,1:].clip(1)
    passed=(5*hits>4*total[...,1:].max(-1)).all(0)
    f1=200*hits/total[...,1:].sum(-1).clip(1)
    return dict(totals=total.tolist(),rates=r.tolist(),passed=passed.tolist(),drum=f1[...,:3].mean((0,2,3)).tolist())

if __name__ == "__main__":
    test()
    print("Matcher self-test passed")
