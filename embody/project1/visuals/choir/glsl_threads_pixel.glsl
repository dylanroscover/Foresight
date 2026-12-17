in vec3 flux;
layout(location=0) out vec4 fragColor;
void main(){
    TDCheckDiscard();
    vec2 d=gl_PointCoord.xy*2.-1.;
    float r=dot(d,d);
    fragColor=TDOutputSwizzle(vec4(flux*max(0.,exp(-4.*r)-.01832),1.));
}
