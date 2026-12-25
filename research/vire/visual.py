"""Causal images, four-lane detector, recurrence search and delayed calibration."""
from pathlib import Path
import numpy as np
import torch
from torch.nn import functional as F
from verse_chime_orchidnet import gather, Quad
from verse_chime_prismpalettenet import Split, span, delay

def encode(x,h,n):
    assert len(x)==len(h)==sum(n)
    assert np.isfinite(h).all() and 0<=h.min()<=h.max()<=1
    hh=np.rint(128.*h.astype('f2').astype('f')).astype('u1')+64
    out=x.copy()
    for back,idx in [(4,157),(7,189)]:
        out[:,idx:idx+3]=64
        for m,pos in zip(n,np.cumsum(n)-n):
            if m>back:out[pos+back:pos+m,idx:idx+3]=hh[pos:pos+m-back,:3]
    return out

levels=(5,25,50,100,200)
def tensor(v,device):return torch.as_tensor(v,device=device)
def geometry():
    # Quarter-hop period resolution. Up to eight harmonics, in 20 ms ticks.
    p=np.arange(216,601,dtype='i8')
    lag=(p[:,None]*np.arange(1,9)+2)//4
    weight=np.array([16,11,7,7,4,4,3,3],dtype='i8')
    slots=np.asarray(levels)[:,None]+14+2*np.arange(6)
    return p,lag,weight,slots
def register(x):
    # Integer-valued coincidence counts ensure the same peak on CPU, GPU and in a TOP replay.
    p,lag,weight,_=[tensor(a,x.device) for a in geometry()]
    a=(x[:,:,:4]>0).float()+(x[:,:,:4]>=66).float()
    z=torch.fft.rfft(a.transpose(1,2),2048)
    counts=torch.fft.irfft(z.abs().square().sum(1),2048)[:,:1024].round()
    smooth=F.pad(counts,(2,2)).unfold(1,5,1)
    score=(smooth*tensor([1,3,4,3,1],x.device)).sum(-1)
    bank=(score[:,lag.clamp_max(1023)]*(lag[None]<1024)*weight[None]).sum(-1)
    return p[bank.argmax(-1)]

def features_at(band,heard):
    assert len(band)==len(heard)
    x=np.zeros((len(band),36),'u1')
    # r references the hit centered at r-3. A refresh at j consumes only rows through r=j-4.
    x[3:,:32]=band[:-3];x[:,32:]=np.rint(heard*127).clip(0,127).astype('u1')
    return x
def register_at(x,j):
    # The last peak with complete neighbors uses the row j-5.
    ids=j[:,None]+np.arange(-1028,-4)
    a=x[:,-4:]
    v=a[np.maximum(ids,0)]*(ids>=0)[...,None]
    mask=(v>=38)&(v>=a[np.maximum(ids-1,0)])&(v>a[np.maximum(ids+1,0)])
    return register(torch.tensor(v*mask)).numpy().astype('i2')

def early_detector(b,h,nets):
    x=features_at(b,h)
    t=np.arange(16,len(x),8)
    if len(t)==0:return np.stack([h]*4)
    p=register_at(x,t)
    q=torch.tensor(t)
    inputs=gather(q,q*0,torch.tensor(x),torch.tensor(p))[:2]
    out=[h]
    for model in nets:
        a=model(*inputs)[0].sigmoid().reshape(-1,4).numpy()
        # Each group uses this past patch only at the next forecast. Remaining rows are never revised.
        out.append(np.concatenate([a,h[len(a):]]))
    return np.stack(out)

hops=[5,25,50,100,200]
heads=5
memories=4
def visual(bands):
    x=bands.float().reshape(len(bands),16,2).amax(-1)
    flux=torch.diff(x,dim=0,prepend=x[:1]).clamp(-63,63)
    return flux.contiguous()
