uniform sampler2D sScore;
uniform vec4 uInstrument;   // aperture in pixels, size of core, throws, filaments
flat out mat3 basis;
flat out vec4 tone;
flat out vec4 shape;
flat out vec4 extra;
out vec2 plane;
const float T=6.28318530718;
vec4 data(int k,int y){return texelFetch(sScore,ivec2(k,y),0);}
vec4 control(int k){return data(k,3);}
float sat(float a){return clamp(a,0.,1.);}
vec3 hash3(uint x){
    uvec3 v=uvec3(x,x*99991u,x+7919u);
    v=v*1664525u+1013904223u;
    v.x+=v.y*v.z;v.y+=v.z*v.x;v.z+=v.x*v.y;
    v^=v>>16u;
    v.x+=v.y*v.z;v.y+=v.z*v.x;v.z+=v.x*v.y;
    return vec3(v)*2.32830644e-10;
}
mat2 rot(float a){float s=sin(a),c=cos(a);return mat2(c,s,-s,c);}
mat3 orient(vec3 a){
    vec3 s=sin(a),c=cos(a);
    return mat3(vec3(c.y*c.z,c.y*s.z,-s.y),
        vec3(s.x*s.y*c.z-c.x*s.z,s.x*s.y*s.z+c.x*c.z,s.x*c.y),
        vec3(c.x*s.y*c.z+s.x*s.z,c.x*s.y*s.z-s.x*c.z,c.x*c.y));
}
// FOLIO   /   cyanotype, vermilion & metal leaf
// Each section consists of individually twisted leaves. Each leaf has a
// true centre fold, a different spectral response and a moving free end.
out vec3 worldP;
out vec3 normalP;
out vec2 leafUV;
out vec2 margin;
vec3 INK=vec3(.0006,.0015,.005);
vec3 AZURE=vec3(.0014,.037,.132);
vec3 CADMIUM=vec3(.79,.034,.004);
vec3 RED=vec3(.101,.001,.001);
vec3 PEARL=vec3(.94,.89,.74);
vec3 FOIL=vec3(.72,.393,.12);
vec4 band(float x){return textureLod(sScore,vec2((.5+255.*sat(x))/256.,.5/6.),0.);}
vec3 ambientMove(vec3 p,vec4 phrase,vec4 meter,vec4 amp){
    p.xy+=vec2(.044*phrase.w+.021*amp.z,.035*phrase.x);
    p.xy=rot(.089*meter.z+.092*phrase.z)*p.xy;
    return p;
}
// Parameters are constant along one leaf, so adjoining cells meet exactly.
struct Leaf{
    vec3 root;
    vec3 axis;
    vec3 ortho;
    vec3 front;
    float spread;
    float tilt;
    float turn;
    float sag;
    float slip;
    float stem;
    float size;
    float bias;
};
vec3 surface(Leaf l,vec2 uv){
    float v=uv.y;  // from the sewn binding to the outer edge
    float w=uv.x;  // either side of the fold
    float a=l.tilt+l.turn*(.2*v+.80*v*v);
    float s=sin(a),c=cos(a);
    vec3 down=c*l.axis+s*l.front;
    vec3 normal=c*l.front-s*l.axis;
    float width=l.spread*(.28+.72*sin(1.88*v))*(1.-.084*v*v);
    // A calligraphic curve with a concave tip, an asymmetric cut
    // and a slightly rolled lip along one side.
    float lip=v*v*v;
    float lengthwise=v*inversesqrt(1.+.16*l.turn*l.turn*v*v);
    lengthwise+=lip*(.009*w*w+.055*l.bias*w);
    float r=lengthwise*l.size;
    float bend=l.sag*v*v*(1.-.43*v);
    float shift=l.slip*v*v+l.stem*v;
    vec3 p=l.root+r*down+l.ortho*shift+normal*bend;
    p+=width*(w*normal+l.ortho*(.158*abs(w)+.075*w*w+.27*l.bias*w));
    return p;
}
void main(){
    vec3 g=TDPos();
    int id=int(round((g.z+.5)*61439.));
    vec4 amp=control(0),clock=control(1),meter=control(2),phrase=control(3);
    vec4 drum=control(4),pulse=control(5),flow=control(6),cue=control(8),low=control(9);
    vec3 r=hash3(uint(id)+71u), q=hash3(uint(id)+17104u), h=hash3(uint(id)+174136u);
    float t=flow.x;
    float drive=.5*pulse.r+.5*drum.r;
    vec3 p=vec3(0.),ang=vec3(0.),color=vec3(1.);
    float size=0.,light=0.,kind=0.,variant=r.x,anim=0.;
    float d=1.;
    mat3 world=orient(vec3(.52+.33*phrase.z+.16*meter.y,.44+.42*sin(flow.w)+.18*meter.x,-.42+.23*phrase.x));
    mat3 orientation=mat3(1.);
    worldP=vec3(0.); normalP=vec3(0.); leafUV=vec2(0.);margin=vec2(0.);
    // 192 leaves, each with four facets across and 24 running lengthwise.
    if(id>=24576 && id<43008){
        int j=(id-24576)/96;
        int vtx=(id-24576)%96;
        int part=j<112?0:1;
        float u=part==0?float(j)/111.:float(j-112)/79.;
        float b=float(part), signSide=1.-2.*b;
        float f=sin(3.1415926*u);
        float phi=flow.w*.85+.47*flow.y;
        float full=pow(sat(mix(drive,pulse.x,.62)*1.22),1.29);
        float wave=textureLod(sScore,vec2((.5+255.*(.035+.225*u))/256.,2.5/6.),0.).r;
        vec4 spectrum=band(u);
        float resonance=sat(.6*spectrum.z+.4*spectrum.y);
        // The opening is quick and the outer lip lags by a damped impulse.
        float open=part==0?full:.54*full+.76*pulse.g;
        float surge=part==0?cue.x:cue.x*.83;
        float wide=.83+.105*sin(.64*phi+.56)+.40*open+.36*surge-.16*cue.y;
        float a=(part==0?.52:4.34)+u*(4.01+.66*wide+.67*signSide);
        a+=.34*cos(.61*flow.w+b*1.7)+.19*meter.x+.42*phrase.y;
        a-=.26*open*(1.-u)+.31*surge;
        vec3 axis=vec3(cos(a),sin(a),0.),side=vec3(-sin(a),cos(a),0.);
        float fan=pow(max(0.,f),.69);
        float radius=.071+.107*u+.038*sin(5.*u+phi*.84);
        radius+=open*.109+.166*surge+.012*resonance;
        vec3 root=axis*radius;
        root.xy+=vec2(-.064,-.034)*signSide;
        root.z=.061+.16*sin(1.07*a-flow.w*.67)+.095*cos(6.*u+phi*.23)+.083*signSide;
        float fold=.31+.67*sin(6.03*u+.66*phi+2.92*b)+.12*cos(9.*u-.4*phi);
        float grip=.66*sin(5.*u-.55*phi)+.24*sin(12.*u+.21*phi);
        float lean=fold+.691*open-.295*low.r+.088*resonance+signSide*.36*surge;
        float roll=grip+.23*meter.y+.218*signSide+wave*.43-.33*surge;
        float phase=9.51*u+.56*flow.x+1.23*b;
        float tension=sin(phase)+.79*cos(6.5*u-.51*flow.z);
        float ext=(.17+.45*fan+.068*tension+.067*resonance+.082*wave)*(.81+.17*wide+.097*open);
        ext*=1.-.32*b;
        Leaf l;
        l.root=root;
        l.axis=axis;
        l.ortho=side;
        l.front=vec3(0.,0.,1.);
        l.tilt=lean;
        l.turn=roll;
        l.sag=.072*tension+.083*wave;
        l.spread=(.034+.175*fan)*(1.1+.29*resonance+.16*open-.15*b);
        l.slip=.019+.17*fan*(.72+.76*cos(5.*u+phi*.52))+.14*open;
        l.stem=.162+.143*sin(u*5.21+.47*phi)-.061*wave;
        l.size=ext;
        l.bias=sin(u*5.2+.39*phi+3.*b);

        vec2 uv=(vec2(vtx%4,vtx/4)+g.xy+.5)/vec2(4.,24.);
        uv.x=uv.x*2.-1.;
        vec3 obj=surface(l,uv);
        vec3 uu=surface(l,uv+vec2(.001,0.))-surface(l,uv-vec2(.001,0.));
        vec3 vv=surface(l,uv+vec2(0.,.002))-surface(l,uv-vec2(0.,.002));
        mat3 pose=orient(vec3(.41*cos(.76*flow.w)+.19*meter.w+.29*signSide,
                .44*sin(.54*flow.y)+.31*phrase.z-.17*signSide,.29+.125*sin(.5*flow.z)));
        float scl=uInstrument.y*.846*(1.-.128*surge-.058*open);
        p=ambientMove(pose*obj*scl,phrase,meter,amp);
        vec3 normal=pose*normalize(cross(uu,vv));
        normal.xy=rot(.089*meter.z+.092*phrase.z)*normal.xy;
        normalP=normal;
        worldP=p;
        leafUV=uv;
        vec3 ink=part==0?mix(INK,AZURE,.016+.984*pow(.5+.5*cos(9.87*u+.3),2.1)):mix(RED,CADMIUM,.086+.914*pow(.5+.5*sin(7.6*u-1.4),1.14));
        float deckle=part==0?smoothstep(.83,.99,u):smoothstep(.51,.985,u);
        ink=mix(ink,PEARL,deckle*deckle);
        if(j==12||j==46||j==84||j==124||j==174)ink=FOIL;
        margin=vec2(.5+.5*cos(phase*1.92),1.);
        shape=vec4(8.,u,b,float(j));
        tone=vec4(ink,.09+.19*pulse.z+.17*spectrum.x+.17*wave);
        extra=vec4(open,fan,float((j==12||j==46||j==84||j==124||j==174)?1:0),hash3(uint(j)).x);
        plane=vec2(0.);
        basis=mat3(1.);
        gl_Position=TDWorldToProj(TDDeform(p));
        return;
    }else if(id<24576){
        int bin=id/192;
        int n=id%192;
        vec4 note=data(bin,4), birth=data(bin,5);
        float age=note.x, strength=sat(note.z);
        int lane=int(round(note.y));
        float life=lane==0?1.67:lane==1?1.42:1.05;
        life*=.65+.65*r.z;
        if(age>=life || strength<.015){gl_Position=vec4(2.,2.,2.,1.);return;}
        // Damp the velocity, never the position. Every launch has fixed
        // stereo pan, timing, seed and musical weight for its full life.
        float force=smoothstep(.06,.78,strength);
        float large=pow(force,.82);
        vec3 stream=hash3(uint(note.w)+119u);
        float hitAngle=(lane==0?.38:lane==1?1.96:1.03)+.37*sin(birth.y*.55)+birth.x*.89;
        float side=float(n%2)*3.141593;
        // The largest accents throw a second fan perpendicular to the first.
        if(n>94)side+=1.570796*smoothstep(.07,.32,birth.w);
        float spin=(lane==1?-1.:1.)*(.68+.69*stream.y);
        float axis=hitAngle+side+.69*(stream.z-.5);
        float tau=age*(1.17+.65*force);
        float path=(1.-exp(-tau*1.67))*.87;
        float width=(.043+.42*q.x*q.x);
        float a=axis+(r.x-.5)*width+.109*sin(9.3*q.y)+spin*path*(.6+q.y);
        float radius=.36+path*(.33+.63*q.z+.37*force);
        float z=(r.y-.55)*(.35+1.85*path)+.17*cos(2.*a+.7*stream.y)-.085;
        p=vec3(radius*vec2(cos(a),sin(a)),z);
        p.y-=.24*age*age*(.3+q.z);
        p.xy+=.083*path*vec2(sin(3.8*age+h.y*T),cos(3.8*age+h.z*T));
        p=world*p;
        p*=1.-.19*cue.y+.064*cue.x;
        p.xy+=vec2(cos(a),sin(a))*.083*force;
        p.z-=.68*(1.-smoothstep(.37,.70,length(p.xy)));
        p.z+=.31*smoothstep(.45,.82,length(p.xy))*(r.z-.54);
        float angleSpeed=(1.5+4.*h.x+7.*force)*age;
        ang=r*T+(h-.5)*(1.-exp(-angleSpeed*.21))*13.;
        ang.z+=a;
        float fade=smoothstep(0.,.054+.038*r.y,age)*(1.-smoothstep(.38,1.,age/life));
        float hierarchy=pow(q.x,8.);
        float scale=.00268+.0052*pow(h.y,3.)+.0096*hierarchy;
        if(n<3)scale=.010+.019*r.x;
        if(n>21)scale*=.59+.55*h.y;
        size=scale*(.335+.97*large)*fade*uInstrument.z;
        size*=smoothstep(.21,.55,length(p.xy))*.71+.29;
        // Torn rectangles and narrow, falling splinters. A few spherical
        // beads describe the weight of the initial attack.
        kind=(lane==2||n>12)?4.:1.;
        if(n==1 && lane!=2 && r.y<.23)kind=0.;
        if(n>32 && n%4==1)kind=1.;
        if(lane==2 && n<7)kind=1.;
        if(n>=10 && n%3==2){
            // Dark strokes stretch tangentially to the sprayed pigment.
            kind=1.;
            ang=vec3(.37*ang.x,.156*ang.y,a+.81*path+.46*(h.y-.5));
            size*=1.23;
        }
        if(lane==0) color=mix(INK,AZURE,.058+.53*q.y*q.y);
        else if(lane==1)color=mix(RED,CADMIUM,.34+.65*r.z);
        else color=h.z>.46?FOIL:INK;
        light=.13+.43*force+.38*exp(-age*9.);
        orientation=orient(ang);
        anim=(n>=10 && n%3==2)?.088:.031+.60*pow(r.y,2.);
        d=1.-smoothstep(.79,1.,age/life);
    }else if(id>=49152){
        // A drop sends a high-speed crown through the slower orbit. The
        // grains on each ballistic jet inherit a common launch direction.
        int rank=(id-49152)/4096;
        int n=(id-49152)%4096;
        vec4 mark=control(12+rank);
        r=hash3(uint(n)+3821u);
        q=hash3(uint(n)+107813u);
        h=hash3(uint(n)+1397u);
        int jet=n/64;
        vec3 nozzle=hash3(uint(jet)+877u);
        float force=sat(mark.y);
        float delay=.012+.071*nozzle.z+.123*r.z;
        float age=mark.x-delay;
        float span=.71+.89*r.x;
        if(age<=0. || force<.013 || age>span){gl_Position=vec4(2.,2.,2.,1.);return;}
        float drag=(1.-exp(-age*(1.7+1.82*nozzle.y)));
        float a=float(jet)*T/64.+mark.z+.081*nozzle.z;
        float direction=(jet%4==0?-1.:1.);
        a+=direction*(.098+.286*q.z)*drag+.018*(r.y-.5);
        float rad=.33+drag*(.45+.24*nozzle.y+.49*q.x+.33*force);
        float depth=(nozzle.x-.5)*1.48+(r.y-.5)*.29;
        p=vec3(cos(a)*rad,sin(a)*rad,depth*drag-.21);
        p.xz=rot(.27*cos(mark.z))*p.xz;
        p.yz=rot(-.31+.18*sin(mark.z))*p.yz;
        p.y-=age*age*.31;
        p.z-=.42*(1.-smoothstep(.28,.57,length(p.xy)));
        float opacity=smoothstep(0.,.049,age)*(1.-smoothstep(.26,1.,age/span));
        float leader=n%64==0?1.:0.;
        size=(.00296+.0067*pow(h.x,5.)+leader*(.008+.019*h.y))*opacity*sqrt(force)*uInstrument.z;
        kind=n%5==0?1.:4.;
        orientation=orient(vec3(2.*q.z+age,age*6.*r.y,a+age*h.z*direction*1.5));
        color=nozzle.x<.48?INK:nozzle.x<.83?FOIL:RED;
        light=.41+.53*force+.48*r.z;
        anim=.14+.45*h.x;
        variant=q.z;
    }else{
        // Two thin orbital scores. A handful of brass filaments turn out
        // of plane, with the spectral energy spread along their lengths.
        int k=id-43008;
        float family=float(k/3072);
        float u=float(k%1024)/1023.;
        float lane=float((k/1024)%3);
        float ph=.5+4.8*u+family*2.97+.33*flow.w+.31*phrase.y;
        vec4 amp=band(u);
        float spread=.5+.5*cos(2.*ph+.21*flow.y);
        float thickness=(.27+.49*amp.z+.24*pulse.y);
        float radius=.708+.088*lane*thickness+.035*cue.x+.11*amp.z+.08*cos(3.*ph+.51*flow.x);
        p=vec3(cos(ph),sin(ph),0.)*radius;
        p.z=.19*sin(2.*ph+family*1.8+flow.w*.53)+.037*lane*spread;
        p.yz=rot((1.-2.*family)*(.65+.34*sin(flow.w*.51+family)))*p.yz;
        p.xy=rot(.46-.99*family+.23*phrase.w)*p.xy;
        p.z-=.25+.31*(1.-smoothstep(.36,.64,length(p.xy)));
        float ridge=smoothstep(.0,.17,u)*smoothstep(0.,.36,1.-u);
        size=(.00164+.00091*pow(q.y,4.)+.0026*pow(r.z,74.))*(.66+.41*spread+.55*amp.y)*ridge;
        kind=4.;
        size*=uInstrument.w*(.73+.31*pulse.z);
        color=lane==0.?FOIL:family<.5?INK:RED;
        light=.26+.83*amp.y;
        // A current of small strokes travels alongside the drawn line.
        float sand=.018+.25*pow(q.x,4.)+.096*pulse.b;
        if(lane==1.){
            p+=sand*(h-.5)*(.11+amp.y+.81*pulse.z);
            size*=.56+1.2*q.z+.83*pow(r.z,5.);
        }
    }
    p=ambientMove(p,phrase,meter,amp);
    worldP=p;
    if(size<.00023 || abs(p.x)>1.84 || abs(p.y)>1.84){gl_Position=vec4(2.,2.,2.,1.);return;}
    float units=(4.8-p.z)*.47138/uInstrument.x;
    float energy=min(1.,size/(.92*units));
    size=max(size,units*.92);
    if(size<units*1.64)kind=4.;
    if(kind==4.){p.z-=1.36*(1.-smoothstep(.65,.91,length(p.xy)));p.xy*=(4.8-p.z)/(4.8-worldP.z);worldP=p;}
    float radius=kind==1.?1.61:1.07;
    plane=g.xy*2.*radius;
    basis=orientation;
    tone=vec4(color,light);
    shape=vec4(kind,size,p.z,variant);
    extra=vec4(energy,anim,units/size,d);
    gl_Position=TDWorldToProj(TDDeform(p+vec3(plane*size,0.)));
}
