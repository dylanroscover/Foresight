"""Paced CHOP input and output around the three-minute visual search with instrument persistence. Record release on the following TD frame."""
import numpy as np,traceback,time,json,pathlib
def report(line):
    with (root/'build.log').open('a') as f:f.write(str(line)+'\n')
worker=None
def quit_test():
    if worker is not None and worker.poll() is None:
        if 'queue_in' in globals():queue_in.put(None)
        worker.stdin.close()
        worker.wait(timeout=8)
    if project.name=='isolated.toe' and pathlib.Path(project.folder).resolve()==root:
        run('project.quit(force=True)',delayFrames=5)
try:
    assert pathlib.Path(project.folder).resolve()==root and project.name=='isolated.toe'
    assert str(app.build)=='2025.33550',str(app.build)
    group=next(o for o in op('/').children if o.name=='project1')
    assert group is not None and not group.children
    canvas=group.create(outTOP,'out1')
    canvas.nodeX=4200;canvas.nodeY=0;canvas.display=True
    history=group.create(scriptTOP,'spectral_history')
    history.viewer=False
    history.par.format='rgba32float'
    cb=history.par.callbacks.eval()
    if cb is None:
        cb=group.create(textDAT,'spectral_history_callbacks')
        history.par.callbacks=cb.name
    cb.text="""import numpy as np
def onCook(scriptOp):
    scriptOp.copyNumpyArray(scriptOp.fetch('spectrum',np.zeros((59,1000,4),'f'),search=False))
"""
    cb.nodeY=-200
    layer=group.create(glslTOP,'glsl_recurrence')
    layer.nodeX=200
    layer.viewer=False
    layer.par.format='rgba32float'
    layer.par.outputresolution='custom'
    layer.par.resolutionw=1000;layer.par.resolutionh=18
    if hasattr(layer.par,'premultrgbbyalpha'):layer.par.premultrgbbyalpha=0
    layer.inputConnectors[0].connect(history.outputConnectors[0])
    canvas.inputConnectors[0].connect(layer.outputConnectors[0])
    layer.par.pixeldat.eval().text=(root/'recurrence.glsl').read_text()
    layer.par.pixeldat.eval().nodeX=200;layer.par.pixeldat.eval().nodeY=-200
    types={}
    exec(compile((root/'ring.py').read_text(),'ring.py','exec'),types)
    exec(compile((root/'persistent.py').read_text(),'persistent.py','exec'),types)
    span=types['Persistent']()
    exec(compile((root/'missing.py').read_text(),'missing.py','exec'),types)
    history_count=types['Substep']()
    exec(compile((root/'canvas.py').read_text(),'canvas.py','exec'),types)
    with np.load(root/'learned.npz',allow_pickle=False) as f:screen=types['Canvas'](dict(f))
    second=types['Persistent']()
    def make_chop(name,x,size):
        ch=group.create(scriptCHOP,name)
        ch.viewer=False
        ch.nodeX=x;ch.nodeY=0
        dat=ch.par.callbacks.eval()
        if dat is None:
            dat=group.create(textDAT,name+'_callbacks')
            ch.par.callbacks=dat.name
        dat.nodeX=x;dat.nodeY=-200
        ch.store('rows',np.zeros((size,1),'f'))
        dat.text="""def onCook(scriptOp):
    a=scriptOp.fetch('rows',search=False)
    scriptOp.clear()
    scriptOp.isTimeSlice=False
    scriptOp.rate=50
    scriptOp.numSamples=a.shape[1]
    for j,row in enumerate(a):
        c=scriptOp.appendChan('c%d'%j)
        for k,v in enumerate(row):c[k]=float(v)
"""
        ch.cook(force=True)
        assert ch.numpyArray().shape==(size,1)
        return ch
    def upload(name,shape,x,y):
        node=group.create(scriptTOP,name)
        node.nodeX=x;node.nodeY=y
        node.viewer=False;node.par.format='rgba32float'
        cb=node.par.callbacks.eval()
        if cb is None:
            cb=group.create(textDAT,name+'_callbacks')
            node.par.callbacks=cb.name
        cb.text="""import numpy as np
def onCook(scriptOp):
    data=scriptOp.fetch('pixels',None,search=False)
    if data is None:data=np.zeros("""+repr(shape)+""",'f')
    scriptOp.copyNumpyArray(data)
"""
        cb.nodeX=x;cb.nodeY=y-200
        return node

    with np.load(root/'weights.npz') as f: weight_pixels=f['image']
    programs=json.loads((root/'layers.json').read_text())
    def check(j):
        errors=group.errors(recurse=True)
        warnings=group.warnings(recurse=True)
        report([j,errors,warnings])
        if errors or warnings:
            for child in group.children:
                if child.name.endswith('_info'):report(str(child.text)[-650:])
        assert not errors and not warnings
    def make_passes(key,shape,y):
        tex=upload(key+'_image',shape,0,y)
        tex.store('pixels',np.zeros(shape,'f'));tex.cook(force=True)
        prev=tex
        learned=upload(key+'_weights',weight_pixels.shape,-400,y-450)
        learned.store('pixels',weight_pixels);learned.cook(force=True)
        refs=dict(image=tex,weights=learned)
        for i,(name,w,h,src,extra) in enumerate(programs[key]):
            node=group.create(glslTOP,'glsl_'+name)
            node.nodeX=400*(i+1);node.nodeY=y
            node.viewer=False;node.par.format='rgba32float'
            node.par.outputresolution='custom'
            node.par.resolutionw=w;node.par.resolutionh=h
            if hasattr(node.par,'premultrgbbyalpha'):node.par.premultrgbbyalpha=0
            for port,ref in enumerate(extra):
                node.inputConnectors[port].connect(refs[ref].outputConnectors[0])
            refs[name]=node
            shader=node.par.pixeldat.eval()
            shader.text=src
            for idx,kind in enumerate(['pixel','info','compute']):
                child=group.op(node.name+'_'+kind)
                if child is not None:child.nodeX=node.nodeX;child.nodeY=y-200*(idx+1)
            prev=node
            canvas.inputConnectors[0].connect(node.outputConnectors[0])
        prev.cook(force=True);prev.numpyArray(delayed=False)
        check(key)
        return tex,prev
    begin=time.perf_counter()
    pipeline=make_passes('mesh',(48,31,4),1000)
    cold_ms=(time.perf_counter()-begin)*1000.
    detected=[];renders=[]
    # No audio, clocks, file identities or future detector rows enter the side process.
    import subprocess,ctypes,msvcrt
    launch=json.loads((root/'command.json').read_text())
    with (root/'inference.log').open('wb') as err:
        worker=subprocess.Popen(launch['call'],cwd=launch['cwd'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,
            stderr=err,bufsize=0,creationflags=subprocess.CREATE_NO_WINDOW)
    assert worker.stdout.read(4)==b'RDY!'
    import threading,queue
    queue_in=queue.Queue()
    handoff=threading.Lock()
    at_frame=[-1];faults=[]
    batch=np.zeros((8,12),'f')
    neural=[];network=[];delays=[];when=[];dispatch=[]
    finish_time=[];fence_time=[]
    def consume():
        # No TD bindings in the receiver. Ingest observations in order, wait for
        # the neural output and attach a monotonic completion clock to each decision.
        try:
            for t in range(n):
                workitem=queue_in.get(timeout=5)
                if workitem is None:return
                assert workitem==t
                result=worker.stdout.read(100)
                assert len(result)==100
                if t%8==0:
                    delays.append(1000*(time.perf_counter()-when[t//8]))
                    network.append(t)
                neural.append(np.frombuffer(result,'f',20).reshape(5,4))
                pulse=np.frombuffer(result,'?',20,80).reshape(5,4)
                with handoff:
                    available[t]=at_frame[0]
                    finish_time.append(time.perf_counter())
                    issued.append(pulse)
        except:
            faults.append(traceback.format_exc())
    def dispatch_row(t,row):
        batch[:-1]=batch[1:].copy()
        batch[-1]=row[251:263]
        if t%8==0:
            assert worker.poll() is None
            assert len(when)-len(network)<4
            when.append(time.perf_counter())
            assert worker.stdin.write(batch.tobytes())==384
            dispatch.append(1000*(time.perf_counter()-when[-1]))
    def visual_row(t,row):
        t0=time.perf_counter()
        pixel=screen.pixel(t,row[59:251])
        if pixel is not None:
            tex,final=pipeline
            tex.store('pixels',pixel);tex.cook(force=True);final.cook(force=True)
            reply=final.numpyArray(delayed=False)
            assert reply.shape==(24,1,4) and np.isfinite(reply).all()
            score=screen.decode(reply)
            detected.append(score)
        else:detected.append(np.zeros(4,'f'))
        renders.append([t,(time.perf_counter()-t0)*1000.])
        data=np.empty(51,'f')
        data[0]=t;data[1:7]=row[53:59];data[7:11]=detected[max(0,t-13)]
        data[11:]=span.memory.reshape(-1)
        assert worker.stdin.write(data.tobytes())==204
        queue_in.put(t)
    source_chop=make_chop('available_features',-1200,263)
    issue_chop=make_chop('forecast_pulses',400,21)
    def deliver(ch,data):
        ch.store('rows',np.ascontiguousarray(data.T,dtype='f'))
        ch.cook(force=True)
        value=ch.numpyArray().T
        if value.shape!=data.shape or not np.array_equal(value,data):
            check(ch.name)
            report((ch.name,ch.numChans,ch.numSamples,ch.rate,str(ch.inputs),str(ch.scriptErrors()),value.shape,data.shape))
            report([c.name for c in ch.chans()][:9])
            if value.shape==data.shape:
                report([(i,j,float(value[i,j]),float(data[i,j])) for i,j in np.argwhere(value!=data)[:8]])
            else:report((value.flatten()[:8],data.flatten()[:8]))
            raise AssertionError('CHOP transport mismatch')
        return value.copy()
    observed=[];outputs=[]
    with np.load(root/'input.npz',allow_pickle=False) as z:
        fine=z['fine'];direct=z['q'];heard=z['heard']
        band,det,quiet,mute=[z[k] for k in ['band','det','quiet','muted']]
        assert 'p' not in z.files
    n=len(band)
    packet=np.zeros((59,1000,4),'f')
    wall=[]
    requests=[];timing=[];matches=[];issued=[];tags=[];frames=[]
    def check(j):
        errors=group.errors(recurse=True)
        warnings=group.warnings(recurse=True)
        report([j,errors,warnings,str(group.op('glsl_recurrence_info').text)[-300:]])
        assert not errors and not warnings
    begin=time.perf_counter()
    history.store('spectrum',packet)
    history.cook(force=True)
    layer.cook(force=True)
    layer.numpyArray(delayed=False)
    cold_ms+=(time.perf_counter()-begin)*1000
    check(-1)
    arrival=np.empty(n)
    published=np.full(n,np.nan)
    available=np.empty(n,dtype='i8')
    public_frame=np.empty(n,dtype='i8')
    sent=[];submitted=[];fallback=[]
    work=[]
    def submit(j):
        k=1+j//8
        start=time.perf_counter()
        packet[:41,:960]=span.request(j,k)
        history.store('spectrum',packet)
        history.cook(force=True)
        layer.cook(force=True)
        layer.numpyArray(delayed=True)
        submitted.append(start)
        sent.append(int(absTime.frame))
        requests.append(1000*(time.perf_counter()-start))
    def collect(t):
        k=1+t//8
        assert k==len(submitted)
        arr=layer.numpyArray(delayed=True)
        fast=arr is not None and (arr[:,:,3]==k).all()
        if not fast:arr=layer.numpyArray(delayed=False)
        fallback.append(int(not fast))
        assert arr is not None and np.max(np.abs(arr))<16777216 and (arr[:,:,3]==k).all()
        packet[41:]=arr
        wall.append(1000*(time.perf_counter()-submitted[-1]))
        tags.append(k)
    def tick(origin,open_start):
        try:
            assert not faults,faults
            with handoff:
                now=time.perf_counter()
                tf=int(absTime.frame)
                at_frame[0]=tf
                first=len(issued)
            incoming_start=len(observed)
            # Assume output can first be displayed on this callback following the decision.
            if open_start<first and tf<=available[first-1]:
                # A delayed callback may still fall in the same TD frame.
                # Keep all decisions pending, wait for a strictly later frame, charge the delay.
                report(['wait_for_publication',int(first),tf,int(available[first-1])])
                run(tick,origin,open_start,delayFrames=1)
                return
            if open_start<first:
                fence_time.extend([now]*(first-open_start))
                signals=np.asarray(issued[open_start:first]).reshape(first-open_start,20)
                sent_rows=deliver(issue_chop,np.column_stack([np.arange(open_start,first),signals]).astype('f'))
                outputs.extend(sent_rows)
                published[open_start:first]=time.perf_counter()-origin
                public_frame[open_start:first]=tf
            if first==n:
                assert np.isfinite(published).all() and (public_frame>available).all()
                runner.join(timeout=.5)
                assert not runner.is_alive()
                assert (np.array(finish_time)<np.array(fence_time)).all()
                assert (arrival<=np.array(finish_time)-origin).all()
                gap=public_frame-available
                check(n)
                np.savez(root/'returned.npz',finish=np.array(finish_time)-origin,fence=np.array(fence_time)-origin,neural=neural,delays=delays,dispatch=dispatch,detected=detected[:n],renders=renders,wall=wall,bank=matches,issued=issued,submit=requests,
                    complete=timing,tags=tags,frames=gap,submission_gap=public_frame[::8]-sent,cold=cold_ms,entry=arrival,published=published,
                    ready_frame=available,public_frame=public_frame,work=work,fallback=fallback,outputs=outputs,observed=observed)
                report('FINISHED')
                quit_test()
                return
            limit=min(n,int((now-origin)*50.))
            if incoming_start<limit:
                ix=np.arange(incoming_start,limit)
                data=np.zeros((len(ix),263),'f')
                data[:,0]=ix
                data[:,1:33]=band[incoming_start:limit]
                assert not data[:,33:53].any()
                ok=ix>=24
                data[ok,53:57]=det[ix[ok]-24]
                data[:,57]=quiet[incoming_start:limit]
                data[:,58]=mute[incoming_start:limit]
                data[:,59:251]=fine[incoming_start:limit]
                data[:,251:255]=direct[incoming_start:limit]
                valid=ix>=4
                data[valid,255:259]=heard[ix[valid]-4]
                valid=ix>=17
                data[valid,259:263]=det[ix[valid]-17]
                incoming=deliver(source_chop,data)
                observed.extend(incoming[:,0])
            for t in range(incoming_start,limit):
                start=time.perf_counter()
                arrival[t]=start-origin
                if t%8==0:collect(t)
                row=incoming[t-incoming_start]
                assert row[0]==t
                dispatch_row(t,row)
                span.ingest(row[1:33])
                if t%8==0:matches.append(span.finish(packet[41:],t,1+t//8))
                visual_row(t,row)
                if t%8==0:timing.append(1000*(time.perf_counter()-start))
                if (t+1)%8==0 and t+1<n:submit(t+1)
                if t%2000==0:check(t)
            assert len(when)-len(network)<4
            work.append((limit-incoming_start,1000*(time.perf_counter()-now)))
            run(tick,origin,first,delayFrames=1)
        except:
            report(traceback.format_exc());quit_test()
    def start_clock():
        try:
            submit(0)
            runner.start()
            run(tick,time.perf_counter(),0,delayFrames=1)
        except:
            report(traceback.format_exc());quit_test()
    runner=threading.Thread(target=consume,daemon=True)
    run(start_clock,delayFrames=5)
except:
    report(traceback.format_exc());quit_test()
