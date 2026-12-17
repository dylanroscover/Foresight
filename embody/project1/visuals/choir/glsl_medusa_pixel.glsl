// Medusa | blue water, refracted shafts, suspended plankton
// The water is seen through the camera the animals are drawn with, so it is one place from every side: the shafts
// are light from one direction, the haze and the glow hang in fixed directions, the plankton hangs in the water.
// Seen from the composed view (the eye at 0, 0, 4.8, looking down -z, 47 degrees) it is the picture it was drawn as.
uniform vec4 uWater; // clock, travel
uniform vec4 uCamX;  // the camera's right axis, its field of view in degrees
uniform vec4 uCamY;  // its up axis, 1 when that field of view is across the picture rather than up it
uniform vec4 uCamP;  // its position
out vec4 fragColor;
vec3 hash(vec2 a){
    vec3 p=fract(vec3(a.xyx)*vec3(.1031,.1030,.0973));
    p+=dot(p,p.yxz+33.33);
    return fract((p.xxy+p.yzz)*p.zyx);
}
vec3 hash3(vec3 a){
    vec3 p=fract(a*vec3(.1031,.1030,.0973));
    p+=dot(p,p.yxz+33.33);
    return fract((p.xxy+p.yzz)*p.zyx);
}
float mist(vec2 p){
    vec2 f=fract(p); f=f*f*(3.-2.*f);
    vec2 i=floor(p);
    return mix(mix(hash(i).x,hash(i+vec2(1,0)).x,f.x),
               mix(hash(i+vec2(0,1)).x,hash(i+1.).x,f.x),f.y);
}
float sq(float x){return x*x;}
float fall(float x){return exp(-x*x);}
const vec3 EYE0=vec3(0.,0.,4.8);   // the composed view's eye

float mist3(vec3 p){
    vec3 f=fract(p); f=f*f*(3.-2.*f);
    vec3 i=floor(p);
    return mix(mix(mix(hash3(i).x,hash3(i+vec3(1,0,0)).x,f.x),mix(hash3(i+vec3(0,1,0)).x,hash3(i+vec3(1,1,0)).x,f.x),f.y),
               mix(mix(hash3(i+vec3(0,0,1)).x,hash3(i+vec3(1,0,1)).x,f.x),mix(hash3(i+vec3(0,1,1)).x,hash3(i+1.).x,f.x),f.y),f.z);
}
// The haze hangs in fixed directions: noise over the sphere of directions, and toward the composed view the cloud
// that picture was drawn with, the two crossing over gently.
float haze(vec3 d,vec2 pc,float s0,float t){
    float drawn=mist(3.7*pc+vec2(.08,-.03)*t)*.7+.3*mist(10.*pc-.04*t);
    float sphere=mist3(d*3.7/s0+vec3(.08,-.03,0.)*t)*.7+.3*mist3(d*10./s0-.04*t);
    return mix(sphere,drawn,smoothstep(.55,.8,-d.z));
}

// One grid of plankton: cells of S in the water, at most one mote in each, kept inside it so a ray that misses the
// cell misses the mote. The ray crosses the cells in order, a constant number of steps at most. Motes fade in over
// range.x to .y and out over .z to .w from the eye, so none pops while the camera moves.
vec3 motes(vec3 eye,vec3 d,vec3 drift,float S,vec4 range,float occupied,float t,float pixel,float cell0){
    vec3 o=(eye-drift)/S;
    float ta=max(range.x/S-1.8,0.), tb=range.w/S+1.8;
    vec3 pos=o+d*ta;
    vec3 cell=floor(pos);
    vec3 st=vec3(d.x<0.?-1.:1.,d.y<0.?-1.:1.,d.z<0.?-1.:1.);
    vec3 inv=1./max(abs(d),vec3(1e-6));
    vec3 tMax=ta+(st*(cell-pos)+st*.5+.5)*inv;
    vec3 sum=vec3(0.);
    for(int i=0;i<44;i++){
        vec3 h=hash3(cell);                        // where in its cell, and its size
        vec3 q=fract(h.yzx*7.31+h.zxy*3.17);       // how bright, whether the cell holds one, its colour
        // a mote's light goes as q.x to the 7th: the faint half is never seen and is not drawn
        if(q.x>.5 && q.y<occupied){
            vec3 r=(cell+.19+.62*h)*S+drift-eye;
            float z=dot(r,d);
            float fade=smoothstep(range.x,range.y,z)*(1.-smoothstep(range.z,range.w,z));
            float least=.6*z*pixel;              // never under a pixel: wider and dimmer instead
            float off=length(r-z*d);
            if(fade>0. && off<3.*max(.109*cell0,least)){
                // which of the old five layers this depth looked like: near ones wide and out of focus
                float k=clamp(log2(12.4/z)/.87,0.,4.);
                float size=(.025+.018*h.x+.066*pow(k*.25,5.))*cell0;
                float energy=size<least?sq(size/least):1.;
                float dd=off/max(size,least);
                float aperture=mix(fall(dd),.32*(1.-smoothstep(.6,1.,dd)),k*.21);
                float glow=pow(q.x,7.)*sq(.65+.35*sin(t*(.9+2.*h.x)+47.*q.z));
                vec3 tint=mix(vec3(.28,.82,1.),vec3(1.,.48,.13),step(.77,q.z));
                sum+=tint*glow*aperture*energy*fade*(.16+fall(k-1.45));
            }
        }
        float m=min(min(tMax.x,tMax.y),tMax.z);
        if(m>tb)break;
        if(tMax.x<=tMax.y && tMax.x<=tMax.z){cell.x+=st.x; tMax.x+=inv.x;}
        else if(tMax.y<=tMax.z){cell.y+=st.y; tMax.y+=inv.y;}
        else{cell.z+=st.z; tMax.z+=inv.z;}
    }
    return sum;
}

