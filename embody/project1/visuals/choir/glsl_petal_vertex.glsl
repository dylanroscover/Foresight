// NACRE   /   the grid's Z slices are separate leaves.
// Low hits open the iris. Mids displace the folds. High hits ignite their rims.
#ifdef TD_VERTEX_SHADER
uniform sampler2D sMusic;
uniform vec4 uStage;
out vec3 wP;
out vec3 norm;
out vec4 tissue;
out vec3 pigment;
const float TAU=6.28318530718;
mat2 rot(float a){float c=cos(a),s=sin(a);return mat2(c,s,-s,c);}
vec4 sampleRow(int j,float x){
    return textureLod(sMusic,vec2(.5+255.*clamp(x,0.,1.),float(j)+.5)/vec2(256.,12.),0.);
}

uniform sampler2D sGesture;
vec4 impulse(float seconds,int row){
    return textureLod(sGesture,vec2((.5+255.*clamp(seconds/2.4,0.,1.))/256.,(float(row)+.5)/4.),0.);
}
vec4 music(int key){return texelFetch(sGesture,ivec2(key,3),0);}

float phi, t, size, curling, bloom, pleat, sweep, tilt, lean, wind, mouth, high, lift, petal;
vec3 shift;

// The same skew is applied to all 88 leaves. Neighbours can fan apart
// and close without crossing through one another at the root.
vec3 form(float u,float v){
    float s=.5-.5*cos(u*3.14159265);
    float bell=.002+sin(u*3.14159265);
    float x=phi*3.+.29*t;
    float rib=sin(x-2.8*s+.56*wind);
    float roll=sin(phi*2.-1.92*s-sweep);
    float inner=.055+.198*mouth;
    float radius=inner+s*(size+.108*rib+.058*roll+.14*pleat);
    float z=(s-.46)*(.68-1.24*bloom)+.14*sin(4.9*s-1.36*bloom);
    z+=.19*rib+(.15+.13*wind)*roll;
    z+=s*(.255*pleat+.187*lift+.094*petal);
    float breadth=bell*(.30+.079*s+.105*bloom+.065*high);
    z+=v*breadth+.062*sin(5.*phi+2.8*s+t)*s;
    float a=phi+curling*radius+.30*sin(4.6*radius+.55*t)+.65*z;
    radius*=1.+.078*sin(3.*a+wind-.56*z)+.055*z;
    vec3 p=vec3(rot(a+lean)*vec2(radius,0.),z);
    p.yz=rot(tilt)*p.yz;
    p.xy=rot(-.47+.27*wind+.08*lift)*p.xy;
    p*=.669+.052*(tilt-.8);
    p.x*=1.335;
    p+=shift;
    // A soft perspective limit keeps the wide poses inside the mat.
    float lim=(4.8-p.z)*.218;
    float v0=max(0.,abs(p.y)-lim*.73);
    p.y-=sign(p.y)*(v0-.27*lim*tanh(v0/(.27*lim)));
    return p;
}
void main(){
    vec3 g=TDPos()+.5;
    float u=g.x,v=g.y*2.-1.;
    float j=round(g.z*87.);
    phi=TAU*j/88.;
    vec4 beat=music(1),bar=music(2),phrase=music(3),immediate=music(4);
    vec4 pulse=music(5),flow=music(6),arc=music(8),coast=music(9);
    vec4 pan=music(0);
    t=.52*flow.y+.17*flow.w;
    float sector=phi+1.4*phrase.z;
    // A mid hit runs around the cup in both directions. The gold edge
    // gets there first, then the heavier coloured leaf follows it.
    float d=.5-.49*cos(sector);
    float lag=.032+.538*d;
    vec4 travelling=impulse(lag,2);
    vec3 gleam=impulse(.49*d,1).rgb;
    float stripe=.5-.499*cos(phi*2.+.19*flow.w);
    vec4 spectrum=sampleRow(9,stripe);
    float wave=sampleRow(7,(2.+253.*(.87/1.35)*d)/255.).x;
    float open=clamp(.045+.65*pulse.x+.24*coast.x+.179*coast.w+.21*arc.x-.18*arc.y,0.,1.);
    mouth=clamp(.084+.66*open+.145*(beat.z+.8)+.076*bar.y,0.,1.);
    bloom=clamp(.08+.83*open+.31*travelling.x-.09*beat.z,0.,1.);
    size=.991+.206*open+.063*coast.w+.085*arc.r;
    // Opposing slopes are driven by the bar phase, not a free rotation.
    sweep=.49*flow.w+1.1*bar.w;
    petal=sin(6.*phi+1.87*t);
    pleat=.72*travelling.y+.25*travelling.w+.46*wave-.105;
    wind=.63*bar.w+.32*phrase.x;
    float nod=sin(2.*phi)*beat.w+cos(2.*phi)*beat.z;
    lift=nod*.51+.41*petal*spectrum.g+.85*travelling.x;
    high=travelling.b;
    curling=2.60-.45*open+.29*bar.z-.24*arc.r;
    lean=.19*flow.w+.24*phrase.w+.18*bar.y+.19*coast.x;
    tilt=.77+uStage.y*(.265*bar.z+.27*phrase.y-.108*arc.r)+.065*beat.z;
    shift=vec3(.13*phrase.z+.046*pan.z,.033*bar.x-.02,.026+.146*arc.x+.09*coast.x);
    vec3 p=form(u,v);
    float m=clamp(u,.003,.997);
    vec3 n=cross(form(m+.001,v)-form(m-.001,v),form(m,v+.002)-form(m,v-.002));
    norm=n*inversesqrt(max(1.e-22,dot(n,n)));
    tissue=vec4(u,v,phi,bloom);
    pigment=vec3(gleam.g+.65*gleam.b+.31*gleam.r,wave,spectrum.g+.49*coast.r);
    vec4 world=TDDeform(p);
    wP=world.xyz;
    gl_Position=TDWorldToProj(world);
}
#endif

