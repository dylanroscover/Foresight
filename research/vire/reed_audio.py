"""Long, low-frequency view of completed audio, sampled at five hertz per bin."""
import numpy as np
class ReedAudio:
    def __init__(self,rate):
        self.hop=rate//50
        self.size=10*self.hop
        self.win=np.hanning(self.hop*6).astype('f')*(44100./rate*.4)
        self.hist=np.zeros(len(self.win),'f')
    def low(self,x):
        a=x.astype('f')*self.win
        v=abs(np.fft.rfft(a,n=self.size)[...,2:66])
        return np.clip(26*np.log1p(10*v),0,255).round().astype('u1')
    def push(self,frame):
        self.hist[:-self.hop]=self.hist[self.hop:]
        self.hist[-self.hop:]=frame
        return self.low(self.hist)
