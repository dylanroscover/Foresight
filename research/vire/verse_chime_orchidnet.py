"""Shared spectral encoder. Separate the local observation from the average and strongest responses of four aligned earlier cycles."""
import torch,numpy as np
from torch import nn
from torch.nn import functional as F
def gather(q,origin,x,p,shift=0):
    # q is a group boundary. Revised detector available through q-4. New images have centers q-16 to q-9.
    row=torch.arange(5,device=q.device)
    delay=(p[:,None].long()*row+2)//4+(row>0).long()*shift
    r=q[:,None,None]-16-delay[:,:,None]+torch.arange(-5,13,device=q.device)
    valid=r>=origin[:,None,None]
    u=x[torch.where(valid,r,origin[:,None,None])].float()*valid[...,None]
    v=x[torch.maximum(origin[:,None,None],r-1),:32].float()*(r>origin[:,None,None])[...,None]
    return torch.cat([u[...,:32]/128.,(u[...,:32]-v)/32.,u[...,32:36]/127.],-1),valid,r[:,:,5:13]
class Quad(nn.Module):
    def __init__(self):
        super().__init__()
        self.color=nn.Linear(68,24)
        self.patch=nn.Linear(24*11,32)
        self.local=nn.Linear(32,4)
        self.power=nn.Linear(32,32)
        self.join=nn.Linear(96,32)
        self.out=nn.Linear(32,4)
    def merge(self,h,stack=True):
        current=h[:,0]
        other=h[:,1:]
        context=torch.cat([other.mean(1),other.amax(1)],-1)
        if not stack:context=context*0.
        return self.out(F.silu(self.join(torch.cat([current,context],-1))))
    def forward(self,u,v,stack=True):
        h=F.silu(self.color(u))*v[...,None]
        y=h.unfold(2,11,1).transpose(-1,-2).flatten(-2)
        y=F.silu(self.patch(y))*v[:,:,5:13,None]
        local=self.local(y)
        return self.merge(y,stack),local,self.power(y[:,0])
def loss(net,mode,g,y,power,org,other,keep):
    x,mask,r=g
    t=r[...,None]+torch.arange(-2,3,device=r.device)
    v=y[t.clamp_min(0)].float()*(t>=org[:,None,None,None])[...,None]
    ideal=torch.maximum(v[:,:,:,2],torch.maximum(.55*v[:,:,:,[1,3]].amax(-2),.10*v[:,:,:,[0,4]].amax(-2)))
    mid=ideal[:,0]
    bce=F.binary_cross_entropy_with_logits
    pred,local,energy=net(x,mask)
    danger=mid[:,:,[3,2,1,0]]
    weight=1.+.6*danger
    err=bce(pred,mid,weight=weight)+.19*bce(local,ideal)
    err=err+.05*bce(energy,power[r[:,0]].float().flatten(2)/255.)
    if mode:
        # In both controls a second view has no detector hints. Its reference is
        # identical in the ordinary control, and physically muted in the paired arm.
        z=x if mode==1 else other
        u=torch.cat([z[:,:,:,:64],torch.zeros_like(z[:,:,:,64:])],-1)
        a,b,_=net(u,mask)
        target=ideal if mode==1 else ideal*keep[:,None,None,:]
        term=bce(a,target[:,0])+.19*bce(b,target)
        err=err+.4*term
    return err
def test():
    torch.set_num_threads(1);torch.manual_seed(20191)
    x=torch.randint(0,128,(4000,36),dtype=torch.uint8)
    org=torch.tensor([0,0,0,450,1090,1251,3140])
    q=torch.tensor([16,24,364,466,1370,2715,3948])
    p=torch.randint(216,601,q.shape)
    net=Quad()
    a=gather(q,org,x,p)
    y=net(*a[:2])[0]
    assert y.shape==(7,8,4)
    for i in range(len(q)):
        j=int(org[i])
        crop=gather(q[i:i+1]-j,torch.tensor([0]),x[j:int(q[i]-3)],p[i:i+1])
        torch.testing.assert_close(y[i:i+1],net(*crop[:2])[0],rtol=.00001,atol=.000001)
    for i in range(3):
        net.zero_grad()
        loss(net,i,a,(x[:,:4]<6).int(),x[:,:32].view(-1,16,2),org,a[0]*.3,torch.tensor([[1.,1.,1.,0.]]).expand(len(q),4)).backward()
        assert all(torch.isfinite(k.grad).all() for k in net.parameters())
    print('ORCHID PREFIX VERIFIED')
if __name__=='__main__':test()
