"""Optimize behavior of local peaks on adjacent groups of eight forecasts."""
from verse_payoff_net import Sway,penalty
from verse_staff_net import record,base_scores,history,Dance,Staff,Source,PAST,STEP,SHIFTS,torch,np,F,frozen
from shared import log,temp,save
import time,subprocess,sys,concurrent.futures,hashlib
def fit(i):
    torch.cuda.set_device(i)
    torch.set_num_threads(1)
    torch.manual_seed(48328)
    torch.set_float32_matmul_precision('high')
    start=time.monotonic()
    listener=Source().cuda().eval().requires_grad_(False)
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
        out=torch.empty((len(y),7),device='cuda')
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
    pred=torch.empty((len(true),7),device='cuda')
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
    assert len(y)==len(q)==4781679 and (q>=0.).all() and (q<=1.).all()
    counts=[len(r[2]) for r in datasets]
    assert counts==[162,87,577,239,162,162,179]
    log(f'Payoff {i} observations {counts}, {len(y)} total frames, setup {time.monotonic()-start:.1f}s')
    n=torch.as_tensor(np.concatenate([r[2] for r in datasets]),device='cuda')
    starts=n.cumsum(0)-n
    mix=[.22,.10,.15,.20,.07,.13,.13]
    mass=torch.cat([torch.as_tensor(r[2]**.6,device='cuda',dtype=torch.float32)*w/float((r[2]**.6).sum()) for w,r in zip(mix,datasets)])
    cdf=(mass*(n>=350)).cumsum(0)
    seq,tempo=frozen('seed.npz')
    seq.cuda()
    tempo.cuda()
    base=record(Dance(2)).cuda().eval().requires_grad_(False)
    with np.load('seed.npz') as w:base.load_state_dict({k:torch.from_numpy(w[k]) for k in base.state_dict()})
    net=Sway(1).cuda()
    with np.load('seed.npz') as z:net.load_state_dict({k[6:]:torch.from_numpy(v) for k,v in z.items() if k.startswith('staff.')})
    assert net.staff_mode.item()==1
    params=list(net.parameters())
    batch,steps=12,8400
    opt=torch.optim.AdamW(params,weight_decay=.02,fused=True)
    sched=torch.optim.lr_scheduler.OneCycleLR(opt,.00095,steps,pct_start=.09)
    past=torch.arange(1-PAST,1,device='cuda')[None]
    centers=torch.as_tensor(SHIFTS,device='cuda')[:,None]-3+torch.arange(STEP,device='cuda')
    look=centers[:,:,None]+torch.arange(-2,3,device='cuda')
    profile=torch.tensor([.21,.70,1.,.70,.21],device='cuda')[:,None]
    part=torch.tensor([1.,1.2,1.,1.1],device='cuda')
    def rnd():return torch.rand(batch,device='cuda')
    for step in range(steps):
        ids=torch.searchsorted(cdf,rnd()*cdf[-1],right=True).clamp_max(len(n)-1)
        pos=(rnd()*((n[ids]-224)//STEP+1)).long()*STEP
        ids=ids.repeat_interleave(2)
        pos=(pos[:,None]+torch.arange(2,device='cuda')*STEP).flatten()
        frame=pos[:,None]+past
        raw=q[starts[ids,None]+frame.clamp_min(0)]*(frame>=0)[:,:,None]
        signal=history(raw)
        prior=base_scores(base,signal)
        recurrent=seq(signal,base.summary[0],prior)[0]
        pred=net(signal,base.parts[0],base.summary[0],prior,recurrent,tempo).permute(0,3,2,1)
        target=y[(starts[ids]+pos)[:,None,None,None]+look,:4]
        truth=(target*profile).amax(-2).transpose(1,2)
        desired=truth
        err=F.binary_cross_entropy_with_logits(pred,desired,reduction='none')
        cost=((err*(1.+3.3*truth)+.001*pred.square())*part).mean()
        adjacent=pred.reshape(batch,16,5,4)
        label=target.reshape(batch,2,5,8,5,4).transpose(1,2).reshape(batch,5,16,5,4)
        cost=cost+penalty(adjacent,label,i,part)
        opt.zero_grad(set_to_none=True)
        cost.backward()
        norm=torch.nn.utils.clip_grad_norm_(params,1.)
        opt.step()
        sched.step()
        if step%400==0:
            heat=temp(i)
            log(f'Payoff {i} step {step} cost {cost.item():.5f} norm {norm.item():.4f} heat {heat} elapsed {time.monotonic()-start:.1f}')
            assert heat<80 and torch.isfinite(cost+norm)
    assert all(torch.isfinite(p).all() for p in net.parameters())
    with np.load('seed.npz') as w:params={k:torch.as_tensor(p) for k,p in w.items()}
    params.update({'staff.'+k:v for k,v in net.state_dict().items()})
    params['payoff']=torch.tensor([i])
    save(f'guided/net{i}',params)
    log(f'Payoff {i} complete in {time.monotonic()-start:.1f}s')


if __name__ == '__main__':
    fit(*map(int,sys.argv[1:]))
