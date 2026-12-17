// Medusa | blue water, refracted shafts, suspended plankton
uniform vec4 uWater; // clock, travel
out vec4 fragColor;
vec3 hash(vec2 a){
    vec3 p=fract(vec3(a.xyx)*vec3(.1031,.1030,.0973));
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
void main(){
    vec2 uv=vUV.st;
    vec2 p=(uv-.5)*vec2(uTDOutputInfo.res.z*uTDOutputInfo.res.y,1.);
    float t=uWater.x;
    vec4 cue=texelFetch(sTD2DInputs[1],ivec2(0,3),0);
    vec3 lev=texelFetch(sTD2DInputs[1],ivec2(0,0),0).xyz;
    float release=cue.z;
    // Broken caustic light from a moving surface above the frame.
    float x=(p.x-.74)/(1.27-p.y)+.07*sin(.21*t);
    float shafts=mist(vec2(x*6.,t*.18));
    shafts+=.42*mist(vec2(x*19.+1.,t*.3));
    shafts+=.17*mist(vec2(x*73.+3.,t*.6));
    float a=fall((x+.15)*1.42)*exp((p.y-.5)*2.9);
    float cloud=mist(3.7*p+vec2(.08,-.03)*t)*.7+.3*mist(10.*p-.04*t);
    float light=(.46+shafts*shafts*.55)*a*(.75+.35*cloud);
    vec3 c=vec3(.00025,.0014,.0034)+vec3(.001,.010,.014)*fall((p.x+.75)*1.6)*fall((p.y+.15)*2.);
    c+=vec3(.008,.057,.081)*light*(.89+.57*release+.2*lev.x);
    c+=vec3(.001,.0007,.004)*cloud*cloud;
    // Far haze, a crisp focus plane and broad out-of-focus highlights.
    for(int i=0;i<5;i++){
        float k=float(i);
        float n=62.*exp2(-.87*k);
        vec2 a=p*n+vec2(-.22,-.082)*t+19.4*k;
        a.x+=.44*sin(.16*a.y+t*.46)+uWater.y*.53*cos(.41*t+.5*k);
        vec3 h=hash(floor(a));
        vec2 f=fract(a)-(.19+.62*h.xy);
        float d=length(f);
        float sigma=.025+.018*h.x+.066*pow(k*.25,5.);
        float aperture=mix(fall(d/sigma),.32*(1.-smoothstep(.6,1.,d/sigma)),k*.21);
        float glow=pow(h.z,7.)*sq(.65+.35*sin(t*(.9+2.*h.x)+47.*h.y));
        vec3 tint=mix(vec3(.28,.82,1.),vec3(1.,.48,.13),step(.77,h.y));
        c+=tint*glow*aperture*(.15+.95*lev.z+release)*(.32+light)*(.16+fall(k-1.45));
    }
    vec3 jelly=texture(sTD2DInputs[0],uv).rgb;
    c+=jelly;
    fragColor=TDOutputSwizzle(vec4(c*1.56917,1.));
}
