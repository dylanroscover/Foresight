"""Learn how consecutive four-instrument sketches unfold, with a control that forgets after every sketch."""
from verse_flank_net import Source,history,record,torch,nn,F,np,PAST,SHIFTS,STEP
from verse_dance_net import Dance

def base_scores(base,x):
    bass=base(x).permute(0,3,2,1)[:,3:]
    return torch.cat((base.summary[1][:,:3],bass),1)

class Sequence(nn.Module):
    def __init__(self,i):
        super().__init__()
        self.index=i
        self.register_buffer('kind',torch.tensor([i]))
        self.rnn=nn.GRU(32,80,batch_first=True)
        self.preview=nn.Linear(80,32)
        self.suggest=nn.Sequential(nn.Linear(80,160),nn.SiLU(),nn.Linear(160,320))
        self.revise=nn.Sequential(nn.Linear(38,64),nn.SiLU(),nn.Linear(64,32),nn.SiLU(),nn.Linear(32,1))
        nn.init.zeros_(self.revise[-1].weight)
        nn.init.zeros_(self.revise[-1].bias)
    def encode(self,x):
        chunks=x[:,:,-256:].reshape(len(x),4,32,8).transpose(1,2).reshape(len(x),32,32)
        inputs=chunks if self.index else chunks.reshape(-1,1,32)
        y=self.rnn(inputs)[0].reshape(len(x),32,80)
        return y,chunks
    def forward(self,x,context,prior):
        states,truth=self.encode(x)
        features=self.suggest(states[:,-1]).reshape(len(x),1,5,8,8)
        all_parts=prior.sigmoid().permute(0,2,3,1)[:,None]
        age=(x.amax(1)>0.).float().mean(1)[:,None,None,None,None]
        own=prior.clamp(-8.,8.)[...,None]*.25
        q=torch.cat([context,*[v.expand(-1,4,5,8,-1) for v in (features,all_parts,age)],own],-1)
        delta=self.revise(q)[...,0]
        preview=self.preview(states[:,:-1]) if self.training else None
        return prior+5.*torch.tanh(delta/5.),preview,truth[:,1:]

def examples(q,y,start,pos,speed,past,center,offset):
    # at issue time corrections exist only for frames at least four hops old
    stamp=pos[:,None]+past*speed[:,None]
    lo=stamp.floor().long()
    hi=torch.minimum(lo+1,pos[:,None])
    def read(t):
        a=q[start[:,None]+t.clamp_min(0)].masked_fill((t<0)[:,:,None],0.)
        kit=torch.where((t<=pos[:,None]-4)[:,:,None],a[:,:,4:],a[:,:,:3])
        return torch.cat((kit,a[:,:,3:4]),2)
    signal=torch.lerp(read(lo),read(hi),(stamp-lo.float())[:,:,None]).transpose(1,2).contiguous()
    # interpolate the original five-point target at fractional training times
    point=center*speed[:,None,None]
    grid=point.round().long()[:,:,:,None]+offset
    d=(point[:,:,:,None]-grid).abs()/speed[:,None,None,None]
    profile=torch.where(d<1.,1.-.3*d,torch.where(d<2.,.70-.49*(d-1.),.21*(3.-d))).clamp_min(0.)
    target=y[(start+pos)[:,None,None,None]+grid,:4]
    truth=(target*profile[...,None]).amax(-2).transpose(1,2)
    return signal,truth

def auxiliary(pred,truth):
    return (F.binary_cross_entropy_with_logits(pred,truth,reduction='none')*(1.+truth)).mean()
