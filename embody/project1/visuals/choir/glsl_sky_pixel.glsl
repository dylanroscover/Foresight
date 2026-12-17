// VIGIL   /   radiance above a fjord. A wide sky plate is used twice,
// both for the direct view and by the water shader as a reflection map.
uniform vec4 uNight;
out vec4 fragColor;
float rnd(float v){
    v=fract(v*.1031); v*=v+33.33; v*=v+v; return fract(v);
}
vec3 hash(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yxz+33.33);
    return fract((q.xxy+q.yzz)*q.zyx);
}
float noise1(float x){
    float n=floor(x);return mix(rnd(n),rnd(n+1.),smoothstep(0.,1.,fract(x)));
}
float noise2(vec2 p){
    vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p)),i=floor(p);
    return mix(mix(hash(i).x,hash(i+vec2(1,0)).x,f.x),
               mix(hash(i+vec2(0,1)).x,hash(i+1.).x,f.x),f.y);
}
float fbm(vec2 p){
    float c=0.,m=.56;
    for(int i=0;i<6;i++){
        c+=m*noise2(p);
        p=mat2(1.63,1.20,-1.20,1.63)*p+21.4;
        m*=.51;
    }
    return c;
}
float gauss(float x){return exp(-x*x);}
vec4 score(int r,float x){
    return textureLod(sTD2DInputs[0],vec2(.5+255.*clamp(x,0.,1.),float(r)+.5)/vec2(256.,12.),0.);
}

vec3 stars(vec2 p,float t){
    vec3 c=vec3(0.);
    for(int i=0;i<3;i++){
        float m=float(i);
        float n=m==0.?44.:m==1.?84.:140.;
        vec2 g=p*n+42.*m;
        vec3 h=hash(floor(g));vec2 d=fract(g)-(.19+.62*h.xy);
        float mag=pow(h.z,16.);
        float sep=length(d)/n;
        float w=.00042+.00045*mag;
        float lamp=gauss(sep/w)+.068*gauss(sep/(3.7*w));
        c+=mix(vec3(.48,.69,1.),vec3(1.,.74,.55),h.x)*lamp*mag*(.51+.21*sin(t*2.+67.*h.y))/(1.+m*m);
    }
    return c;
}

float ridge(float x){
    float v=0.,w=.062;
    for(int i=0;i<8;i++){
        v+=w*(abs(noise1(x)-.51)-.23);
        w*=.535;x=x*2.09+6.1;
    }
    return v;
}

