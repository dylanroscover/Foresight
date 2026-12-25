"""Test stronger credit for exact matching in the stochastic training model."""
from verse_canon_net import expect,probabilities,Sway,torch
def penalty(logits,labels,index,part):
    calls=probabilities(logits,2)
    notes=torch.cat([labels[:,:,:,2],labels[:,:,-1:,3]],2).transpose(1,2)
    credit=expect(calls,notes)
    price=.32 if index==2 else .40
    strength=1.35 if index==0 else 4.05
    return strength*(part*(price*calls.sum(1)-credit)).mean()/logits.shape[1]