def paired(bands):
    """Every 8 ticks, search up to 180 seconds back. Dot products are exact integers.
    The last accessible observation is at most anchor -24, with an extra 5 ticks of margin."""
    v=visual(bands)
    n=len(v);device=v.device
    hp=torch.tensor(hops,device=device)
    limit=min(9000,max(n,1200))
    lags=torch.arange(1,limit+1,device=device)
    width=240
    choices=[[],[]]
    for start in range(0,n,768):
        stop=min(start+768,n)
        past=max(0,start+1-width)
        first=max(past-limit,0)
        mat=v[past:stop]@v[first:stop].T
        key=torch.arange(past,stop,device=device)[:,None]-lags[None]-first
        prod=mat.gather(1,key.clamp_min(0)).masked_fill_(key<0,0)
        e=v[first:stop].square().sum(1)
        den=e[key.clamp_min(0)].masked_fill_(key<0,0)+e[past-first:,None]
        inds=torch.arange(start,stop,8,device=device)
        right=inds+1-past
        def sums(x):
            z=F.pad(x.cumsum(0,dtype=torch.int64),(0,0,1,0))
            def window(k):return (z[right]-z[(right-k).clamp_min(0)]).float()
            return [window(k) for k in (48,112,240)]
        a=sums(prod);b=sums(den)
        score=sum(w*2.*u/(d+8000.) for u,d,w in zip(a,b,[.35,.4,.25]))
        score=score-.000036*lags.clamp_max(1200)
        valid=(lags[None,None,:]>=hp[None,:,None]+48)&(lags[None,None,:]<=inds[:,None,None]-47)
        score=score[:,None,:].expand(-1,heads,-1).masked_fill(~valid,-10.)
        for i,length in enumerate([1200,limit]):
            value=score[:,:,:length].clone()
            picks=[]
            for _ in range(memories):
                q,index=value.max(2)
                lag=index+1
                picks.append(torch.stack([lag.masked_fill(q< -1,0),q.clamp(-1,1)],-1))
                value.masked_fill_((lags[:length]-lag[:,:,None]).abs()<=5,-10.)
            choices[i].append(torch.stack(picks,2))
    return [torch.cat(c).numpy() for c in choices]

