"""CPU only, batch one. Keep all nonzero Sway timing weights and every Staff vote.
Trace a fixed window once. Fold constant addresses, keep measurement-dependent tensors live."""
from verse_chime_prismrecovercompiled import Engine,start,np,torch,sys
from verse_sequence_net import base_scores
from verse_sway_net import select,F
import types,time,warnings
def read(self,x,p):
    index,w=select(p)
    use=w.flatten()>0
    # Keep every nonzero tempo. No division is needed for an empty selection.
    idx=index.flatten()[use]
    weight=w.flatten()[use]
    mat=torch.cat((x,(x.amax(1,True)>0.).float()),1)
    obs=F.pad(mat,(1,0)).transpose(1,2).contiguous().reshape(961,5)
    taps=self.access.index_select(0,idx).reshape(-1)
    table=obs.index_select(0,taps).reshape(-1,38400)
    y=(weight@table).reshape(1,5,8,16,4,3,5)
    return y.transpose(-2,-3).flatten(-2)
def votes(self,x,f,tempo):
    age=(x.amax(1)>0.).float().mean(1,keepdim=True)
    g=torch.stack([f[:,0,:,1],f[:,0,:,6],f[:,0,:,11],f[:,:,:,10].amax(1)],-1)
    curve=F.pad(g,(0,0,0,1))[:,self.fit].flatten(2)
    period=self.beat[None]
    z=torch.cat([curve,period[...,None],age.expand_as(period)[...,None]],-1)
    p=(tempo(z).squeeze(-1)*7.).softmax(1)
    info=torch.cat([age,(p*period).sum(1,True),p.amax(1,True),p.square().sum(1,True)],-1)
    buf=F.pad(x,(1,0)).reshape(4,961)
    r=buf.gather(1,self.pos.reshape(1,-1).expand(4,-1))
    v=(r.reshape(1,-1,161)@p[:,:,None]).reshape(1,4,5,24,8).transpose(3,4)
    return v,info
class Core(torch.nn.Module):
    def __init__(self,r):
        super().__init__()
        self.clock,self.staff,self.sequence,self.tempo=r._clock,r._staff,r._sequence,r._tempo
    def forward(self,x):
        prior=base_scores(self.clock,x)
        context=self.clock.summary[0]
        seq=self.sequence(x,context,prior)[0]
        logits=self.staff(x,self.clock.parts[0],context,prior,seq,self.tempo)
        return logits.permute(0,3,2,1).sigmoid()[0]
@torch.inference_mode()
def build(engine):
    import copy
    net=Core(engine.net)
    # Only change the local wrapper in this single-use child.
    assert net.staff.index==1 and engine.batch==1
    net.staff=copy.deepcopy(net.staff)
    net.staff.read=types.MethodType(read,net.staff)
    net.staff.votes=types.MethodType(votes,net.staff)
    net.eval()
    with warnings.catch_warnings():
        warnings.simplefilter("ignore",torch.jit.TracerWarning)
        return torch.jit.freeze(torch.jit.trace(net,engine.batchwin,strict=False,check_trace=False))
@torch.inference_mode()
def check():
    start();e=Engine()
    x=torch.rand((75,1,4,960),generator=torch.Generator().manual_seed(42))
    x[:6]=0
    for j in range(6,56):
        x[j]*=x[j]>(.99-.02*(j-6))
    orig=Core(e.net).eval()
    truth=torch.stack([orig(w) for w in x])
    fast=build(e)
    for t in [1,2,3,4]:
        torch.set_num_threads(t);z=[];times=[]
        for y in x:
            begin=time.perf_counter()
            z.append(fast(y))
            times.append(time.perf_counter()-begin)
        alt=torch.stack(z)
        print(t,np.percentile(times[5:],[50,95,100])*1000,'error',float((alt-truth).abs().max()),flush=True)
        torch.testing.assert_close(truth,alt,atol=5.e-6,rtol=0.)
    print('SPARSE CHECKED')
if __name__=='__main__':check()
