"""Treat the four previous four-beat returns as rows and nearby sixteenth notes as columns."""
from verse_subdiv_net import Subdiv,record,base_scores,history,Dance,Source,PAST,STEP,SHIFTS,torch,np,F,frozen,nn

def patches():
    grid=np.arange(4*5*4).reshape(4,5,4)
    # each of six valid 3x3 neighborhoods sees the same four channels
    return np.stack([grid[r:r+3,c:c+3].flatten() for r in range(2) for c in range(3)])

class Tile(Subdiv):
    def __init__(self,mode):
        super().__init__(1)
        self.mode=mode
        self.register_buffer('version',torch.tensor([mode]))
        self.register_buffer('offsets',torch.as_tensor(patches()),persistent=False)
        self.patch=nn.Linear(36,16)
        self.pool=nn.Linear(96,24)
        self.adjust[0]=nn.Linear(116,64)

    def initialize(self,src):
        state={k[7:]:torch.from_numpy(v) for k,v in src.items() if k.startswith('subdiv.')}
        assert state['kind'].item()==1
        state['adjust.0.weight']=F.pad(state['adjust.0.weight'],(0,24))
        missing,extra=self.load_state_dict(state,strict=False)
        assert not extra and set(missing)=={'version','patch.weight','patch.bias','pool.weight','pool.bias'}

    def image(self,v):
        a=v[...,4:].permute(0,2,3,4,1).reshape(len(v),5,8,4,5,4)
        if self.mode==0:a=torch.zeros_like(a)
        if self.mode==2:a=a[...,2:3,:].expand_as(a)
        return a

    def forward(self,x,f,ctx,prior,seq,tempo):
        v,info=self.votes(x,f,tempo)
        a=self.image(v).flatten(-3)
        r=F.silu(self.patch(a[...,self.offsets])).flatten(-2)
        pattern=F.silu(self.pool(r))
        anchor=torch.cat((v[...,:4],v[...,6::5]),-1).permute(0,2,3,1,4).flatten(-2)
        scores=torch.cat([u.sigmoid().permute(0,2,3,1) for u in (prior,seq)],-1)
        more=torch.cat([anchor,scores,info[:,None,None].expand(-1,5,8,-1),pattern],-1)
        change=self.adjust(torch.cat((ctx,v,more[:,None].expand(-1,4,-1,-1,-1)),-1))[...,0]
        out=seq+5.*torch.tanh(change/5.)
        low=torch.cat([prior[:,3:,:2],out[:,3:,2:]],2)
        return torch.cat([out[:,:3],low],1)
