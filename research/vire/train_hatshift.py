"""Optimize behavior of local peaks on adjacent groups of eight forecasts."""
from verse_canon_net import Sway,risk
from verse_staff_net import record,base_scores,history,Dance,Staff,Source,PAST,STEP,SHIFTS,torch,np,F,frozen
from shared import log,temp,save
import time,subprocess,sys,concurrent.futures,hashlib
def fit(i):
    torch.cuda.set_device(i)
    torch.set_num_threads(1)
    torch.manual_seed(48372)
    torch.set_float32_matmul_precision('high')
    start=time.monotonic()
    from verse_hatshift_net import Listen,Shift,loss,labels,SPAN,WIDTH
    listener=Listen().cuda().eval().requires_grad_(False)
    with np.load('listener.npz') as f,np.load('seed.npz') as z:
        weights={k:torch.from_numpy(v) for k,v in f.items()}
        weights.update({'revise.'+k[7:]:torch.from_numpy(v) for k,v in z.items() if k.startswith('polish.')})
        listener.load_state_dict(weights)
    @torch.no_grad()
    def traces(file):
        with np.load(file) as f:
            n=f['n'] if 'n' in f.files else f['length']
            u=torch.as_tensor(f['x'],device='cuda')
            y=torch.as_tensor(f['y'][:,:4],device='cuda')
        if file.endswith('human.npz'):
            with np.load('../arc1220j/quiet.npz') as z:
                np.testing.assert_array_equal(n,z['n'])
                y[:,:3]=torch.maximum(y[:,:3],torch.as_tensor(z['velocity']>0,device='cuda').to(y.dtype))
        assert int(n.sum())==len(u)==len(y) and int(n.min())>232
        out=torch.empty((len(y),WIDTH),device='cuda',dtype=torch.float16)
        offset=0
        for count in n:
            window=slice(offset,offset+count)
            out[window]=listener(u[window][None])[0]
            offset+=count
        return out,y,n
    datasets=[traces('../arc1219ay/training.npz'),traces('../arc1219aw/examples.npz'),traces('../arc1220a/human.npz')]
    with np.load('../arc1220l/long.npz') as f:
        raw=torch.as_tensor(f['x'],device='cuda')
        bass=torch.as_tensor(f['bass'],device='cuda')
        rows=f['source']
    human=datasets[-1]
    starts=human[2].cumsum()-human[2]
    width=human[2][rows]
    assert len(bass)==len(raw)==int(width.sum())
    assert len(set(rows))==len(rows)
    true=torch.cat([human[1][z:z+w] for z,w in zip(starts[rows],width)])
    assert len(true)==len(raw) and not true[:,3].any()
    true[:,3]=bass
    pred=torch.empty((len(true),WIDTH),device='cuda',dtype=torch.float16)
    with torch.no_grad():
        for z,w in zip(width.cumsum()-width,width):
            pred[z:z+w]=listener(raw[z:z+w][None])[0]
    datasets.append((pred,true,width))
    extra=traces('../arc1220ab/more.npz')
    assert len(extra[2])==59
    datasets[0]=tuple(f((a,b)) for a,b,f in zip(datasets[0],extra,(torch.cat,torch.cat,np.concatenate)))
    harbor=traces('../arc1220bk/harbor.npz')
    datasets[0]=tuple(f((a,b)) for a,b,f in zip(datasets[0],harbor,(torch.cat,torch.cat,np.concatenate)))
    for file,parts in [('../arc1220bp/coast.npz',['dry','mix']),('../arc1220bu/jam.npz',['mix'])]:
        if file.endswith('jam.npz'):
            with open(file,'rb') as blob:assert hashlib.sha256(blob.read()).hexdigest()==open('jam.sha').read().strip()
        with np.load(file) as f:
            kit=torch.as_tensor(f['velocity']>0,device='cuda').float()
            base=torch.as_tensor(f['bass'],device='cuda').float()
            for name in parts:
                mat=torch.as_tensor(f[name],device='cuda')
                low=base if name=='mix' else torch.zeros_like(base)
                target=torch.cat((kit,low[:,:,None]),-1)
                obs=torch.cat([listener(v) for v in mat.split(6)])
                datasets.append((obs.flatten(0,1),target.flatten(0,1),np.full(len(obs),2475,'i8')))
    q=torch.cat([r[0] for r in datasets])
    y=torch.cat([r[1] for r in datasets]).float()
    assert len(y)==len(q)==4781679 and (q[:,:7]>=0.).all() and (q[:,:7]<=1.).all()
    counts=[len(r[2]) for r in datasets]
    assert counts==[162,87,577,239,162,162,179]
    log(f'HatShift {i} observations {counts}, {len(y)} total frames, setup {time.monotonic()-start:.1f}s')
    n=torch.as_tensor(np.concatenate([r[2] for r in datasets]),device='cuda')
    starts=n.cumsum(0)-n
    mix=[.22,.10,.15,.20,.07,.13,.13]
    mass=torch.cat([torch.as_tensor(r[2]**.6,device='cuda',dtype=torch.float32)*w/float((r[2]**.6).sum()) for w,r in zip(mix,datasets)])
    cdf=(mass*(n>=350)).cumsum(0)

    del datasets,listener,raw,pred,human,extra,harbor
    head=Shift(i).cuda()
    steps,batch=6200,1024
    opt=torch.optim.AdamW(head.parameters(),weight_decay=.02,fused=True)
    sched=torch.optim.lr_scheduler.OneCycleLR(opt,.0023,steps,pct_start=.09)
    delta=torch.arange(1-SPAN,1,device='cuda')
    assert torch.isfinite(q).all() and (y[:,2]>=0).all() and (y[:,2]<=1).all()
    for step in range(steps):
        r=torch.searchsorted(cdf,torch.rand(batch,device='cuda')*cdf[-1],right=True).clamp_max(len(n)-1)
        age=4+(torch.rand(batch,device='cuda')*(n[r]-4)).long()
        t=starts[r]+age
        pos=t[:,None]+delta
        v=q[pos.clamp_min(0)].float()*(pos>=starts[r,None])[...,None]
        ref=labels(y,n,starts,t,r)
        base=v[:,-1,[2,6]]
        logits=head(v)
        err=loss(base,logits,ref,i)
        opt.zero_grad(set_to_none=True)
        err.backward()
        norm=torch.nn.utils.clip_grad_norm_(head.parameters(),1.)
        opt.step()
        sched.step()
        if step%500==0:
            heat=temp(i)
            log(f'HatShift {i} step {step} error {err.item():.6f} grad {norm.item():.4f} heat {heat} elapsed {time.monotonic()-start:.1f}')
            assert heat<80 and torch.isfinite(err+norm)
    assert all(torch.isfinite(p).all() for p in head.parameters())
    save(f'guided/net{i}',head.state_dict())
    log(f'HatShift {i} complete in {time.monotonic()-start:.1f}s')


if __name__ == '__main__':
    fit(*map(int,sys.argv[1:]))
