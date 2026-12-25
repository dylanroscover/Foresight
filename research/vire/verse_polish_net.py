"""Estimate the cleaned drum response four completed frames in the past."""
from reed_net import Reed,F,torch,nn,np
LAG=4
class Readout(nn.Module):
    def __init__(self,mode):
        super().__init__()
        self.register_buffer('mode',torch.tensor([mode]))
        self.project=nn.Sequential(nn.Linear(128*(1+LAG),96),nn.SiLU(),nn.Linear(96,48),nn.SiLU(),nn.Linear(48,3))
    def forward(self,v):
        return self.project(v.float()).float()

class Extract(Reed):
    def forward(self,x):
        a=(x.float()-72.)*.02
        slow=F.avg_pool1d(F.pad(a.transpose(1,2),(14,0),mode='replicate'),15,1).transpose(1,2)
        src=torch.cat((a,torch.diff(a,dim=1,prepend=a[:,:1]),a-slow),-1)
        v=self.enter(src)
        for i,layer in enumerate(self.layers):
            if i==2:early=layer.norm(v)
            v=layer(v)
        final=self.head[0](v)
        return self.head[1](final).float()[:,:,:4].sigmoid(),torch.cat((early,final),-1)

def masses(lengths,weights):
    sizes=np.asarray(lengths,dtype='i8')
    assert min(sizes)>LAG and len(weights)==len(sizes)
    eligible=np.repeat(np.cumsum(sizes),sizes)-np.arange(sizes.sum())>LAG
    p=np.repeat(np.asarray(weights)/(sizes-LAG),sizes)*eligible
    np.testing.assert_allclose(np.add.reduceat(p,sizes.cumsum()-sizes),weights,rtol=1.e-10,atol=1.e-12)
    return p
def windows(v):
    return v.unfold(0,1+LAG,1).transpose(1,2).flatten(1)
def painted(y):
    # at hop t the detector response is centered on the event at hop t-3
    k=y.new_tensor([.1,.55,1.,.55,.1],dtype=torch.float32).expand(3,1,5)
    z=F.conv1d(y.float().transpose(1,2),k,padding=2,groups=3).clamp_max(1.)
    return F.pad(z,(3,0))[:,:,:y.shape[1]].transpose(1,2)
def targets(mix,solo,event,mode,paired):
    if mode==0:return event
    if not paired:return event
    if mode==1:return .75*solo+.25*event
    return .75*mix+.25*event
