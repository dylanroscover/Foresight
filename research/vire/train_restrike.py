"""Compare more verified full mixes against matching extra optimization and paired training."""
from reed_net import Reed,torch,F,np
from shared import log,temp,save
import time,subprocess,sys,concurrent.futures,copy
from orbit_net import Orbit,PAST,STEP,SHIFTS
from pathlib import Path
import hashlib
def mixed(details,ix,labels,begin,dry,valid):
    idx=ix-3
    active=idx>=begin
    dry_only=(idx>=dry)&~active
    target=labels[(idx-begin).clamp(0,len(labels)-1)].long()*active
    hot=target>0
    pitch=-details[:,:,8:56].log_softmax(-1).gather(2,(target-1).clamp_min(0).unsqueeze(2)).squeeze(2)
    present=F.binary_cross_entropy_with_logits(details[:,:,4],hot.float(),reduction='none')
    mass=valid.squeeze(2)*(active.float()+.23*dry_only)
    return ((.022*pitch*hot+.036*present)*mass).sum()/mass.sum().clamp_min(1)

def objective(logits,notes,kernel):
    # each synthetic strike occurs in exactly one of the aligned performances
    onset=notes[:,:,3:4]+notes[:,:,4:6]
    target=F.conv1d(onset.transpose(1,2),kernel[:2],padding=2,groups=2).clamp_max(1.)
    attacks=notes[:,37:-3,4:6].transpose(1,2)
    target=target[:,:,37:-3]
    bass=logits[...,3]
    direct=F.binary_cross_entropy_with_logits(bass,target,reduction='none')*(1.+1.4*target)
    # a shifted false response on the held note should not satisfy the comparison
    center=bass[:,:,2:-2]
    rival=F.max_pool1d(bass.flip(1),5,1)
    pick=attacks[:,:,2:-2]
    margin=F.softplus(1.8+rival-center)
    pair=(pick*margin).sum()/pick.sum().clamp_min(8.)
    return direct.mean(),pair

def extra_loss(details,idx,states,valid,target,mode):
    # score the state three hops back, the same delay used by the attack labels
    index=idx-3
    good=(valid.squeeze(2)&(index>=0)&(index<len(states)))
    total=good.sum().clamp_min(1)
    value=states[index.clamp(0,len(states)-1)].float()
    key=value[:,:,:48]
    on=value[:,:,48]
    assert key.shape[-1]==48
    pitch=-(key*F.log_softmax(details[:,:,8:56],dim=-1)).sum(-1)
    group=F.binary_cross_entropy_with_logits(details[:,:,4:8],value[:,:,48:52],reduction='none')
    out=((.024*pitch+.072*group.mean(2))*good).sum()/total
    if mode==2:
        # extra bass attacks during a held note often coincide with another instrument
        near=F.max_pool1d(value[:,:,53].unsqueeze(1),5,1,2).squeeze(1)
        genuine=target[:,:,3]
        empty=F.max_pool1d(genuine.unsqueeze(1),9,1,4).squeeze(1)==0
        attack=details[:,:,3]
        false=F.softplus(attack)*attack.detach().sigmoid()
        miss=F.softplus(-attack)*(1.-attack.detach().sigmoid())
        error=empty*(near+.16*on)*false+(genuine==1.)*miss
        out+=.85*(error*good).sum()/total
    return out if mode else out*0.

