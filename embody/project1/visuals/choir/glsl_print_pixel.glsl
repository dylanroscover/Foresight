// Print response. Bloom is mixed upstream in scene light.
uniform vec4 uLens; // exposure in stops, grain phase, grain amount
out vec4 fragColor;
void main(){
    vec2 uv=vUV.st, p=uv-.5;
    float rr=dot(p,p);
    vec2 d=p*rr*uTDOutputInfo.res.xy*1.9;
    vec3 c=vec3(texture(sTD2DInputs[0],uv+d).r,texture(sTD2DInputs[0],uv).g,texture(sTD2DInputs[0],uv-d).b);
    c=max(c,vec3(0.))*exp2(uLens.x-.65*rr);
    // A little cross-talk in the shoulder lets bright pigment turn into light.
    float peak=max(c.r,max(c.g,c.b));
    c+=max(vec3(peak-1.15),vec3(0.))*.048;
    c=(c*(2.51*c+.042))/(c*(2.43*c+.59)+.14);
    c=pow(clamp(c,0.,1.),vec3(.454545));
    float grain=fract(52.982*fract(dot(gl_FragCoord.xy+uLens.y,vec2(.06711056,.00583715))));
    c+=uLens.z*(grain-.5)*(.011+.021*c.g*(1.-c.g));
    fragColor=TDOutputSwizzle(vec4(clamp(c,0.,1.),1.));
}