vec3 curtain(vec2 p,float k,float time,vec4 cue,vec3 lev,float pulse){
    // The pitch roll bends the lower edge, while the rays converge on
    // a common magnetic zenith. Each curtain has its own history delay.
    float t=.42*time+2.62*k;
    float x=(p.x+.24*p.y)/(1.+.53*p.y)+.062*sin(t*.72);
    float f=clamp(.49+x*.62,0.,1.);
    float dt=.063*k+.26*abs(f-.61);
    vec3 e=score(2,dt).rgb, h=score(4,dt).rgb;
    float s=score(1,.015+.96*f).y;
    // The edge has inertia. Light can arrive several frames before it.
    float waveU=(2.+253.*min(1.,abs(x-.18)*(.82/1.35)))/255.;
    float surge=mix(score(7,waveU).x,score(3,waveU).x,.10);
    float displacement=score(11,waveU).x;
    float a=x*6.8+.56*sin(t*.63)+k*1.05;
    float flare=sin(a+.8*sin(4.6*x+t)+.47*sin(8.*x-t*.6));
    float edge=.215+.078*flare+.075*sin(3.*x+t*.38)+.046*k;
    edge+=.024*sin(13.*x+.6*t+flare*2.)+.009*sin(29.*x-t+flare*3.);
    edge+=.034*(h.x-.52)+.052*cue.y-.032*displacement;
    float v=p.y-edge;
    float lane=x*29.+t*1.6+2.*sin(a*2.-.8*t);
    float folds=.28+.96*noise1(lane*.35)+.36*noise1(lane);
    float thread=.47+.48*noise1(lane*4.3)+.47*noise1(lane*11.1+.75*t)+.19*noise1(lane*27.);
    float hot=gauss((x-.04-.16*sin(.5*t))*(2.1+k*.88));
    float energy=(.27+1.23*s+.75*e.g+2.25*surge+.28*lev.y+.29*pulse);
    float height=.064+.058*h.y+.084*s+.054*e.b+.14*surge;
    float rays=exp(-max(v,0.)/height)*smoothstep(-.011,.024,v);
    vec3 mint=vec3(.018,.94,.49), indigo=vec3(.112,.05,.47);
    vec3 tint=mix(mint,indigo,smoothstep(-.024,.19,v));
    tint=mix(tint,vec3(.049,.21,.68),k*.33);
    vec3 light=tint*rays*folds*thread;
    light+=vec3(.11,1.,.66)*gauss((v-.009)*53.)*(.16+.16*thread);
    light+=vec3(.39,.049,.42)*gauss((v-.153)*7.)*.18*thread;
    light+=vec3(.75,.21,.48)*gauss((v+.003)*112.)*(.105+.4*surge)*(.29+s);
    light+=vec3(.85,.9,.7)*gauss((v-.005)*146.)*.46*surge;
    light+=vec3(.056,.32,.29)*gauss(v*11.)*.46;
    return light*energy*(.13+.87*hot)*(.64/(1.+k));
}
void main(){
    vec2 p=vec2((vUV.x-.5)*2.12,vUV.y*.83);
    float t=uNight.x;
    vec3 lev=mix(score(4,0.).rgb,score(0,0.).rgb,.25);
    vec4 cue=texelFetch(sTD2DInputs[0],ivec2(0,11),0);
    float beat=mix(score(7,1./255.).r,score(3,1./255.).r,.28);
    vec2 drift=p+vec2(.002,.001)*t;
    float horizon=exp(-6.7*p.y);
    vec3 sky=vec3(.0012,.0025,.014)+vec3(.056,.079,.151)*horizon;
    float arc=gauss((p.y-.4+.48*p.x)*4.);
    float n=fbm(drift*vec2(8.,13.));
    sky+=vec3(.021,.018,.043)*arc*n*n*1.8;
    sky+=stars(p,t)*(.68+.75*lev.z)*smoothstep(.052,.26,p.y);
    vec3 glow=vec3(0.);
    for(int i=0;i<3;i++)glow+=curtain(p,float(i),t,cue,lev,beat);
    sky+=glow;
    // Distant ranges and scattered silver along the snow line.
    float distanceToPass=abs(p.x-.14);
    float snow=fbm(p*vec2(76.,27.)+vec2(0.,7.*noise2(p*22.)));
    for(int i=0;i<3;i++){
        float k=float(i);
        float x=p.x+17.31*k;
        float rise=smoothstep(.07+k*.16,.96,distanceToPass);
        float top=.042-k*.033+rise*(.07+.141*noise1(x*7.2)) +ridge(x*17.6)*(.58+.65*rise);
        float mask=1.-smoothstep(-.0004,.0014,p.y-top);
        float m=gauss((top-p.y)*32.);
        float fleck=smoothstep(.5,.86,snow+.13*m-.09*k);
        vec3 mineral=vec3(.014,.025,.051)*exp(-1.8*k);
        mineral+=vec3(.055,.091,.13)*fleck*m*(.44+.45*lev.y)*exp(-.7*k);
        sky=mix(sky,mineral,mask);
    }
    float fog=exp(-p.y*39.)*(.3+.77*n);
    sky+=fog*(vec3(.025,.059,.084)+.23*glow);
    fragColor=TDOutputSwizzle(vec4(sky,1.));
}
