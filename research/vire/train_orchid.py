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
    seed=0
    torch.manual_seed(20191+seed)
    net=Quad().cuda()
    init=hashlib.sha256(b''.join(p.detach().cpu().numpy().tobytes() for p in net.parameters())).hexdigest()
    log(f'Orchid {i} init {init} gpu {device}')
    t0=time.monotonic()
    with np.load('train.npz') as z:
        n=z['n'];a=z['x'];erase=z['erase'];y=z['y'];power=z['power'];p=z['period']
    assert n.sum()==len(a)==len(y)==933614 and y.shape[1]==4
    def to(v):return torch.as_tensor(v,device='cuda')
    frames=np.concatenate([np.arange(0,m,8) for m in n])
    valid=frames>=16
    head=np.repeat(n.cumsum()-n,(n+7)//8)
    start=to(head[valid]);ticks=to((head+frames)[valid]);period=to(p[valid])
    data=to(a);target=to(y);acc=to(power)
    silence=torch.zeros((len(a),4),device='cuda',dtype=torch.uint8)
    images=[torch.cat((to(erase[:,j]),silence),1) for j in range(2)]
    keep=to([[1.,1.,1.,0.],[0.,0.,0.,1.]])
    rng=torch.Generator(device='cuda').manual_seed(34172+seed)
    count=4800
    opt=torch.optim.AdamW(net.parameters(),lr=.0025,weight_decay=.035,fused=True)
    sched=torch.optim.lr_scheduler.OneCycleLR(opt,.0025,count,pct_start=.075)
    stream=hashlib.sha256();stash=[];sums=[]
    for it in range(count):
        q=torch.randint(len(ticks),(128,),device='cuda',generator=rng)
        with torch.no_grad():
            feat=gather(ticks[q],start[q],data,period[q])
            removal=it%2
            other=gather(ticks[q],start[q],images[removal],period[q])[0] if i==2 else None
        err=loss(net,i,feat,target,acc,start[q],other,keep[removal].expand(len(q),4))
        opt.zero_grad(set_to_none=True)
        err.backward()
        norm=nn.utils.clip_grad_norm_(net.parameters(),1.)
        opt.step();sched.step()
        stash.append(q);sums.append(err.detach())
        if it%350==0 or it==count-1:
            stream.update(torch.stack(stash).cpu().numpy().tobytes());stash.clear()
            stats=float(torch.stack(sums).mean());sums.clear()
            heat=temp(device)
            log(f'Orchid {i} step {it} loss {stats:.6f} gradient {float(norm):.4f} temp {heat} elapsed {time.monotonic()-t0:.1f}')
            assert heat<81 and torch.isfinite(err) and torch.isfinite(norm)
    state=net.state_dict()
    assert all(torch.isfinite(t).all() for t in state.values())
    save(f'guided/net{i}',state)
    log(f'Orchid {i} sample {stream.hexdigest()} peak {torch.cuda.max_memory_reserved(device)}')

if __name__ == '__main__':
    fit(*map(int,sys.argv[1:]))
