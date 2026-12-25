"""Higher-resolution analysis bands anchored to 44.1 kHz. Last band includes Nyquist."""
import numpy as np
def edges(rate):
    # Shifted geometric grid with one-bin separation in the low end.
    q=np.geomspace(20,1045,129)[:-1]-20
    x=np.round(q*44100/rate).astype(int)
    return np.maximum.accumulate(x-np.arange(128))+np.arange(128)
def detail(mono,rate=44100):
    a=np.pad(mono.astype('f'),(2048-rate//50,0))
    frames=np.lib.stride_tricks.sliding_window_view(a,2048)[::rate//50][:2500]
    fft=np.fft.rfft(frames*np.hanning(2048).astype('f'))
    mag=np.sqrt(np.add.reduceat(abs(fft)**2,edges(rate),axis=1))
    return np.clip(26*np.log1p(10*mag),0,255).round().astype('uint8')
