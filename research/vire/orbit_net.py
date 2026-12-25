"""Predict the next eight rows using only the history up to the first row."""
import torch
from torch import nn
from torch.nn import functional as F
BARS=640
PAST=BARS+320
STEP=8
SHIFTS=(14,34,59,109,209)
class Orbit(nn.Module):
    def __init__(self):
        super().__init__()
        self.probe=nn.Sequential(nn.Linear(32,32),nn.SiLU(),nn.Linear(32,16))
        self.head=nn.Sequential(nn.Linear(24,32),nn.SiLU(),nn.Linear(32,16),nn.SiLU(),nn.Linear(16,1))
        a=torch.arange(BARS)
        shifts=torch.tensor(SHIFTS)
        self.register_buffer("allowed",a[None]>=shifts[:,None]+STEP-1,persistent=False)
        self.register_buffer("read",PAST-1+shifts[:,None,None]+torch.arange(STEP)[:,None]-a,persistent=False)
    def correlations(self,x):
        b,c,n=x.shape
        # frequency of repeated attacks, consistency between parts and shared dynamics
        v=x.pow(1.5)
        en=F.pad(v.square().cumsum(2),(1,0))
        cols=[]
        for w in (48,128,320):
            q=v[:,:,-(w+BARS-1):].unfold(2,w,1)
            r=(q @ v[:,:,-w:,None]).squeeze(-1).flip(2)
            s=(en[:,:,-BARS:]-en[:,:,-BARS-w:-w]).flip(2).clamp_min(0)
            def corr(k):
                y=r if k else r.sum(1,keepdim=True)
                z=s if k else s.sum(1,keepdim=True)
                return (y/((z*z[:,:,:1]).sqrt()+.43)).expand(-1,4,-1)
            p=corr(True)
            g=corr(False)
            cols.extend([p,g,(p-g).abs(),(p.roll(1,2)+p.roll(-1,2))*.5,(g.roll(1,2)+g.roll(-1,2))*.5])
        ix=torch.arange(BARS,device=x.device)
        for j in (10,11):
            a=cols[j]
            cols.extend([a[:,:,ix//2],a[:,:,(ix*2).clamp_max(BARS-1)]*(ix*2<BARS)])
        rec=x[:,:,-140:]
        height=rec.pow(3).sum(-1,keepdim=True)/(.25+rec.square().sum(-1,keepdim=True))
        rate=rec.mean(-1,keepdim=True)
        cols.extend([rate*5,height,rec.amax(-1,keepdim=True),rec[:,:,-32:].mean(-1,keepdim=True)*5])
        cols.extend([ix/BARS,torch.exp(-ix/70.),(ix<44).float(),(ix<90).float(),(ix<180).float()])
        cols.extend(torch.eye(4,device=x.device)[:,:,None].unbind(0))
        return torch.stack(torch.broadcast_tensors(*cols),dim=-1)
    def forward(self,x):
        # x shape [batch, four lanes, past]. No padded future rows may vote.
        feat=self.correlations(x)
        b=len(x)
        raw=self.probe(feat).float()
        logits=raw[:,:,:,:10].transpose(-1,-2).reshape(b,4,5,2,BARS)
        w=(logits*3.).masked_fill(~self.allowed[:,None,:],-1.e4).softmax(-1)
        v=x[:,:,self.read.clamp_max(PAST-1)]
        avg=lambda u:(w@u.transpose(-1,-2)).transpose(-1,-2)
        mu=avg(v)
        sharp=avg(v.square())
        broad=avg(.5*(F.pad(v[...,:-1],(1,0))+F.pad(v[...,1:],(0,1))))
        conf=w.square().sum(-1)
        summary=(w.mean(-2)@raw[:,:,:,10:])
        strength=torch.cat([conf,summary,feat[:,:,0,19:23][:,:,None,:].expand(-1,-1,5,-1)],-1)
        lane=torch.eye(4,device=x.device)[:,None,:].expand(b,-1,5,-1)
        lead=x.new_tensor([.02,.125,.25,.5,1.])[None,None,:,None].expand(b,4,-1,1)
        ctx=torch.cat([strength,lane,lead,lead.sqrt()],-1)[:,:,:,None,:].expand(-1,-1,-1,STEP,-1)
        y=self.head(torch.cat([mu,sharp,broad,ctx],-1))
        return y.squeeze(-1).permute(0,3,2,1).float()
