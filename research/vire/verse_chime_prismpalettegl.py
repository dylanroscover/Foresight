"""GLSL TOP layers for two mixed-instrument attack predictors, packed as RGBA quads."""
import numpy as np
dilation=[1,2,4,4,2,1]
meta=[('first',384,48)]+[(f'block.{i}',144,48) for i in range(6)]+[('last',48,48)]
stride=96
def pack(weights):
    assert len(weights)==2
    a=np.zeros((2*stride,385,4),'f')
    for s,item in enumerate(weights):
        for i,(name,n,m) in enumerate(meta):
            w=item[name+'.weight'][:m]
            b=item[name+'.bias'][:m]
            assert w.shape==(m,n)
            for j in range(m):
                r=s*stride+i*12+j//4
                a[r,0,j%4]=b[j];a[r,1:1+n,j%4]=w[j]
    return a
head="""layout(location=0) out vec4 fragColor;
vec4 X(int x,int y){return texelFetch(sTD2DInputs[0],ivec2(x,y),0);}
vec4 W(int x,int y){return texelFetch(sTD2DInputs[1],ivec2(x,y),0);}
"""
def shaders():
    passes=[]
    count=29;prev='image'
    for i,(name,n,m) in enumerate(meta):
        if i==0:
            tap='vec4 a=X(x+2,k%48); vec4 v=k<48?(a-72.)/50.:(a-X(x,k%48))/28.;'
            act='q=q/(1.+exp(clamp(-q,vec4(-60.),vec4(60.))));'
        elif i<7:
            d=dilation[i-1];count-=2*d
            tap=f'vec4 v=X(x+{d}*(k/12),s*12+k%12);'
            act=f'q=X(x+{d},y)+.65*(q/(1.+exp(clamp(-q,vec4(-60.),vec4(60.)))));'
        else:
            tap='vec4 v=X(0,s*12+k);'
            act=''
        key='attack'+str(i)
        code=head+f"""
void main(){{
    int x=int(gl_FragCoord.x),y=int(gl_FragCoord.y);
    int s=y/{m//4},z=s*96+{i*12}+y%{m//4};
    vec4 q=W(0,z);
    for(int k=0;k<{n//4};k++){{
        {tap}
        q+=W(k*4+1,z)*v.x+W(k*4+2,z)*v.y+W(k*4+3,z)*v.z+W(k*4+4,z)*v.w;
    }}
    {act}
    fragColor=TDOutputSwizzle(q);
}}"""
        passes.append([key,count,m//2,code,[prev,'weights']])
        prev=key
    assert count==1
    return dict(mesh=passes)
