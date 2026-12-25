"""Compare four-bar histories with the sixteenth notes kept in their actual positions or pooled."""
from verse_tile_net import Tile,record,base_scores,history,Dance,Source,PAST,STEP,SHIFTS,torch,np,F,frozen,nn

def positions():
    beat=np.arange(10.,50.01,.25)
    shift=np.array(SHIFTS)[:,None,None,None]
    # begin each row at the same phase as the target, one or more four-beat cycles ago
    cycle=np.ceil((shift+STEP-1)/(4*beat))+np.arange(4)[:,None,None]
    gap=np.rint((cycle*4-np.arange(16)[:,None]*.25)*beat).astype('i8')
    # the eight outputs share a single issue time. mark unknown slots even on partial bars
    first=PAST+shift-gap
    first=np.where(first>PAST,-STEP,first)
    return first.transpose(0,2,1,3).copy()

class Staff(Tile):
    def __init__(self,i):
        super().__init__(1)
        self.variant=i
        self.register_buffer('staff_mode',torch.tensor([i]))
        pos=positions()[...,None,:]+np.arange(STEP)[:,None]
        self.register_buffer('staff_pos',torch.from_numpy(np.where((pos>0)&(pos<=PAST),pos,0)),persistent=False)
        self.slot=nn.Linear(20,20)
        self.line=nn.Linear(320,40)
        self.adjust[0]=nn.Linear(156,64)

    def initialize(self,src):
        state={k[5:]:torch.from_numpy(v) for k,v in src.items() if k.startswith('tile.')}
        assert state['kind'].item()==state['version'].item()==1
        state['adjust.0.weight']=F.pad(state['adjust.0.weight'],(0,40))
        missing,extra=self.load_state_dict(state,strict=False)
        assert not extra and set(missing)=={'staff_mode','slot.weight','slot.bias','line.weight','line.bias'}

    def lines(self,x,p):
        if self.variant==0:return x.new_zeros((len(x),5,8,16,20))
        obs=torch.cat([x,(x.amax(1,keepdim=True)>0.).float()],1)
        rows=F.pad(obs,(1,0))[:,:,self.staff_pos]
        z=(rows.reshape(len(x),-1,161)@p[:,:,None]).reshape(len(x),5,5,16,4,8)
        z=z.permute(0,2,5,3,4,1).flatten(-2)
        if self.variant==2:z=z.mean(-2,keepdim=True).expand_as(z)
        return z

    def forward(self,x,f,ctx,prior,seq,tempo):
        def tap(z):
            score=tempo(z)
            self.distribution=(score.squeeze(-1)*7.).softmax(1)
            return score
        v,info=self.votes(x,f,tap)
        a=self.image(v).flatten(-3)
        r=F.silu(self.patch(a[...,self.offsets])).flatten(-2)
        pattern=F.silu(self.pool(r))
        beats=self.lines(x,self.distribution)
        learned=F.silu(self.line(F.silu(self.slot(beats)).flatten(-2)))
        anchor=torch.cat((v[...,:4],v[...,6::5]),-1).permute(0,2,3,1,4).flatten(-2)
        scores=torch.cat([u.sigmoid().permute(0,2,3,1) for u in (prior,seq)],-1)
        more=torch.cat([anchor,scores,info[:,None,None].expand(-1,5,8,-1),pattern,learned],-1)
        change=self.adjust(torch.cat((ctx,v,more[:,None].expand(-1,4,-1,-1,-1)),-1))[...,0]
        out=seq+5.*torch.tanh(change/5.)
        low=torch.cat([prior[:,3:,:2],out[:,3:,2:]],2)
        return torch.cat([out[:,:3],low],1)
