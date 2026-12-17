// Nacre | soft studio sweep and a narrow focal plane.
// Alpha holds camera-relative depth. Do not pull a distant sample through
// an in-focus edge. A far petal can only bleed into another blurred one.
out vec4 fragColor;

float bell(vec2 p){return exp(-dot(p,p));}
vec3 room(vec2 p){
    vec3 paper=mix(vec3(.60,.48,.41),vec3(1.48,1.35,1.17),smoothstep(-.48,.42,p.y+.3*p.x));
    paper+=vec3(.55,.6,.66)*bell((p-vec2(-.54,.14))*vec2(1.91,2.08));
    paper*=1.-.24*bell((p-vec2(.04,-.37))*vec2(2.05,8.3));
    paper*=1.-.32*bell((p-vec2(.025,-.425))*vec2(3.1,18.));
    return paper;
}
vec3 illuminate(vec4 c,vec3 bg){
    return mix(c.rgb,bg,smoothstep(.9,.989,c.a));
}
void main(){
    vec2 uv=vUV.st, pixel=uTDOutputInfo.res.xy;
    vec2 p=(uv-.5)*vec2(uTDOutputInfo.res.z*pixel.y,1.);
    vec4 mid=texture(sTD2DInputs[0],uv);
    float r=abs(mid.a-.365);
    float width=.00006+smoothstep(.023,.375,r)*.0059;
    vec3 bg=room(p), col=illuminate(mid,bg);
    float total=1.;
    if(r>.029){
        vec2 ring=vec2(.9,.43589);
        for(int j=0;j<16;j++){
            ring=mat2(-.737369,.67549,-.67549,-.737369)*ring;
            vec2 d=ring*sqrt((float(j)+.5)/16.)*width;
            vec4 q=textureLod(sTD2DInputs[0],uv+d*vec2(pixel.x/pixel.y,1.),0.);
            float w=1.-.85*smoothstep(.043,.28,abs(q.a-mid.a));
            col+=illuminate(q,bg)*w;
            total+=w;
        }
    }
    fragColor=TDOutputSwizzle(vec4(col/total,1.));
}
