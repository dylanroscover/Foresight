uniform float uExposure;
out vec4 fragColor;
float grain(vec2 p){
    vec3 c=fract(p.xyx*vec3(.1031,.1030,.0973));
    c+=dot(c,c.yzx+33.33);
    return fract((c.x+c.y)*c.z);
}
void main(){
    vec2 q=vUV.st;
    vec2 px=uTDOutputInfo.res.xy;
    vec3 mid=texture(sTD2DInputs[0],q).rgb;
    vec3 fringe=texture(sTD2DInputs[0],q+px*vec2(.37,.37)).rgb;
    fringe+=texture(sTD2DInputs[0],q+px*vec2(.37,-.37)).rgb;
    fringe+=texture(sTD2DInputs[0],q+px*vec2(-.37,.37)).rgb;
    fringe+=texture(sTD2DInputs[0],q+px*vec2(-.37,-.37)).rgb;
    vec3 c=max(vec3(0.),mid*.49+fringe*.1275)*exp2(uExposure);
    c=pow(clamp((c*(1.12*c+.58))/(c*(1.12*c+.59)+.283),0.,1.),vec3(.47));
    vec2 pp=gl_FragCoord.xy;
    float g=grain(pp)+.72*grain(floor(pp*vec2(.43,.86)))+.32*grain(floor(pp*vec2(.51,.14)))-1.02;
    c+=(.019+.028*c.g*(1.-c.g))*g;
    fragColor=TDOutputSwizzle(vec4(clamp(c,0.,1.),1.));
}