"""One model and one instrument-memory decision per row. No TD interpreter callbacks here."""
from verse_chime_prismrecovercompiled import Engine,start,np,time,sys
from pathlib import Path
def serve():
    stream=sys.stdout.buffer
    sys.stdout=sys.stderr
    start()
    model=Engine()
    from verse_chime_prismrecoversparse import build
    model.fast=build(model)
    for _ in range(4):model.step(np.zeros((8,12),'f'))
    model.reset()
    env={}
    for k in ['staggerring','trailring','recoverring']:
        f=Path(__file__).with_name('verse_chime_prism'+k+'.py')
        exec(compile(f.read_text(),str(f),'exec'),env)
    second=env['Persistent']()
    control=env['Adjusted']()
    stream.write(b'RDY!');stream.flush()
    t=0
    while True:
        if t%8==0:
            b=sys.stdin.buffer.read(384)
            if not b:return
            assert len(b)==384
            raw=model.step(np.frombuffer(b,'f').reshape(8,12))
            assert raw.shape==(8,5,4) and np.isfinite(raw).all()
        b=sys.stdin.buffer.read(204)
        if not b:return
        assert len(b)==204
        q=np.frombuffer(b,'f')
        assert int(q[0])==t
        if t%8==0:second.memory=q[11:].reshape(5,4,2)
        v=q[1:5];quiet=q[5];mute=bool(q[6])
        adjusted=.5*(v+q[7:11]) if t>=43 else v
        second.ready=t
        second.predict(t,raw[t%8],adjusted if t>=24 else None,quiet,mute)
        issue=control.step(t,second.recent[2],adjusted,quiet,mute)
        stream.write(raw[t%8].tobytes()+issue.tobytes())
        stream.flush()
        t+=1
if __name__=='__main__':serve()
