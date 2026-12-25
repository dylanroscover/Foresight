"""Matched learning runs on anonymized elapsed time-frequency images of human drums."""
import os
os.environ.update(OMP_NUM_THREADS='1',OPENBLAS_NUM_THREADS='1',MKL_NUM_THREADS='1')
from verse_chime_orchidnet import *
from shared import log,temp,save
import time,hashlib,sys,subprocess,concurrent.futures
def fit(i,device):
    torch.cuda.set_device(device)
    torch.cuda.set_per_process_memory_fraction(.55,device)
    torch.set_num_threads(1)
    torch.backends.cuda.matmul.allow_tf32=False
    torch.backends.cudnn.allow_tf32=False
    seed=4
    torch.manual_seed(20191+seed)
    net=Quad().cuda()
    with np.load('visual.npz') as z:net.load_state_dict({k:torch.tensor(z[k]) for k in z.files})
    init=hashlib.sha256(b''.join(p.detach().cpu().numpy().tobytes() for p in net.parameters())).hexdigest()
    log(f'Willow {i} init {init} gpu {device}')
    t0=time.monotonic()
    with np.load('../arc1223orchid/train.npz') as z:
        n=z['n'];a=z['x'];erase=z['erase'];y=z['y'];power=z['power'];p=z['period']
    assert n.sum()==len(a)==len(y)==933614 and y.shape[1]==4
    def to(v):return torch.as_tensor(v,device='cuda')
    frames=np.concatenate([np.arange(0,m,8) for m in n])
    valid=frames>=16
    head=np.repeat(n.cumsum()-n,(n+7)//8)
    start=to(head[valid]);ticks=to((head+frames)[valid]);period=to(p[valid])
    data=to(a);target=to(y);acc=to(power)
    with np.load('velocity.npz') as z:vel=z['velocity']
    np.testing.assert_equal(vel>0,y[:,:3]>0)
    vel=vel[:,1]
    soft=(vel>0)&(vel<=80)
    assert int(soft.sum())==20590
    # The uniform control adds the same total mass at the note centers on the training set.
    extra=to((soft if i else (vel>0)*soft.sum()/(vel>0).sum()).astype('f'))
    shape=to(np.array([.10,.55,1.,.55,.10],'f'))
    with np.load('examples.npz') as z:
        sx=to(z['x'].reshape(-1,36));sp=to(z['p']);sy=to(z['y'].reshape(-1,4))
    assert sp.shape==(320,100) and sx.shape==(320*800,36)
    rng=torch.Generator(device='cuda').manual_seed(34172+seed)
    count=2200
    opt=torch.optim.AdamW(net.parameters(),lr=.00045,weight_decay=.035,fused=True)
    sched=torch.optim.lr_scheduler.OneCycleLR(opt,.00045,count,pct_start=.075)
    stream=hashlib.sha256();stash=[];sums=[]
    for it in range(count):
        q=torch.randint(len(ticks),(128,),device='cuda',generator=rng)
        with torch.no_grad():
            feat=gather(ticks[q],start[q],data,period[q])
            # Draw the same scene and time indices for each learner. Change only the rendered instruments.
            scene=torch.randint(80,(64,),device='cuda',generator=rng)
            frame=torch.randint(2,100,(64,),device='cuda',generator=rng)
            view=torch.randint(4,(64,),device='cuda',generator=rng)
            which=4*scene+view
            source=which*800
            patch=gather(source+8*frame,source,sx,sp[which,frame])
        err=loss(net,0,feat,target,acc,start[q],None,None)
        pred,local,energy=net(*patch[:2])
        slots=patch[2][:,0,:,None]+torch.arange(-2,3,device='cuda')
        v=sy[slots.clamp_min(0)].float()*(slots>=source[:,None,None])[...,None]
        truth=torch.maximum(v[:,:,2],torch.maximum(.55*v[:,:,[1,3]].amax(-2),.10*v[:,:,[0,4]].amax(-2)))
        add=F.binary_cross_entropy_with_logits(pred[:,:,:3],truth[:,:,:3],reduction='none')
        focus=add.mean()+add[:,:,1].mean()
        err=err+.22*focus
        real=net(*feat[:2])[0][:,:,1]
        ix=feat[2][:,0,:,None]+torch.arange(-2,3,device='cuda')
        weight=(extra[ix.clamp_min(0)]*(ix>=start[q][:,None,None])*shape).amax(-1)
        err=err+(.55 if i<2 else 1.65)*(weight*F.softplus(-real)).mean()
        opt.zero_grad(set_to_none=True)
        err.backward()
        norm=nn.utils.clip_grad_norm_(net.parameters(),1.)
        opt.step();sched.step()
        stash.append(torch.cat([q,scene,frame,view]));sums.append(err.detach())
        if it%350==0 or it==count-1:
            stream.update(torch.stack(stash).cpu().numpy().tobytes());stash.clear()
            stats=float(torch.stack(sums).mean());sums.clear()
            heat=temp(device)
            log(f'Willow {i} step {it} loss {stats:.6f} gradient {float(norm):.4f} temp {heat} elapsed {time.monotonic()-t0:.1f}')
            assert heat<81 and torch.isfinite(err) and torch.isfinite(norm)
    state=net.state_dict()
    assert all(torch.isfinite(t).all() for t in state.values())
    save(f'guided/net{i}',state)
    log(f'Willow {i} sample {stream.hexdigest()} peak {torch.cuda.max_memory_reserved(device)}')

if __name__ == '__main__':
    fit(*map(int,sys.argv[1:]))
