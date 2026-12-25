"""Read earlier and later strikes within a sixteenth note at the most likely tempos."""
from verse_staff_net import Staff,nn,F,torch,PAST

def select(p):
    # no more than 23 periods have positive weight. fade out if none is confident
    value,index=p.topk(24,dim=-1,sorted=False)
    weight=(value-1./24).relu()
    return index,weight/weight.sum(-1,True).clamp_min(.25)

class Sway(Staff):
    def __init__(self,i):
        super().__init__(1)
        self.register_buffer('sway',torch.tensor([i]))
        self.style=i
        self.slot=nn.Linear(60,20)
        q=self.staff_pos.permute(4,0,3,1,2).contiguous()
        taps=q[...,None]+torch.tensor([0,-2,2])
        self.register_buffer('access',torch.where((q[...,None]>0)&(taps>0)&(taps<=PAST),taps,0),persistent=False)

    def initialize(self,state):
        state=dict(state)
        assert state['staff_mode'].item()==1
        state['slot.weight']=F.pad(state['slot.weight'],(0,40))
        state['sway']=self.sway
        self.load_state_dict(state)

    def read(self,x,p):
        index,w=select(p)
        mat=torch.cat((x,(x.amax(1,True)>0.).float()),1)
        obs=F.pad(mat,(1,0)).transpose(1,2).contiguous()
        taps=self.access[index]
        batch=torch.arange(len(x),device=x.device)[:,None]
        table=obs[batch,taps.flatten(1)].reshape(len(x),24,-1)
        y=(w[:,None]@table).reshape(len(x),5,8,16,4,3,5)
        return y.transpose(-2,-3).flatten(-2)

    def lines(self,x,p):
        a=self.read(x,p)
        if self.style==0:a=torch.cat([a[...,:1,:],torch.zeros_like(a[...,1:,:])],-2)
        if self.style==2:
            mean=a[...,1:,:].mean(-2,True)
            a=torch.cat([a[...,:1,:],mean,mean],-2)
        return a.flatten(-2)
