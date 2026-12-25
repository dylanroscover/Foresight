"""Completed 20ms spectra. Each target is already in the past at the moment of issue."""
import torch
from torch import nn
from torch.nn import functional as F
import numpy as np
dils=[[1,1,2,4,8,16,32],[1,2,4,8,16,32,64,1,2],[1,1,2,4,8,16,32,1,2,4,8,16]]
class Residual(nn.Module):
    def __init__(self,n,d):
        super().__init__()
        self.d=d
        self.norm=nn.LayerNorm(n)
        self.time=nn.Conv1d(n,n,3,dilation=d)
        self.mix=nn.Linear(n,n)
    def forward(self,v):
        x=self.time(F.pad(self.norm(v).transpose(1,2),(2*self.d,0))).transpose(1,2)
        return v+self.mix(F.silu(x))
class Focus(nn.Module):
    def __init__(self,id):
        super().__init__()
        n=[80,96,80][id]
        self.enter=nn.Linear(384,n)
        self.layers=nn.Sequential(*(Residual(n,d) for d in dils[id]))
        self.norm=nn.LayerNorm(n)
        self.head=nn.Linear(n,32)
    def forward(self,x):
        p=(x-72)*.02
        slow=F.avg_pool1d(F.pad(p.transpose(1,2),(11,0),mode='replicate'),12,1).transpose(1,2)
        h=self.enter(torch.cat((p,torch.diff(p,dim=1,prepend=p[:,:1]),p-slow),-1))
        return self.head(self.norm(self.layers(h))).reshape(len(x),len(x[0]),8,4)
