// FOLIO   /   contact shading, paper and cast shadows
out vec4 fragColor;
float sq(float x){return x*x;}
float sat(float a){return clamp(a,0.,1.);}
float cover(vec4 s){return 1.-smoothstep(.76,.975,s.w);}
vec4 at(vec2 q){return textureLod(sTD2DInputs[0],q,0.);}
void main(){
    vec2 q=vUV.st,p=q-.5;
    vec4 a=at(q);
    float vignette=dot(p,p);
    vec3 paper=vec3(1.,.954,.856)*(.921-.23*vignette+.07*dot(p,vec2(-1.,1.)));
    vec3 c=a.xyz;
    float opacity=cover(a);
    if(opacity<1.){
        float umbra=0.;
        vec2 dir=vec2(.6,.8);
        for(int n=0;n<24;n++){
            dir=mat2(-.73737,.67549,-.67549,-.73737)*dir;
            float f=(float(n)+.4)/24.;
            vec4 b=at(q+vec2(-.039,.066)+dir*.118*sqrt(f));
            umbra+=cover(b)*(.30+.69*sat(b.a*2.))*(1.-f*.65);
        }
        float scatter=exp(-10.*dot(p-vec2(.061,-.095),p-vec2(.061,-.095)));
        paper*=exp(-vec3(1.1,1.05,.94)*(.042*umbra+.23*scatter));
        c=mix(paper,c,opacity);
    }
    if(a.a<.74){
        float shadow=0.,weights=0.;
        vec3 gi=vec3(0.);
        vec2 x=vec2(.63,.78);
        for(int i=0;i<26;i++){
            x=mat2(-.73737,.67549,-.67549,-.73737)*x;
            float f=(float(i)+.5)/26.;
            float r=.002+.055*f*f;
            vec4 s=at(q+x*r);
            float dz=a.a-s.a;
            float w=smoothstep(.19,1.99,dz/(r+.0003))*(1.-smoothstep(.043,.17,dz));
            w*=1.-f*.51;
            shadow+=w;
            weights+=1.-f*.51;
            gi+=min(s.rgb,vec3(.95))*w;
        }
        c*=exp(-2.97*shadow/weights);
        c+=gi/weights*.031;
        c=mix(c,paper*.46,.025*smoothstep(.44,.63,a.a));
    }
    fragColor=TDOutputSwizzle(vec4(c,1.));
}