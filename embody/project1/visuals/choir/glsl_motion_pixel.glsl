// One twelve-row memory, no frame images in the loop.
// The first four rows preserve attacks for the light. Two further leaky
// integrators limit acceleration of structures and the camera, respectively.
// Signal and memory are bounded. Old state decays even during silence.
uniform float uStep;
out vec4 fragColor;
void main(){
    ivec2 i=ivec2(gl_FragCoord.xy);
    vec4 past=texelFetch(sTD2DInputs[1],i,0);
    vec4 target=vec4(0.);
    float dt=clamp(uStep,1./144.,1./40.);
    vec4 tau=vec4(.075);
    if(i.y<4){
        target=texelFetch(sTD2DInputs[0],i,0);
        tau=mix(vec4(.064),vec4(.019),greaterThan(target,past));
        if(i.y==3 && i.x==0)tau.xy=vec2(.11,.082);
    }else{
        target=texelFetch(sTD2DInputs[1],i-ivec2(0,4),0);
        if(i.y<8)tau=vec4(.044);
    }
    vec4 c=mix(target,past,exp(-dt/tau));
    fragColor=TDOutputSwizzle(clamp(c,vec4(-1.),vec4(1.)));
}
