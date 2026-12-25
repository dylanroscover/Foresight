"""Exact expected number of matches under a stochastic training surrogate on the 20 ms grid."""
import math
from verse_sway_net import Sway,torch,F

def probabilities(logits,index):
    center=logits[:,2:-1]
    active=((center-math.log(.56/.44))/.38).sigmoid()
    if index==1:
        # give nearly flat or slightly mistimed peaks a gradient too
        for neighbor in (logits[:,:-3],logits[:,1:-2],logits[:,3:]):
            active=active*((center-neighbor)/.15).sigmoid()
    else:
        s=logits.detach().sigmoid()
        c=s[:,2:-1]
        active=active*((c>=s[:,:-3])&(c>s[:,1:-2])&(c>=s[:,3:]))
    return active

def expect(fire,notes):
    # probability that at least j notes have already been consumed or expired
    assert notes.shape[1]==fire.shape[1]+4
    tally=F.pad((notes>0).transpose(0,1).cumsum(0,dtype=torch.int32),(0,0,0,0,0,0,1,0))
    lo,hi=tally[:-5],tally[5:]
    j=torch.arange(notes.shape[1]+1,device=fire.device,dtype=torch.int32)
    lower=j<=lo[...,None]
    valid=(j>lo[...,None])&(j<=hi[...,None])
    cdf=fire.new_zeros((*fire[:,0].shape,len(j)))
    total=fire[:,0]*0.
    for prob,floor,possible,end in zip(fire.unbind(1),lower.unbind(),valid.unbind(),hi.unbind()):
        cdf=torch.where(floor,1.,cdf)
        wait=1.-cdf.gather(-1,end[...,None].long()).squeeze(-1)
        total=total+prob*wait
        cdf=cdf+possible*prob[...,None]*(cdf.roll(1,-1)-cdf)
    return total

def risk(logits,labels,index,part):
    if index==0:return logits.new_zeros(())
    fire=probabilities(logits,index)
    notes=torch.cat((labels[:,:,:,2],labels[:,:,-1:,3]),dim=2).transpose(1,2)
    reward=expect(fire,notes)
    return (part*(.40*fire.sum(1)-reward)).mean()/logits.shape[1]
