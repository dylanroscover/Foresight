import numpy as np

def spectrum(a,rate):
    hop=rate//50
    assert rate in (44100,48000)
    a=np.pad(a,(2048-hop,0))
    w=np.lib.stride_tricks.sliding_window_view(a,2048)[::hop]
    bins=np.rint(np.geomspace(1,880,49)*44100/rate).astype(int)
    bins=np.maximum.accumulate(bins-np.arange(49))+np.arange(49)
    power=abs(np.fft.rfft(w*np.hanning(2048).astype('f')))**2
    bands=np.add.reduceat(power,bins,axis=1)[:,:48]
    return np.clip(28*np.log1p(np.sqrt(bands)*10),0,255).round().astype('uint8')
