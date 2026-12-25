"""Shared causal detector with optional supervision for bass pitch and instrument family."""
from arc_focusnet import Residual,torch,np,F,nn
class Reed(nn.Module):
    def __init__(self):
        super().__init__()
        self.enter=nn.Linear(768,64)
        self.layers=nn.Sequential(*(Residual(64,d) for d in [1,1,2,4,8,16,32,1,2]))
        self.head=nn.Sequential(nn.LayerNorm(64),nn.Linear(64,64))
    def forward(self,x):
        a=(x.float()-72.)*.02
        slow=F.avg_pool1d(F.pad(a.transpose(1,2),(14,0),mode='replicate'),15,1).transpose(1,2)
        src=torch.cat((a,torch.diff(a,dim=1,prepend=a[:,:1]),a-slow),-1)
        return self.head(self.layers(self.enter(src))).float()
