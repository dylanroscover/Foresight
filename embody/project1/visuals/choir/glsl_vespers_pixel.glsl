// VESPERS    /    arch bays over black glass
// Intersect each bay in order. A ray below the floor sees the mirrored
// vault. A hammered finish on the horizontal surface scatters that return.
uniform vec4 uPassage;
out vec4 fragColor;
const float PI=3.14159265;
float sat(float x){return clamp(x,0.,1.);}
float bell(float x){return exp(-x*x);}
mat2 rot(float a){float s=sin(a),c=cos(a);return mat2(c,s,-s,c);}
float rand1(float p){
    p=fract(p*.1031); p*=p+33.33; return fract(2.*p*p);
}
vec3 hash(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+31.32);
    return fract((q.xxy+q.yzz)*q.zyx);
}
float noise(vec2 p){
    vec2 f=fract(p); f=f*f*(3.-2.*f);vec2 i=floor(p);
    return mix(mix(hash(i).x,hash(i+vec2(1,0)).x,f.x),
               mix(hash(i+vec2(0,1)).x,hash(i+1.).x,f.x),f.y);
}
vec4 score(int r,float x){
    return textureLod(sTD2DInputs[0],vec2(.5+255.*sat(x),float(r)+.5)/vec2(256.,12.),0.);
}
float stripe(float d,float halfWidth,float aa){
    return 1.-smoothstep(halfWidth-aa,halfWidth+aa,abs(d));
}
const vec3 brass=vec3(1.,.42,.105);
const vec3 amber=vec3(1.,.18,.032);
const vec3 sun=vec3(1.,.73,.38);
const vec3 ember=vec3(1.,.044,.005);

