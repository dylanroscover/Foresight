"""Six fits, same labels, crops, architecture and initial weights within a seed."""
import os
os.environ.update(OMP_NUM_THREADS='1',MKL_NUM_THREADS='1',OPENBLAS_NUM_THREADS='1')
import time,hashlib,sys
from pathlib import Path
from verse_chime_prismpalettenet import Split,span,torch,np,objective
from shared import log,save,temp
def fit(i,device,cache):
    torch.cuda.set_device(device);torch.set_num_threads(1)
    torch.cuda.set_per_process_memory_fraction(.58,device)
    torch.backends.cuda.matmul.allow_tf32=True
    seed=i//3;mode=i%3
    torch.manual_seed(322807+seed)
    torch.set_float32_matmul_precision('highest')
    model=Split(mode).cuda()
    init=hashlib.sha256(b''.join(p.detach().cpu().numpy().tobytes() for p in model.parameters())).hexdigest()
    log(f'Palette {i} init {init} gpu {device}')
    with np.load(cache/'recovery/main.npz') as z:
        X=torch.tensor(z['x'],device='cuda')

        assert X.shape==(132,5,2475,192)
    with np.load(cache/'recovery/broad.npz') as z:
        inputs=torch.tensor(z['x'],device='cuda')

        n=z['n']
    with np.load(cache/'ordinal/target.npz') as z:
        np.testing.assert_equal(n,z['n'])
        Y=torch.tensor(z['first'],device='cuda')
        labels=torch.tensor(z['second'],device='cuda')
    assert n.sum()==len(inputs)==len(labels)==1643828 and np.min(n)>=1000
    with np.load(cache/'stitch/same.npz') as z:
        same=z['h']
        cut=int(n[:468].sum())
        assert same.shape==(cut,3)
        # Preserve segment boundaries, restore exactly the same 4- and 7-frame quantization.
        for start,m in zip(n.cumsum()-n,n[:468]):
            assert start>=0 and m>7
        q=torch.tensor(same,device='cuda')
        for lag,firstcol in [(4,157),(7,189)]:
            fresh=torch.full_like(q,64)
            fresh[lag:]=q[:-lag]
            starts=torch.tensor((n.cumsum()-n)[:468],device='cuda')
            fresh[starts[:,None]+torch.arange(lag,device='cuda')]=64
            inputs[:cut,firstcol:firstcol+3]=fresh
    offset0=inputs.shape[0]
    x=torch.cat((inputs,X.flatten(0,2)),dim=0)
    del X,inputs
    steps=6800;batch=6;length=542
    rng=np.random.default_rng(435126+seed)
    row=rng.integers(0,132,(steps,batch))
    mix=rng.choice(5,(steps,batch),p=[.1,.36,.28,.04,.22])
    first=rng.integers(0,2476-length,(steps,batch))
    mass=n.astype('d')**.65
    for s in [slice(0,468),slice(468,None)]:mass[s]*=.50/mass[s].sum()
    second=rng.choice(len(n),(steps,batch),p=mass)
    left=rng.integers(0,n[second]-length+1)
    assert np.min(left)>=0 and np.all(left+length<=n[second])
    sig=hashlib.sha256(np.stack([row,mix,first,second,left]).astype('<i4').tobytes()).hexdigest()
    log(f'Palette {i} selected {steps} {sig}')
    a,b,c,e=[torch.tensor(z,device='cuda') for z in (row,mix,first,(n.cumsum()-n)[second]+left)]
    offset=torch.arange(length,device='cuda')
    labelslice=span-1-14
    opt=torch.optim.AdamW(model.parameters(),weight_decay=.015,fused=True)
    sched=torch.optim.lr_scheduler.OneCycleLR(opt,.002,steps,pct_start=.075)
    masks=torch.ones(batch*2,1,4,device='cuda')
    masks[:batch,:,3]=0.
    start=time.monotonic();cost=[]
    for k in range(steps):
        u=a[k,:,None];v=b[k,:,None];t=c[k,:,None]+offset
        mult=(v!=3)
        first_y=Y[u,t[:,labelslice:-14]]*mult[:,:,None,None]
        extra=e[k,:,None]+offset
        goal=torch.cat([first_y,labels[extra[:,labelslice:-14]]],0)
        cur=torch.cat([offset0+(u*5+v)*2475+t,extra],0)
        dry=x[offset0+u*5*2475+t]*mult[:,:,None]
        loss=objective(model,x[cur],goal,masks,dry)
        opt.zero_grad(set_to_none=True)
        loss.backward();norm=torch.nn.utils.clip_grad_norm_(model.parameters(),1.)
        opt.step();sched.step()
        cost.append(loss.detach())
        if not k%250 or k==steps-1:
            mean=float(torch.stack(cost).mean());cost.clear()
            heat=temp(device)
            log(f'Palette {i} step {k+1} cost {mean:.6f} heat {heat} elapsed {time.monotonic()-start:.1f}')
            assert heat<81 and np.isfinite(mean) and np.isfinite(float(norm))
    assert all(torch.isfinite(p).all() for p in model.parameters())
    save(('guided' if seed else 'control')+f'/net{mode}',model.state_dict())
    log(f'Palette {i} complete reserved {torch.cuda.max_memory_reserved(device)}')

if __name__ == '__main__':
    import argparse
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("cache", type=Path)
    p.add_argument("run", type=int, choices=range(6))
    p.add_argument("--gpu", type=int, default=0)
    args = p.parse_args()
    fit(args.run, args.gpu, args.cache)
