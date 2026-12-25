// Maintain exact integer sums over the previous 47, 111, and 239 columns.
// The CPU adds the current column after this TOP is read back.
layout(location=0) out vec4 fragColor;
vec4 fetchAt(int t,int row){
    return texelFetch(sTD2DInputs[0],ivec2(t%960,4*(t/960)+row),0);
}
int terms(int pos,int lag,bool energy){
    int total=0;
    for(int i=0;i<8;i++){
        for(int r=0;r<4;r++){
            vec4 a=fetchAt(pos-i,r);
            vec4 b=fetchAt(pos-i-lag,r);
            total+=energy ? int(dot(a,a)+dot(b,b)) : int(dot(a,b));
        }
    }
    return total;
}
void main(){
    int y=int(gl_FragCoord.y), x=int(gl_FragCoord.x);
    int lag=x+1+1000*(y%9);
    vec4 meta=texelFetch(sTD2DInputs[0],ivec2(0,40),0);
    vec4 memory=texelFetch(sTD2DInputs[0],ivec2(x,41+y),0);
    bool energy=y>=9;
    int plus=terms(9599,lag,energy);
    ivec3 minusTerms=ivec3(terms(9599-47,lag,energy),terms(9599-111,lag,energy),terms(9599-239,lag,energy));
    ivec3 updated=ivec3(memory.xyz)+ivec3(plus)-minusTerms;
    float tag=(memory.w==max(0.,meta.y-1.)) ? meta.y : -1.;
    fragColor=TDOutputSwizzle(vec4(vec3(updated),tag));
}