void main(){
    vec2 uv=vUV.st;
    float aspect=uTDOutputInfo.res.z*uTDOutputInfo.res.y;
    vec2 p=(uv-.5)*vec2(aspect,1.);
    float t=uWater.x;
    vec4 cue=texelFetch(sTD2DInputs[1],ivec2(0,3),0);
    vec3 lev=texelFetch(sTD2DInputs[1],ivec2(0,0),0).xyz;
    float release=cue.z;
    // The view: without a camera given, the composed one.
    bool given=dot(uCamY.xyz,uCamY.xyz)>.25;
    vec3 right=given?uCamX.xyz:vec3(1.,0.,0.), up=given?uCamY.xyz:vec3(0.,1.,0.), eye=given?uCamP.xyz:EYE0;
    float across=uCamY.w>.5?aspect:1.;
    float s=2.*tan(radians(uCamX.w>0.?uCamX.w:47.)*.5)/across;    // the picture's width at one unit, per unit of p
    float s0=.869576/across;                                       // the same for the composed view's 47 degrees
    vec3 d=normalize(right*p.x*s+up*p.y*s-cross(right,up));
    // Where this direction sits in the composed picture, while it is in front of it.
    vec2 pc=d.xy/max(-d.z,1e-3)/s0;
    float front=smoothstep(.45,.74,-d.z);
    // Broken caustic light from a moving surface above: light from one direction, where the composed picture's shafts
    // met (p = .74, 1.27). The shafts fan round the line from the composed eye along it, so that view sees them as
    // drawn; elsewhere they part with parallax, meet where the light's direction falls, thin away from it.
    vec3 L=normalize(vec3(.74*s0,1.27*s0,-1.));
    float light=0.;
    for(int i=0;i<3;i++){
        vec3 n=cross(L,eye+d*(2.5*exp2(float(i)))-EYE0);
        float x=clamp(n.y/(n.x<0.?min(n.x,-1e-6):max(n.x,1e-6)),-40.,40.)+.07*sin(.21*t);
        float shafts=mist(vec2(x*6.,t*.18));
        shafts+=.42*mist(vec2(x*19.+1.,t*.3));
        shafts+=.17*mist(vec2(x*73.+3.,t*.6));
        light+=(.46+shafts*shafts*.55)*fall((x+.15)*1.42)/3.;
    }
    // Brighter looking up, darker looking down; beyond the composed picture's top the light stops growing.
    float g=mix(d.y/max(length(d.xz),1e-3)/s0,pc.y,front)-.5;
    float rise=g<=0.?exp(2.9*g):2.5-1.5*exp(-1.933*g);
    float cloud=haze(d,pc,s0,t);
    light*=rise*smoothstep(-.8,0.,dot(d,L))*(.75+.35*cloud);
    vec3 c=vec3(.00025,.0014,.0034)+vec3(.001,.010,.014)*fall((pc.x+.75)*1.6)*fall((pc.y+.15)*2.)*smoothstep(.2,.6,-d.z);
    c+=vec3(.008,.057,.081)*light*(.89+.57*release+.2*lev.x);
    c+=vec3(.001,.0007,.004)*cloud*cloud;
    // Plankton in three grids by distance: wide out-of-focus motes near the eye, a crisp field at the animals' depth,
    // fine haze far off. The whole water drifts with one current and sways; Camera travel adds the old slow slide.
    float cell0=.2*s0;                     // the old layers' cells, at the depths they stood for
    float pixel=s*uTDOutputInfo.res.y;     // the width of a pixel one unit away
    float grain=pow(s0/.869576,2./3.);     // a narrower composed view (the solo's) needs finer grids for as many motes
    vec3 current=vec3(-.22,-.082,0.)*cell0*t;
    vec3 sum=vec3(0.);
    for(int j=0;j<3;j++){
        float k=3.5-1.75*float(j);
        vec3 drift=current+vec3(.03*sin(.46*t+1.7*float(j))+uWater.y*.53*cell0*cos(.41*t+.5*k),0.,0.);
        // the nearest motes start a unit and a half out: closer, a travelling camera would flash them past in a frame
        vec4 range=j==0?vec4(.9,1.5,3.,3.4):j==1?vec4(3.,3.4,7.,8.):vec4(7.,8.,13.,16.);
        float S=(j==0?.25:j==1?.4:.65)*grain;
        sum+=motes(eye,d,drift,S,range,j==0?.45:1.,t,pixel,cell0);
    }
    c+=sum*(.15+.95*lev.z+release)*(.32+light);
    vec3 jelly=texture(sTD2DInputs[0],uv).rgb;
    c+=jelly;
    fragColor=TDOutputSwizzle(vec4(c*1.56917,1.));
}
