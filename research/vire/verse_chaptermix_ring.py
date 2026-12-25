"""Causal bass-rest check. Reset with the listener whenever the input restarts."""
class RestMeter:
    def __init__(self,rate):
        self.n=0
        self.last=None
        self.stop=False
        self.gaps=[]
        self.peaks=np.zeros(8,'f')
        self.power=np.zeros(624,'f')
        self.window=np.hanning(256)
        self.sound=np.zeros(256,'d')
        self.edges=np.linspace(0,rate//50,43)
        self.samples=np.arange(rate//50+1)
    def update(self,hop,bass):
        n=self.n
        previous=self.stop
        w=self.peaks[:5]
        if n>=8 and w[2]>=np.float32(.30) and w.argmax()==2:
            if self.last is not None:
                self.gaps.append(n-6-self.last)
                self.gaps=self.gaps[-24:]
            self.last=n-6
        if n%8==0:
            self.stop=False
            if len(self.gaps)>=4 and n>=224:
                limit=sorted(self.gaps)[int(np.ceil(.85*len(self.gaps)))-1]
                if n-6-self.last>=max(24,1.25*limit):
                    old=self.power[-min(n,624):-24]
                    before=np.sort(old)[-1-len(old)//4]
                    now=np.sort(self.power[-24:])[17]
                    self.stop=bool(before>np.float32(1.e-6) and now<np.float32(.35)*before)
        self.peaks[:-1]=self.peaks[1:]
        self.peaks[-1]=bass
        self.sound[:-42]=self.sound[42:]
        if hop.size==882:
            self.sound[-42:]=hop.reshape(42,21).mean(1,dtype='d')
        else:
            cs=np.empty(hop.size+1,'d')
            cs[0]=0
            hop.ravel().cumsum(dtype='d',out=cs[1:])
            self.sound[-42:]=np.diff(np.interp(self.edges,self.samples,cs))*(42./hop.size)
        self.power[:-1]=self.power[1:]
        self.power[-1]=abs(np.fft.rfft(self.sound*self.window))[4:21].max()
        self.n=n+1
        return previous