void main(){
    vec2 uv=vUV.st;
    vec2 p=(uv-.5)*vec2(uTDOutputInfo.res.z*uTDOutputInfo.res.y,1.);
    float t=uPassage.x, travel=uPassage.y;
    vec4 cue=texelFetch(sTD2DInputs[0],ivec2(0,11),0);
    vec4 rhythm=texelFetch(sTD2DInputs[0],ivec2(1,11),0);
    vec4 hit=score(2,0.), lev=score(8,0.);
    float landing=cue.z;
    float throb=max(.64*rhythm.r,hit.r);
    float forwardZ=t*4.6+travel*(.75*sin(.9*t)+.38*sin(1.37*t))-.28*cue.y;
    vec2 eye=vec2(.48*sin(.54*t)*travel+.07*rhythm.y,1.63+.38*sin(.91*t)*travel);
    p=rot(.103*sin(.77*t)*travel)*p;
    vec2 rd=(p+vec2(.071*cos(.54*t)*travel-.038*eye.x,.055+.048*cos(t*.45)*travel))/
            (.765-.049*landing-.011*score(10,0.).r);
    // screen derivative for subpixel inlays
    float pixel=1.18*uTDOutputInfo.res.y;
    float floorZ=eye.y/max(.0001,-rd.y);
    vec2 glass=vec2(rd.x*floorZ+eye.x,floorZ+forwardZ);
    float floorN=noise(glass*vec2(18.,42.))*.62+.28*noise(glass*vec2(72.,111.))+.1*noise(glass*188.);
    float blur=.00075+.003*smoothstep(2.,12.,floorZ);
    vec2 delta=vec2((noise(glass*26.)-.5)*.38,floorN-.5)*.028;
    float door=bell((rd.x+.016*eye.x)*10.);
    float daylight=bell(length(rd-vec2(0.,.02))*4.);
    vec3 glow=vec3(0.);
    vec3 c=amber*daylight*(.36+lev.x*.34)+sun*(.061+.15*door);
    float through=1.,depth=46.;
    float ribID=floor(forwardZ);
    // The nearest solid surface occludes the bays behind it. Each lining
    // gets one score sample, with age increasing away from the source.
    for(int j=1;j<=40;j++){
        float id=ribID+float(j);
        float z=id-forwardZ;
        if(z<.05) continue;
        float bounce=smoothstep(floorZ,floorZ+.11,z);
        vec2 xy=eye+rd*z+delta*max(0.,z-floorZ);
        float y=abs(xy.y);

        float x=abs(xy.x);
        float f=z/40.;
        float n=rand1(id);
        vec3 e=score(2,.69*max(0.,.55-f)).rgb;
        float band=score(9,.06+.88*f).y;
        float wave=score(7,(2.+253.*max(0.,(.93-1.41*f)/1.35))/255.).r;

        float width=1.97+.19*sin(id*.36+.48*t)+.17*lev.x+.27*wave-.27*cue.y;
        width+=.114*sin(.73*id-.27*t)-.14*exp(-y*3.);
        float crown=4.42+.49*sin(.24*id+.37*t)+.47*band;
        float slope=.74+.14*sin(t*.58+.057*id);
        float diagonal=(y+.32*slope*x+.32*x*x-crown)*.71;
        float d=max(x-width,diagonal);
        // Graduated shafts in the air before the bronze ribs.
        float aa=pixel*z+bounce*blur*z;
        float activeRay=.5+.5*cos(.48*id-t*2.3);
        float strength=.116+.22*activeRay+.66*band+2.65*e.r+1.62*e.g+5.2*wave;
        float lantern=mod(id,5.)<.5?1.:.0;
        float aspect=diagonal>x-width?1.:.0;
        vec3 tint=mix(amber,sun,lantern*.61+aspect*.19);
        float trans=exp(-.095*z);
        float halo=exp(-abs(d)*2.8)*.007+.019*bell(d*12.);
        glow+=trans*halo*tint*(.25+lantern+.44*activeRay)*strength;
        if(d<-.034-aa) continue;

        float strip=(aspect>.5?x:y);
        float seam=fract(strip*.47+.034*n);
        float joint=.78+.22*smoothstep(.001,.012,min(seam,1.-seam));
        float dent=.78+.22*sin(88.*d+1.2*cos(8.*d));
        float groove=pow(.5+.5*cos(103.*d),6.)*exp(-aa*46.);
        float shade=exp(-7.75*max(d,0.));
        float narrow=exp(-abs(d-.08)*36.);
        float rim=stripe(d,.007+.009*lantern,aa);
        float chase=stripe(d-.047,.0035,aa);
        float split=stripe(d-.19,.022,aa);
        float arch=exp(-abs(d-.19)*18.);
        float slide=bell((strip-.5-cos(id*.36-.97*t)*2.)*1.9);
        vec3 metal=vec3(.0009,.0008,.0021)+brass*(.017*shade+.023*groove)*dent;
        metal+=brass*(.033+.22*slide)*narrow;
        float bevel=exp(-abs(d-.386)*83.);
        float inlay=bell((d-.39)*14.);
        float scallop=bell((fract(3.2*strip)-.5)*5.);
        metal+=brass*(.12*bevel+inlay*.06*scallop)*shade*4.;
        metal+=vec3(.042,.058,.097)*pow(.5+.5*cos(.29*id-2.3*d+.52*y+.8*t),6.)*(.1+.84*groove)*(.03+.67*lantern);
        metal+=brass*(.008+.10*e.b+.33*wave)*arch*(1.-split);
        metal*=.32+.68*joint;
        float brassEdge=.053+3.2*lantern+.125*activeRay;
        vec3 lamps=tint*rim*brassEdge;
        lamps+=brass*chase*(.089+.163*joint);
        lamps+=ember*split*(.046+.21*lantern+2.04*slide);
        lamps*=strength*(.72+.28*joint);
        lamps+=sun*bell(y*19.)*brassEdge*.72;
        float flare=bell((strip-.64-3.1*band)*3.)*(.25+e.b*1.64);
        lamps+=brass*flare*(.23*narrow+.11*groove+.56*chase);
        lamps+=sun*bevel*scallop*e.b*1.7;
        float fog=1.-exp(-z*.064);
        vec3 lit=(metal+lamps)*trans;
        lit+=fog*fog*fog*(.12+.62*daylight)*mix(ember,sun,fog*.63)*(.48+lev.x*.58);
        c=lit;
        depth=z;

        through=0.;
        break;
    }
    float line=bell((rd.x+.021*eye.x)*95.)*through;
    c+=sun*line*(.9+landing*3.)+amber*through*door*.52;
    float floorMask=smoothstep(floorZ-.065,floorZ+.065,depth);
    float fade=smoothstep(.0,.027,abs(rd.y));
    float grain=mix(.44+.34*floorN,.81,smoothstep(10.,39.,floorZ));
    c*=mix(1.,grain*mix(.62,1.,1.-fade),floorMask);
    c+=glow*mix(1.,.58,floorMask);
    c+=amber*daylight*daylight*(.024+.088*throb+.18*landing);
    c+=sun*door*bell(rd.y*12.)*(.11+.33*landing);
    c+=sun*bell(rd.x*26.)*bell(rd.y*9.)*(.14+.33*throb+.37*landing);
    c+=brass*daylight*bell(rd.y*85.)*(.014+.063*hit.g);
    // Reflected light pools at the foot of each rib and a few motes
    // catch in the beam, each layer at a different distance from the lens.
    float pools=pow(.5+.5*cos(glass.y*6.28318),5.);
    c+=floorMask*amber*.026*pools*bell((abs(glass.x)-1.79)*5.5);
    for(int j=0;j<3;j++){
        float k=float(j);
        float zoom=1.2+.81*k;
        float z=fract(t*.21+.33333*k);
        vec2 pos=rd*(1.41-z)*22.*zoom+floor(t*.21+.33333*k)*71.;
        vec3 h=hash(floor(pos));
        float sparkle=bell(length(fract(pos)-.18-.64*h.xy)*22.);
        float fadeIn=sin(z*PI);
        c+=sun*sparkle*pow(h.z,9.)*fadeIn*fadeIn*(.089+daylight+.64*hit.b);
    }
    fragColor=TDOutputSwizzle(vec4(max(vec3(.0003),c),1.));
}
