// Cross in display-like light to keep an ivory scene from washing out
// a dark one as soon as the dissolve starts. Both endpoints remain HDR.
uniform float uMix;
out vec4 fragColor;
void main(){
    vec3 a=max(vec3(0.),texture(sTD2DInputs[0],vUV.st).rgb);
    vec3 b=max(vec3(0.),texture(sTD2DInputs[1],vUV.st).rgb);
    vec3 stage=mix(sqrt(a),sqrt(b),uMix);
    fragColor=TDOutputSwizzle(vec4(stage*stage,1.));
}