#ifdef TD_PIXEL_SHADER
in vec3 wP;
in vec3 norm;
in vec4 tissue;
in vec3 pigment;
layout(location=0) out vec4 fragColor;
void main(){
    TDCheckDiscard();
    float u=tissue.x, v=tissue.y, a=tissue.z;
    vec3 N=norm*inversesqrt(max(1.e-10,dot(norm,norm)));
    vec3 V=normalize(vec3(0.,0.,4.8)-wP);
    if(dot(N,V)<0.)N=-N;
    vec3 K=normalize(vec3(-.72,.76,.48)), F=normalize(vec3(.86,.08,.7));
    float b=abs(v);
    float ao=smoothstep(.29,1.22,b+.41*u);
    float edge=1.-smoothstep(.002,.017,1.-b);
    float graz=pow(1.-clamp(dot(N,V),0.,1.),4.);
    float key=.5+.5*dot(N,K);
    float fill=max(0.,dot(N,F));
    float hot=pow(max(0.,dot(N,normalize(K+V))),55.);
    vec3 R=reflect(-V,N);
    float window=exp(-pow(abs(R.x-.39)*4.,2.))*smoothstep(-.64,.18,R.y);
    float cut=exp(-pow(abs(R.y-.44)*22.,2.));
    float spill=.115+1.1*key*key+.23*fill;
    float s=smoothstep(.53,1.06,u+.119*cos(3.*a)+.125*v+.166*(.48-tissue.w));
    vec3 scarlet=mix(vec3(.013,.00016,.0014),vec3(.97,.006,.012),u*u*u);
    vec3 porcelain=vec3(1.,.858,.72);
    float threads=sin(v*253.+2.3*sin(17.*u)+.65*sin(v*81.))*exp(-18.*fwidth(v));
    vec3 base=mix(scarlet,porcelain,s);
    base*=1.+.065*threads;
    float sheen=(.31*window+.7*hot+.18*cut+.16*graz)*(.034+.93*ao);
    vec3 c=base*spill*(.027+.97*ao);
    c+=vec3(.86,.77,.72)*sheen*.35;
    c+=vec3(1.,.064,.029)*pow(b,7.)*.12*(.46+pigment.z);
    float leaf=pow(.5+.5*cos(8.*a),10.);
    // Fine gilded double line travels all the way around the exposed rim.
    float line=abs(b-.923);
    float thread=1.-smoothstep(.002,.003+fwidth(b),line);
    float foil=smoothstep(.76,.91,b)*leaf;
    vec3 metal=vec3(1.,.52,.14)*(.15+window*.6+cut*1.6+hot+graz*.8);
    c=mix(c,metal,foil*.8+thread*.46);
    float echo=pigment.x+.57*pigment.y;
    float run=pow(.5+.5*cos(17.*u+5.*a),4.);
    c+=vec3(1.,.39,.088)*edge*(.11+3.2*run*echo+.38*leaf);
    c+=vec3(.85,.32,.16)*ao*echo*(.012+.12*leaf+.031*run);
    c+=vec3(1.,.44,.074)*thread*echo*echo*.85;
    c+=vec3(1.,.106,.018)*ao*run*pow(clamp(1.-b,0.,1.),2.)*echo*.118;
    fragColor=TDOutputSwizzle(vec4(c,clamp(.5-.24*wP.z,.05,.95)));
}
#endif
