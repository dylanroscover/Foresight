"""Expose the same causal hi-hat revision used by HatMemory during supervised training."""
from verse_refrain_net import Refrain,cost,torch,np,nn
from verse_hatshift_net import Shift

class Input(nn.Module):
    def __init__(self,base,i,state):
        super().__init__()
        self.base=base
        self.strength=(0.,1.,.5)[i]
        self.ear=Shift(1)
        assert state['variant'].item()==1
        self.ear.load_state_dict({k:torch.from_numpy(v) for k,v in state.items()})

    def forward(self,x):
        q=self.base(x)
        if self.strength==0.:return q
        update=self.ear.adjust(q,x)
        if self.strength==1.:return update
        return torch.lerp(q,update,self.strength)

class Passage(Refrain):
    def __init__(self,i):
        super().__init__(1)
        self.register_buffer('training_ear',torch.tensor([i]))
        self.gate[:,:,3]=0.
