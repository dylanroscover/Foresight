"""One neural refresh per eight ticks, each using one window, no track metadata. Local pipes carry time-ordered arrays only."""
import os,sys
os.environ.update(OMP_NUM_THREADS='1',OPENBLAS_NUM_THREADS='1',MKL_NUM_THREADS='1',CUDA_VISIBLE_DEVICES='-1')
import time
import torch
import numpy as np
from verse_scorelab_listener import Listener
from verse_chapter_ring import ChapterHistory
from verse_keyecho_ring import KeyEchoHistory
def start():
    global listener
    listener=Listener()
class Engine:
    def __init__(self,batch=1):
        self.batch=batch
        self.reset()
    def reset(self):
        self.net=listener
        self.key=KeyEchoHistory(self.net._key)
        self.chapter=ChapterHistory(self.net._chapter)
        self.buf=np.zeros((943,12),'f')
        self.batchwin=torch.zeros(self.batch,4,960)
    @torch.inference_mode()
    def step(self,c):
        # Input row j = direct[j], revised[j-4], historical[j-17]. No other observations are available.
        v=self.buf
        v[:-8]=v[8:].copy()
        v[-8:]=c
        self.batchwin[0]=torch.from_numpy(np.concatenate([v[:,8:12],v[-13:,4:8],v[-4:,:4]],axis=0).T)
        r=self.net;w=self.batchwin
        pred=self.fast(w).numpy()
        old=v[-8:,4:8].copy()
        p=pred.copy()
        p[:,:,:3]=self.key.apply(pred,old)[:,:,:3]
        return np.ascontiguousarray(self.chapter.apply(p,old),dtype='f')
def serve(size):
    stream=sys.stdout.buffer
    sys.stdout=sys.stderr
    start();model=Engine(size)
    from verse_chime_prismrecoversparse import build
    model.fast=build(model)
    for _ in range(4):model.step(np.zeros((8,12),'f'))
    model.reset()
    stream.write(b'RDY!');stream.flush()
    while True:
        block=sys.stdin.buffer.read(384)
        if not block:return
        assert len(block)==384
        out=model.step(np.frombuffer(block,'f').reshape(8,12))
        assert out.shape==(8,5,4) and np.isfinite(out).all()
        stream.write(out.tobytes());stream.flush()
if __name__=='__main__':serve(int(sys.argv[1]))