def fit(i):
    torch.cuda.set_device(i)
    torch.set_num_threads(1)
    torch.manual_seed(590861)
    torch.set_float32_matmul_precision('high')
    start=time.monotonic()
    listener=Reed().cuda()
    clock=Orbit().cuda().eval().requires_grad_(False)
    for m,p in [(listener,'listener.npz'),(clock,'clock.npz')]:
        with np.load(p) as f:m.load_state_dict({k:torch.from_numpy(v) for k,v in f.items()})
    teacher=copy.deepcopy(listener).eval().requires_grad_(False)
    def traces(file):
        with np.load(file) as f:
            n=f['n'] if 'n' in f.files else f['length']
            u=torch.as_tensor(f['x'],device='cuda')
            y=torch.as_tensor(f['y'][:,:4],device='cuda')
        if file.endswith('human.npz'):
            with np.load('../arc1220j/quiet.npz') as z:
                np.testing.assert_array_equal(n,z['n'])
                y[:,:3]=torch.maximum(y[:,:3],torch.as_tensor(z['velocity']>0,device='cuda').to(y.dtype))
        assert int(n.sum())==len(u)==len(y) and int(n.min())>230
        return u,y,n
    datasets=[traces('../arc1219ay/training.npz'),traces('../arc1219aw/examples.npz'),traces('../arc1220a/human.npz')]
    with np.load('../arc1220l/long.npz') as f:
        raw=torch.as_tensor(f['x'],device='cuda')
        bass=torch.as_tensor(f['bass'],device='cuda')
        rows=f['source']
    human=datasets[-1]
    starts=human[2].cumsum()-human[2]
    starts_h=starts.copy()
    width=human[2][rows]
    assert len(bass)==len(raw)==int(width.sum())
    assert len(set(rows))==len(rows)
    true=torch.cat([human[1][z:z+w] for z,w in zip(starts[rows],width)])
    assert len(true)==len(raw) and not true[:,3].any()
    true[:,3]=bass
    datasets.append((raw,true,width))
    extra=traces('../arc1220ab/more.npz')
    assert extra[0].shape[1]==256 and len(extra[2])==59
    log(f'Additional verified mixes {len(extra[2])} with {int(extra[2].sum())} hops')
    if len(extra[2])==59:
        datasets[0]=tuple(f((a,b)) for a,b,f in zip(datasets[0],extra,(torch.cat,torch.cat,np.concatenate)))
    with np.load('../arc1220ap/keys.npz') as z,np.load('../arc1219ay/training.npz') as a,np.load('../arc1220ab/more.npz') as b:
        original=np.concatenate((a['y'],b['y']))
        assert hashlib.sha256(original).hexdigest()==str(z['digest'])
        np.testing.assert_array_equal(z['n'],datasets[0][2])
        keys=np.unpackbits(z['packed'],axis=1)[:,:54]
        assert len(keys)==len(original)==798589 and np.all(keys[:,:48].sum(1)==keys[:,48])
        assert np.all(keys[original[:,3]>0,48]==1)
        states=torch.as_tensor(keys,device='cuda')
        log(f'Restrike {i} keys {len(keys)} active {keys[:,48].sum()}')
    q=torch.cat([r[0] for r in datasets])
    y=torch.cat([r[1] for r in datasets]).float()
    with np.load('../arc1220at/nominal.npz') as z:
        assert hashlib.sha256(Path('../arc1220l/long.npz').read_bytes()).hexdigest()==str(z['digest'])
        np.testing.assert_array_equal(rows,z['source'])
        annotation=torch.as_tensor(z['keys'],device='cuda')
        assert torch.equal(annotation[:,1],true[:,3]) and len(annotation)==len(true)
        sample_pitch=annotation[:,0].contiguous()
    dry_start=len(datasets[0][0])+len(datasets[1][0])
    backing_start=dry_start+len(human[0])
    assert len(q)==backing_start+len(sample_pitch)
    with np.load('repeat.npz') as z:
        assert z['x'].shape==(2,385950,256) and z['x'].dtype==np.uint8
        assert z['y'].shape==(385950,6) and z['y'].dtype==np.uint8
        assert len(z['n'])==75 and sum(z['n'])==len(z['y']) and int(z['n'].min())>576
        assert len(set(z['ids']))==75 and max(map(int,z['ids']))<=800
        np.testing.assert_array_equal(z['y'].sum(0),[9483,5952,15445,3660,1797,1863])
        late=torch.as_tensor(z['x'],device='cuda')
        late_notes=torch.as_tensor(z['y'],device='cuda',dtype=torch.float32)
        sizes=torch.as_tensor(z['n'],device='cuda',dtype=torch.long)
        origin=sizes.cumsum(0)-sizes
    counts=[len(r[2]) for r in datasets]
    assert counts==[111,87,577,len(rows)]
    log(f'Restrike {i} training streams {counts}, {len(y)} total hops')
    n=torch.as_tensor(np.concatenate([r[2] for r in datasets]),device='cuda')
    starts=n.cumsum(0)-n
    mix=[.38,.27,.18,.17]
    mass=torch.cat([torch.as_tensor(r[2]**.6,device='cuda',dtype=torch.float32)*w/float((r[2]**.6).sum()) for w,r in zip(mix,datasets)])
    cdf=mass.cumsum(0)

    steps,batch,width=2900,14,1040
    opt=torch.optim.AdamW(listener.parameters(),weight_decay=.022,fused=True)
    sched=torch.optim.lr_scheduler.OneCycleLR(opt,.00010,steps,pct_start=.12)
    frame=torch.arange(width,device='cuda')
    history=torch.arange(1-PAST,1,device='cuda')
    delta=torch.as_tensor(SHIFTS,device='cuda')[:,None]+torch.arange(STEP,device='cuda')[None]-3
    offset=torch.arange(-2,3,device='cuda')
    profile=torch.tensor([.21,.7,1.,.7,.21],device='cuda')[:,None]
    kernel=torch.tensor([.1,.55,1.,.55,.1],device='cuda').expand(4,1,5)
    pen=torch.tensor([1.,1.15,1.,1.55],device='cuda')
    band=torch.ones(256,device='cuda')
    band[148:158]=0
    band[180:190]=0
    def rnd(*a):return torch.rand(*a,device='cuda')
    col=torch.arange(batch,device='cuda')[:,None,None]
    def load(path,*keys):
        with np.load(path+'.npz') as f:return [torch.as_tensor(f[k],device='cuda') for k in keys]
    pairs,py=load('../arc1220f/paired','x','y')
    bass,by=load('../arc1220h/octaves','x','y')
    twins,sw=load('../arc1220o/swap','x','y')
    strums,rows=load('../arc1220u/strum','x','idx')
    assert len(bass)==288 and len(pairs)==368 and len(strums)==352 and len(twins)==478
    assert torch.equal(sw[:,0,:,6],sw[:,1,:,3])
    dry=human[1].float()
    index=torch.as_tensor(starts_h,device='cuda')[rows[:,0]]+rows[:,1]
    idx=torch.arange(448,device='cuda')[None]
    quiet,limits=load('../arc1220j/quiet','pairs','n')
    assert torch.equal(limits,torch.as_tensor(human[2],device='cuda'))
    py=dry[quiet[:,None]+idx][:,:,:3]
    sy=dry[index[:,None]+idx][:,:,:3]
    positive=torch.cat((F.pad(py,(0,1)),F.pad(sy,(0,1)),by[:,:,[0,1,2,3]].float(),sw[:,1,:,:4].float()))
    bank=torch.cat((pairs,strums,bass,twins))
    assert bank.shape[:3]==(len(positive),2,448)
    mask=torch.tensor([[1.,1.,1.,0.],[1.,1.,1.,0.],[0.,0.,0.,1.],[0.,0.,0.,1.]],device='cuda').repeat_interleave(3,dim=0)
    scale=torch.tensor([368,352,288,478],device='cuda')[:,None]
    bank_start=F.pad(scale.cumsum(0)[:-1],(0,0,1,0))
    def paired_loss():
        choose=(bank_start+(rnd(4,3)*scale).long()).flatten()
        both=bank[choose].float()
        jitter=torch.randn(len(both),1,1,1,device='cuda')*8.
        both=26.*torch.log1p(torch.expm1(both/26)*torch.exp(jitter*band/26))
        both=both.round().clamp_(0,255)
        with torch.autocast('cuda',dtype=torch.bfloat16):result=listener(both.flatten(0,1))[:,40:,:4]
        mute,play=result[::2],result[1::2]
        ideal=F.conv1d(positive[choose].transpose(1,2),kernel,padding=2,groups=4).clamp_max(1.)
        ideal=ideal[:,:,37:-3].transpose(1,2)
        positive_loss=F.binary_cross_entropy_with_logits(play,ideal,reduction='none')
        suppress=F.softplus(mute)
        separation=F.softplus(3.+mute-play)
        weight=mask[:,None,:]
        denom=weight.sum()*play.size(1)
        return ((suppress+positive_loss*(1.+ideal)+.45*ideal*separation)*weight).sum()/denom
    generator=torch.Generator(device='cuda').manual_seed(48292)
    def tail():
        row=torch.randint(len(sizes),(8,1),device='cuda',generator=generator)
        shift=(torch.rand(8,1,device='cuda',generator=generator)*(sizes[row]-575)).long()
        pos=origin[row]+shift+torch.arange(576,device='cuda')
        waves=late[:,pos].transpose(0,1).float()
        gain=torch.randn(8,1,1,1,device='cuda',generator=generator)*7.
        waves=26.*torch.log1p(torch.expm1(waves/26.)*torch.exp(gain*band/26.))
        with torch.autocast('cuda',dtype=torch.bfloat16):result=listener(waves.round().clamp_(0,255).flatten(0,1))[:,40:,:4]
        return objective(result.reshape(8,2,536,4),late_notes[pos],kernel)
    for step in range(steps):
        ids=torch.searchsorted(cdf,rnd(batch,1)*cdf[-1]).clamp_max(len(n)-1)
        # use true starts as well as internal windows preceded by a warmup
        begin=(rnd(batch,1)*(n[ids]-width-215).clamp_min(0)).long()
        begin=torch.where(rnd(batch,1)<.22,0,begin)
        use=(n[ids]-begin).clamp_max(width)
        ix=starts[ids]+begin+torch.minimum(frame,use-1)
        src=q[ix].float()
        eq=F.interpolate(torch.randn(batch,1,12,device='cuda'),256,mode='linear',align_corners=False)
        mult=torch.exp((torch.randn(batch,1,1,device='cuda')*7.+eq*3.4)*band/26)
        src=26*torch.log1p(torch.expm1(src/26)*mult)
        src=torch.where(rnd(batch,1,256)>.017,src.round().clamp_(0,255),72.)
        with torch.no_grad(),torch.autocast('cuda',dtype=torch.bfloat16):soft=teacher(src)[:,:,:4]
        with torch.autocast('cuda',dtype=torch.bfloat16):details=listener(src)
        out=details[:,:,:4]
        target=F.conv1d(y[ix].transpose(1,2),kernel,padding=2,groups=4).clamp_max(1.)
        target=F.pad(target,(3,0))[:,:,:width].transpose(1,2)
        valid=((frame>=40)&(frame<use))[:,:,None]
        bce=F.binary_cross_entropy_with_logits(out,target,reduction='none')
        keep=F.binary_cross_entropy_with_logits(out,soft.sigmoid(),reduction='none')
        loss=((bce*(1.+target)*pen+.70*keep)*valid).sum()/(4*valid.sum())
        # only the labels come from the future. all four clock reads end at the chosen hop
        last=torch.minimum(n[ids]-begin-216,use-1)
        early=torch.minimum(last//2,torch.where(begin==0,60,200))
        t=early+(rnd(batch,4)*(last-early+1)).long()
        h=t[:,:,None]+history
        heard=out.sigmoid()[col,h.clamp_min(0)]*(h>=0)[:,:,:,None]
        signal=heard.reshape(-1,PAST,4).transpose(1,2).contiguous()
        pred=clock(signal)
        center=starts[ids]+begin+t
        music=y[center.reshape(-1,1,1,1)+delta[:,:,None]+offset]
        truth=(music*profile).amax(-2).transpose(1,2)
        err=F.binary_cross_entropy_with_logits(pred,truth,reduction='none')
        score=(err*(1.+1.7*truth)*pen).mean()
        negative=paired_loss()
        keyloss=extra_loss(details,ix,states,valid,target,1)
        keyloss+=mixed(details,ix,sample_pitch,backing_start,dry_start,valid)

        loss+=.54*score+.055*negative+keyloss
        if i:
            direct,consistent=tail()
            loss+=.105*direct+(.0065*consistent if i==1 else 0.)
        else:direct=consistent=loss.detach()*0.
        opt.zero_grad(set_to_none=True)
        loss.backward()
        norm=torch.nn.utils.clip_grad_norm_(listener.parameters(),1.)
        opt.step()
        sched.step()
        if step%300==0:
            heat=temp(i)
            log(f'Restrike {i} step {step} detector {loss.item():.6f} keys {keyloss.item():.6f} views {direct.item():.5f} paired {consistent.item():.5f} forecast {score.item():.6f} norm {norm.item():.5f} heat {heat} elapsed {time.monotonic()-start:.1f}')
            assert heat<80 and torch.isfinite(loss+norm+score)
    assert all(torch.isfinite(p).all() for p in listener.parameters())
    save(f'guided/net{i}',listener.state_dict())
    log(f'Restrike {i} complete in {time.monotonic()-start:.1f}s')

if __name__ == '__main__':
    fit(*map(int,sys.argv[1:]))
