// FOLIO   /   pressed fibre, ink, and brass
flat in mat3 basis;
flat in vec4 tone;
flat in vec4 shape;
flat in vec4 extra;
in vec2 plane;
in vec3 worldP;
in vec3 normalP;
in vec2 leafUV;
in vec2 margin;
layout(location=0) out vec4 fragColor;
float sat(float a){return clamp(a,0.,1.);}
float sq(float a){return a*a;}
float line(float x,float w,float s){return 1.-smoothstep(w-s,w+s,abs(x));}
float film(vec2 uv){
    vec3 p=fract(vec3(uv.xyx)*vec3(.1031,.11369,.13787));
    p+=dot(p,p.yzx+19.19);
    return fract((p.x+p.y)*p.z);
}
vec3 metal(vec3 n,vec3 r,float soft){
    float key=exp(-sq((r.x+.37)*3.))*smoothstep(-.05,.33,r.y);
    float light=pow(sat(dot(r,normalize(vec3(-.74,.58,.34)))),9.);
    float sky=.5+.5*r.y;
    return vec3(1.,.67,.25)*(.021+.45*sky*sky+.19*soft+2.7*light)+vec3(1.,.84,.51)*(1.2*key+.42*pow(sat(1.-abs(n.z)),1.3));
}
void main(){
    TDCheckDiscard();
    float z=worldP.z;
    float k=gl_FragCoord.z<.5?.14:-.14;
    float kind=shape.x;
    vec3 V=normalize(vec3(0.,0.,4.8)-worldP);
    vec3 L=normalize(vec3(-.61,.81,.63));
    vec3 p=tone.rgb;
    vec3 c=vec3(0.);
    float cover=1.;
    if(kind==8.){
        vec3 N=normalize(normalP);
        if(dot(N,V)<0.)N=-N;
        float pencil=leafUV.x;
        float v=leafUV.y;
        float u=shape.y;
        float side=shape.z;
        float id=shape.w;
        float a=min(.3,max(.00077,fwidth(v)*.69));
        float b=min(.36,max(.00077,fwidth(pencil)*.69));
        float cut=line(pencil,.009,b);
        float edge=line(abs(pencil)-1.,.011,b);
        float end=line(v-1.,.004,a);
        float spine=pow(1.-v,1.4);
        float wall=1.-smoothstep(.0,.7,v);
        float thread=.5+.5*cos(v*981.+1.7*cos(28.*pencil));
        float grain=film(floor(vec2(pencil*130.,v*397.))+213.72*id);
        float comb=.5+.5*cos(89.*pencil+5.*v+sin(v*19.));
        float weave=1.+.05*(grain-.5)+(.135*comb+.061*thread-.105)*(1.-smoothstep(.012,.038,a));
        float lambert=sat(dot(N,L));
        float back=pow(sat(dot(N,-L)),2.);
        float flatness=sat(abs(dot(V,N)));
        float rim=pow(1.-flatness,3.);
        float bevel=sat(edge+.58*end+.36*cut);
        vec3 R=reflect(-V,N);
        vec3 leaf=metal(N,R,lambert);
        // The denser ink in the gutter catches very little fill. The
        // pigment becomes brighter where the paper thins at the cut.
        float salt=pow(sat(.5+.5*pencil),3.);
        float dry=pow(sat(v),4.);
        float shadow=(.061+.68*dry+.43*pow(abs(pencil),2.))*(1.-.61*spine);
        vec3 tint=side<.5?vec3(.008,.083,.21):vec3(.84,.151,.026);
        vec3 ink=mix(p,p*tint,.29*wall);
        vec3 ambient=vec3(.92,.93,1.04)*(.10+.24*lambert+.21*back);
        vec3 bounced=vec3(1.,.73,.51)*(.1+.54*sat(-N.y));
        vec3 soft=vec3(1.,.97,.91)*(.59+.93*lambert+.49*back);
        c=ink*(ambient+shadow*(soft+.21*bounced))*(.65+.31*v+tone.w);
        c+=ink*dry*(.22+.71*lambert);
        c+=tint*(.004+.051*shadow)*rim;
        c+=vec3(.006,.006,.009)*pow(sat(dot(R,L)),12.)*(.45+shadow);
        c*=weave*(1.-.24*cut);
        c+=mix(tint,vec3(.80,.80,.72),.52)*bevel*(.005+.080*shadow+.016*tone.w);
        c+=vec3(1.,.86,.61)*end*(.042+.165*dry+.064*salt);
        // Sparse metallic leaves are interleaved with the pigment. Ruled
        // lines on the fore-edge break up where the paper curves away.
        if(extra.z>.5)c=leaf*(.10+.66*shadow)*weave;
        float accent=line(v-.964,.0019,a)+.6*line(v-.945,.0011,a);
        float fillet=line(abs(pencil)-.84,.006,b);
        float rule=line(abs(pencil)-.946,.0051,b);
        float border=line(v-.81-.036*sin(pencil*2.7),.0024,a);
        c+=mix(leaf,p,.55)*rule*.13*(1.-wall);
        c+=mix(leaf,p,.78)*border*.22*pow(margin.x,2.);
        c*=.62+.51*mix(lambert,1.,.43)+.13*dry;
        if(mod(id,19.)<1.)c+=leaf*line(pencil,.008,b)*.6;
        if(mod(id,11.)<1.)c+=leaf*(accent+.26*fillet)*.86;
        c*=.7+.45*smoothstep(-.4,.44,z);
    }else{
        float r=dot(plane,plane);
        if(kind==4.){
            if(r>=1.)discard;
            float f=clamp((1.-r)*max(1.53,.98/extra.z),0.,1.);
            c=p*(.45+.74*tone.w);
            cover=extra.x*f*extra.w;
        }else{
            vec3 n;
            float dz;
            if(kind==0.){
                if(r>=1.)discard;
                dz=sqrt(1.-r);
                n=vec3(plane,dz);
            }else{
                // Analytic ray-box intersection with a fine bevel.
                vec3 O=transpose(basis)*vec3(plane,0.);
                vec3 D=transpose(basis)*vec3(0.,0.,1.);
                vec3 extent=vec3(1.16,.085+.64*extra.y,.051+.091*extra.y);
                vec3 d0=(-extent-O)/D, d1=(extent-O)/D;
                vec3 lo=min(d0,d1), hi=max(d0,d1);
                dz=min(hi.x,min(hi.y,hi.z));
                if(max(lo.x,max(lo.y,lo.z))>dz)discard;
                vec3 loc=O+dz*D;
                n=basis*normalize(max(abs(loc)-extent+.045,.00001)*sign(loc));
            }
            z+=shape.y*dz;
            float lambert=sat(dot(n,L));
            c=p*(.18+.83*lambert+.13*tone.w);
            if(tone.g>.2)c=metal(n,reflect(-V,n),lambert)*(.58+.39*tone.w);
            c+=vec3(.94,.75,.51)*pow(sat(dot(L,reflect(-V,n))),33.)*.61;
        }
    }
    gl_FragDepth=.5+z*k;
    // Reserve the last quarter of alpha for partial coverage of dust.
    float alpha=.399-.188*z;
    if(cover<.999)alpha=.76+.21*(1.-cover);
    fragColor=TDOutputSwizzle(vec4(max(c,vec3(0.)),clamp(alpha,.023,.975)));
}