// VIGIL   /   specular sea. Solve the broad swell for the view ray,
// then use the analytic slopes of progressively finer crossing waves.
uniform vec4 uNight;
out vec4 fragColor;

vec3 sky(vec2 p){
    vec2 uv=p/vec2(2.12,.83)+vec2(.5,0.);
    return textureLod(sTD2DInputs[0],clamp(uv,vec2(.001),vec2(.999)),0.).rgb;
}

vec3 waves(vec2 p,float t,float dist,int terms){
    vec2 dir=vec2(.523,.852);
    float freq=1.44, amp=.089, phase=t*1.73, y=0.;
    vec2 slope=vec2(0.);
    for(int i=0;i<16;i++){
        if(i>=terms)break;
        float w=dot(dir,p)*freq+phase+12.19*float(i);
        float ridge=exp(sin(w)-1.);
        float s=ridge*cos(w);
        float strength=amp*(1.-smoothstep(92.,310.,dist*freq));
        y+=strength*(ridge-.466);
        slope+=strength*s*freq*dir;
        p+=dir*s*amp*.54;
        freq*=1.465;
        amp*=.642;
        phase*=1.207;
        dir=mat2(-.72031,.69365,-.69365,-.72031)*dir;
    }
    return vec3(slope,y);
}
void main(){
    vec2 uv=vUV.st;
    float t=uNight.x;
    vec4 cue=texelFetch(sTD2DInputs[1],ivec2(0,11),0);
    vec4 a=texelFetch(sTD2DInputs[1],ivec2(0,8),0);
    vec4 hit=texelFetch(sTD2DInputs[1],ivec2(0,2),0);
    float surge=cue.z;
    float travel=uNight.y;
    vec2 p=(uv-.5)*vec2(uTDOutputInfo.res.z*uTDOutputInfo.res.y,1.);
    p+=vec2(.014,.116)+travel*vec2(.065*sin(.21*t),.013*sin(.47*t));
    p*=1.-.037*surge+.014*cue.y;
    vec3 color=sky(p);
    if(p.y<0.){
        float eye=.97+.078*sin(t*.74)*travel;
        vec2 cam=vec2(.24*sin(.41*t)*travel,.42*t*travel);
        vec2 dir=vec2(p.x,1.);
        float den=max(.004,-p.y);
        float len=eye/den;
        float amp=.8+.29*a.x;
        for(int i=0;i<4;i++){
            float height=waves(cam+dir*len,t,len,6).z*amp;
            len=mix(len,(eye-height)/den,.75);
        }
        vec2 xz=cam+dir*len;
        vec3 sea=waves(xz,t,len,16);
        vec2 slope=sea.xy*amp;
        float age=clamp((14.-len)*.20,0.,1.35);
        float bell=textureLod(sTD2DInputs[1],vec2(2.5+253.*age/1.35,7.5)/vec2(256.,12.),0.).r;
        slope.y+=.034*bell*sin(8.*len+24.*t);
        vec3 n=normalize(vec3(-slope.x,1.,-slope.y));
        vec3 v=normalize(vec3(p,1.));
        vec3 ref=reflect(v,n);
        vec2 at=ref.xy/max(.3,ref.z);
        at.y=abs(at.y);
        float rough=.009+.0007*min(len,40.);
        vec3 rad=sky(at)*.35;
        rad+=.18*(sky(at+vec2(rough,.008))+sky(at-vec2(rough,.008)));
        rad+=.145*(sky(at+vec2(-.01,.025))+sky(at+vec2(.01,-.025)));
        float grazing=pow(1.-clamp(dot(-n,v),0.,1.),4.);
        float skim=smoothstep(-.07,.165,ref.y);
        vec3 water=rad*(.14+.58*grazing)*(.18+.82*skim);
        water+=vec3(.0006,.0045,.009)*(.65+4.*sea.z);
        // A bioluminescent cap appears on the highest crests with the hats.
        float crest=smoothstep(.082,.164,sea.z+.21*length(slope));
        water+=vec3(.005,.15,.19)*crest*crest*(.14+.43*hit.b+.88*bell)*smoothstep(2.,6.,len);
        vec3 haze=vec3(.014,.042,.059)*(.62+.35*a.y);
        color=mix(water,haze,exp(29.*p.y));
    }
    fragColor=TDOutputSwizzle(vec4(max(color,vec3(0.)),1.));
}