def candidates(p,d,bank):
    """For a given lead, each earlier passage can support any subset of the four lanes."""
    n=len(p)
    start=np.arange(0,n,8)
    lag=bank[...,0].astype(int)
    # Smooth mature peaks by one frame, using a causal maximum ending at j - 24.
    det=d.copy()
    det[1:]=np.maximum(det[1:],.70*d[:-1])
    det[2:]=np.maximum(det[2:],.40*d[:-2])
    end=start-24
    agree=np.zeros(lag.shape+(4,),'f')
    for a in range(0,len(start),64):
        sl=slice(a,a+64)
        cur=end[sl,None,None,None]-np.arange(80)
        old=cur-lag[sl,...,None]
        # Both windows use only the overlapping past. Absence of evidence gives zero trust.
        good=(old>=0)&(lag[sl,...,None]>0)
        x=det[cur.clip(0)]*good[...,None]
        y=det[old.clip(0)]*good[...,None]
        dice=2.*(x*y).sum(-2)/((x*x+y*y).sum(-2)+1.5)
        agree[sl]=np.clip((dice-.2)/.55,0.,1.)
    t=np.arange(n)
    l=lag[t//8]
    sim=bank[t//8,:,:,1]
    maturity=t[:,None,None]-24
    valid=l>0
    pos=t[:,None,None]-l+np.array([5,25,50,100,200])[None,:,None]+9
    assert (((pos>=13)&(pos+2<=maturity))|~valid).all()
    def observation(shift):
        at=np.where(valid,pos-shift,2)
        z=np.maximum.reduce([w*d[at+i] for i,w in enumerate([.55,.88,1.,.88,.55],-2)])
        return np.minimum(1.,z*1.24)
    z=observation(0)
    weights=np.exp(11.*(sim-sim[:,:,:1]))*valid
    weights=(weights/weights.sum(-1,keepdims=True).clip(1.e-6))[...,None]
    confidence=np.clip((sim[:,:,:1]-.28)/.50,0.,1.)*.76
    streak=np.ones(lag.shape,'f')
    for delay in [1,2,3]:
        diff=np.abs(lag[delay:,...,None]-lag[:-delay,:,None,:])
        streak[delay:]+=(diff<=1).any(-1)
    persistence=streak[t//8,...,None]*.25
    gate=agree[t//8]
    def normalize(q):
        # Choose the mix according to evidence but cap its total influence by the most trusted source.
        mass=q*weights
        return mass*q.max(2,keepdims=True)/mass.sum(2,keepdims=True).clip(1.e-6)
    def update(mass,obs):
        return (p+confidence*(mass*(obs-p[:,:,None,:])).sum(2)).clip(0.,1.).astype('f')
    main=normalize(gate*persistence)
    return np.stack([update(gate*weights,z),update(main,z),update(normalize(gate),z),
                     update(normalize(persistence),z),update(main,observation(11))])

def emit(q,x,threshold):
    out=np.zeros_like(x,bool)
    u=x[2:-1]
    out[3:]=(u>=threshold)&(u>=x[:-3])&(u>x[1:-2])&(u>=x[3:])&q[3:]
    return out
hops=[5,25,50,100,200]
def older(level,j,displace=0,nearest=False):
    # Each forecast for this timestamp was computed on a strictly earlier observation.
    y=np.zeros_like(level[:,j])
    z=np.zeros((len(y),1),'f')
    for g in range(j+1,5):
        d=hops[g]-hops[j]+displace
        if len(y)>d+2:
            v=level[:,g]
            support=np.maximum.reduce([a*v[k+2:len(y)-d+k] for k,a in [(-2,.85),(-1,.96),(0,1.),(1,.96),(2,.85)]])
            w=.63**(g-j-1)
            y[d+2:]+=support*w;z[d+2:]+=w
        if nearest:break
    return y/z.clip(1.e-6),z[:,0]>0
def learn(score,peaks,d,h,support,valid,lag=0):
    # Future outcomes for a candidate row never enter its features.
    # A prediction at u commits at u+1 and aims at u+6+h.
    # The far edge of the detector window is u+11+h and matures at u+35+h.
    # Only train on earlier peaks whose far edge is released by current issue time.
    n=len(score)
    out=np.zeros_like(score);unc=np.zeros_like(score)
    for k in range(4):
        row=np.flatnonzero(peaks[:,k]&valid)
        if len(row)==0:continue
        x=score[row,k].astype('d')
        y=support[row,k].astype('d')
        j=row+9+h-lag
        obs=d[(j[:,None]+np.arange(-2,3)).clip(0,n-1),k].max(1).astype('d')
        count=np.searchsorted(row,row-34-h,side='right')
        assert np.all(row[count-1]+11+h<=row+1-24,where=count>0)
        def past(v):return np.r_[0.,v.cumsum()][count]
        def cross(a,b):return past(a*b)-past(a)*past(b)/count.clip(1)
        b=cross(x,y)/(.3+cross(x,x))
        resid=y-(past(y)+3*x)/((count+3))-b*(x-past(x)/count.clip(1))
        resid=np.where(count>=4,resid,0.)
        slope=(cross(y,obs)-b*cross(x,obs))/(1.15+np.maximum(0.,cross(y,y)-b*cross(x,y)))
        out[row,k]=np.clip(slope,-.5,.75)*resid
        unc[row,k]=cross(y,obs)/(1.15+cross(y,y))*np.where(count>=4,y-past(y)/count.clip(1),0.)
    return out,unc

def revise(ok,score,d):
    peaks=emit(ok,score,.30)
    eligible=np.zeros_like(peaks);eligible[:-1]=peaks[1:]
    main=np.zeros_like(score);unc=main.copy()
    for j,h in enumerate(hops[:4]):
        support,valid=older(score,j)
        main[:,j],unc[:,j]=learn(score[:,j],eligible[:,j],d,h,support,valid)
    main[:,0,2]=unc[:,0,2]
    alt=peaks.copy()
    alt[1:]&=score[:-1]+main[:-1].clip(-.16,.16)>=.56
    alt[:,2,3]=emit(ok,score,.68)[:,2,3]
    return alt

def altered(raw,d,arm=2,w=.5,late=0,up=False):
    y=d.copy()
    start=span-1+late
    if len(y)>start:
        v=raw[arm,span-1:len(y)-late]
        old=y[start-delay:len(y)-delay]
        if up:v=np.maximum(old,v)
        old[:]=(1.-w)*old+w*v
    return y
