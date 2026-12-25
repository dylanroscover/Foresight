"""Local training outputs. No network service or machine configuration."""
from pathlib import Path
import subprocess
import numpy as np


def log(message):
    print(message, flush=True)


def temp(device):
    result = subprocess.check_output([
        'nvidia-smi', '-i', str(device), '--query-gpu=temperature.gpu',
        '--format=csv,noheader,nounits'
    ], text=True)
    return int(result.strip())


def save(path, state):
    destination = Path(path + '.npz')
    destination.parent.mkdir(parents=True,exist_ok=True)
    with destination.open('xb') as out:
        np.savez(out, **{k: v.detach().cpu().numpy() for k,v in state.items()})
