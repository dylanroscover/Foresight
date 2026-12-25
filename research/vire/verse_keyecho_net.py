"""Recall how forecasts turned out after similar rhythms earlier in the current stream."""
from verse_verdict_net import Verdict,SHIFTS,cost,np,torch,nn

def layout():
    lead=np.array(SHIFTS)
    return lead[:,None,None]+13+np.arange(640).reshape(4,160)

class KeyEcho(Verdict):
    def __init__(self,i):
        super().__init__(1)
        self.register_buffer('keyecho',torch.tensor([i]))
        self.mode=i
        self.register_buffer('lags',torch.as_tensor(layout()),persistent=False)
        self.proj[0]=nn.Linear(102,32)

    def recall(self,p,d,j,start):
        # quantize only the search keys to reproduce nearest-neighbor ties on the host
        device=j.device
        row=j[:,None]+torch.arange(-928,-3,device=device)
        r=torch.round(4.*d[torch.maximum(start[:,None],row)])
        r=r*(row>=start[:,None])[:,:,None]
        norm=torch.nn.functional.pad(r.square().sum(-1).cumsum(1),(1,0))
        energy=norm[:,64:]-norm[:,:-64]
        frame=r.flatten(1).unfold(1,256,4)
        sim=torch.bmm(frame,frame[:,-1:, :].transpose(1,2)).squeeze(-1)
        dist=energy+energy[:,-1:]-2.*sim
        assert dist.shape==(len(j),862)
        gaps=self.lags
        d2=dist[:,861-gaps]
        if self.mode:
            # match the current and preceding issued group to earlier estimates at each candidate lag
            row=j[:,None]+torch.arange(-869,8,device=device)
            values=p[row.maximum(start[:,None])].flatten(-2)
            key=torch.round(4.*values)*(row>=start[:,None])[...,None]
            norm=torch.nn.functional.pad(key.square().sum(-1).cumsum(1),(1,0))
            energy=norm[:,16:]-norm[:,:-16]
            steps=key.flatten(1).unfold(1,320,20)
            inner=torch.bmm(steps,steps[:,-1:].transpose(1,2)).squeeze(-1)
            prediction=(energy+energy[:,-1:]-2.*inner)[:,861-gaps]*.75
            d2=.5*(d2+prediction) if self.mode==1 else prediction
        valid=gaps+67<=(j-start)[:,None,None,None]
        val,idx=d2.masked_fill(~valid,1.e6).min(-1)
        lag=gaps[None,:,:,0]+idx
        good=val<1.e6
        weight=(1.+val/128.).reciprocal()*good
        lead=torch.as_tensor(SHIFTS,device=device)
        taps=torch.arange(8,device=device)[:,None]+torch.arange(-2,3,device=device)
        t=j[:,None,None,None,None]-lag[:,None,:,:,None]+taps[None,:,None,None,:]
        seen=t+lead[None,None,:,None,None]
        seen=torch.where(good[:,None,:,:,None],seen,start[:,None,None,None,None])
        pred=torch.where(good[:,None,:,:,None],t,start[:,None,None,None,None])
        a=d[seen]
        b=p[pred,torch.arange(5,device=device)[:,None,None]]
        mature=good[:,None,:,:,None,None]
        hist=torch.cat([a,b],-2)*mature
        flags=torch.stack([good.float(),weight],-1)[:,None,:,:,:,None]
        f=torch.cat([hist,flags.expand(-1,8,-1,-1,-1,4)],-2)
        return f.permute(0,1,2,5,3,4).flatten(-2)

    def features(self,p,d,j,start):
        return torch.cat([super().features(p,d,j,start),self.recall(p,d,j,start)],-1)
