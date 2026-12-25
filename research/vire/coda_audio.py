"""Short spectra measure the noisy and pitched components of coincident attacks."""
import numpy as np
class CodaAudio:
    def __init__(self,rate):
        self.win=np.hanning(rate//100).astype('f')*(44100./rate)
    def detail(self,x):
        v=abs(np.fft.rfft(x.reshape(-1,len(self.win))*self.win))[:,1:201].reshape(-1,20,10)
        avg=v.mean(2)
        power=np.sqrt((v*v).mean(2))
        diffuse=avg/(power+.0006)
        # neighboring groups share a noise estimate, leaving a separate feature for each band
        flat=diffuse.reshape(-1,10,2).mean(2)
        peaks=power.reshape(-1,2,10).max(2)
        return np.concatenate([26*np.log1p(18*power),flat*168.,26*np.log1p(18*peaks)],axis=1).round().clip(0,255).astype('u1').reshape(-1,64)
