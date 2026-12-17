// FOLIO   /   timeline of the music, in full precision.
// R0 spectrum. R1 & R2 the last 2.4 seconds of gestures, light and mass.
// R3 musical timing. R4 & R5 keep each launch keyed to the actual hit ID.
#define FS_TEX sTD2DInputs[0]
#include <../../foresight/foresight_glsl>
uniform vec2 uClock;
out vec4 fragColor;
const float TAU=6.28318530718;
float sat(float x){return clamp(x,0.,1.);}
vec4 last(int x,int y){return texelFetch(sTD2DInputs[1],ivec2(x,y),0);}
float dt,power,conf,phase;
vec4 to(vec4 a,vec4 b,float decay){return mix(b,a,exp(-dt/decay));}
vec2 circle(float phase){return vec2(cos(TAU*phase),sin(TAU*phase));}

vec4 impulses(float age){
    vec3 v=vec3(0.);
    // A fast attack on the light, a spring with more inertia for the mass.
    int count=min(96,fs_event_count());
    for(int i=0;i<count;i++){
        if(i>=count) break;
        float h=fs_px(i,FS_ROW_EVENTS)-age;
        if(h>.66)break;
        if(h<-.008) continue;
        int lane=clamp(int(fs_px(i,FS_ROW_EVENTS+1)+.5),0,2);
        float a=fs_px(i,FS_ROW_EVENTS+2),size=fs_px(i,FS_ROW_EVENTS+3);
        float gain=sat(.035+1.11*a+.56*size);
        float env=smoothstep(-.008,.023,h)*exp(-max(0.,h-.023)*(lane==0?9.8:lane==1?13.5:18.));
        v[lane]=max(v[lane],gain*env);
    }
    return clamp(vec4(v,fs_history(FS_H_LEVEL_LOW,age))*power,0.,1.3);
}

vec4 measure(int k,vec4 past){
    float confidence=conf*min(power,1.);
    float energy=sat(fs(FS_ENERGY)*power);
    float beat=phase+min(.22,.047/max(.23,fs_period()));
    float beatInBar=fs(FS_BEAT_IN_BAR);
    float bar=(max(beatInBar,1.)-1.+beat)*.25;
    float phrase=(max(1.,fs(FS_PHRASE_BAR))-1.+bar)*.125;
    float meter=beatInBar>0.?confidence:0.;
    if(k==0)return to(past,vec4(energy,fs(FS_TENSION)*power,fs(FS_PAN)*power,confidence),.125);
    if(k==1)return to(past,vec4(circle(beat)*confidence,circle(2.*bar)*meter),.040);
    if(k==2)return to(past,vec4(circle(bar),circle(.5*(mod(fs(FS_BAR),2.)+bar)))*meter,.097);
    if(k==3)return to(past,vec4(circle(phrase),circle(phrase*2.))*meter,.32);
    vec4 hit=last(0,1), mass=last(0,2);
    if(k==4){
        // Two different time constants produce a firm stroke and soft return.
        float gate=smoothstep(.12,.71,hit.r);
        float pulse=confidence*pow(.5+.5*cos(beat*TAU),2.);
        float tap=max(gate*sat(hit.x*1.29),pulse*(.38+.57*sat(mass.w*1.75)));
        vec4 target=vec4(tap,smoothstep(.27,.95,hit.y),smoothstep(.2,.91,hit.z),mass.w);
        return mix(target,past,exp(-dt/mix(vec4(.084,.083,.051,.12),vec4(.033,.037,.019,.063),greaterThan(target,past))));
    }
    if(k==5)return to(past,last(4,3),.045);
    if(k==6){
        // A key change or a drum fill can change speed but never position.
        vec4 a=last(5,3);
        vec4 r=last(0,3);
        vec4 rate=vec4(.14,.065,.09,.066)+vec4(1.84*a.x+.52*a.w,1.81*a.y+.50*a.z,.66*a.x+1.24*a.z,.31*a.y+.54*a.x);
        rate+=r.x*vec4(.38,.39,.49,.24);
        return past+dt*rate;
    }
    if(k==7){
        float launch=0.;
        for(int j=0;j<min(fs_mark_count(),6);j++){
            vec3 m=fs_mark(j);
            if(m.y!=2.)launch=max(launch,exp(-m.x*1.75)*(m.y==0.?.53+.47*sat(m.z):1.));
        }
        float wind=(fs(FS_WARNING)>.5?1.-smoothstep(.0,2.2,fs(FS_WARNING_NEXT)):0.);
        return to(past,vec4(launch,wind,fs(FS_LEVEL_MID),fs(FS_LEVEL_HIGH))*power,.091);
    }
    if(k==8) return to(past,last(7,3),.108);
    if(k==9) return to(past,last(5,3),.128);
    if(k==10) return to(past,vec4(energy,fs(FS_LEVEL),fs(FS_WIDTH),fs(FS_LOW_END))*power,.245);
    if(k>=12 && k<=14){
        // Each of the latest three marked arrivals gets a separate wave.
        // Match by age as the most recent mark moves down in the list.
        if(fs_mark_count()<=k-12) return vec4(5.,0.,0.,0.);
        vec3 event=fs_mark(k-12);
        if(event.x>2.6 || event.y==2.)return vec4(5.,0.,0.,0.);
        float weight=event.y==0.?(.22+.48*sat(event.z)):1.;
        vec4 packet=vec4(max(0.,event.x),weight*power,last(6,3).w*.47,event.y);
        float best=.105;
        for(int j=12;j<=14;j++){
            vec4 mem=last(j,3);
            float err=event.x-(mem.x+dt);
            if(mem.y>.0 && mem.w==event.y && abs(err)<best){
                packet=mem;
                packet.x+=dt+clamp(err,-.0007,.0007);
                best=abs(err);
            }
        }
        return packet;
    }
    if(k==11){
        float clock=fs(FS_TIME);
        float idle=clock==past.x?min(3.,past.y+dt):0.;
        float playing=clock>past.x?1.:0.;
        return vec4(clock,idle,playing,1.);
    }
    return vec4(0.);
}

vec4 data(ivec2 c){
    int k=c.x,y=c.y;
    float u=float(k)/255.;
    vec4 past=last(k,y);
    if(y==0){
        float a=sat(fs_spectrum(u)*power);
        vec4 target=vec4(a,past.x,past.y,fs_note(k%12)*power);
        return mix(target,past,exp(-dt/vec4(.025,.065,.109,.098)));
    }
    if(y==1)return to(past,impulses(u*2.4),.021);
    if(y==2)return to(past,last(k,1),.063);
    if(y==3)return measure(k,past);
    if(k>127)return vec4(0.);
    // Persist launch conditions when the score advances to the next event.
    vec4 old=last(k,4);
    int n=fs_event_count();
    if(n>0){
        int index=(int(fs_px(0,FS_ROW_EVENTS+9))-k)&127;
        if(index<n){
            FsEvent e=fs_event(index);
            if(e.age<2.88 && (int(e.number)&127)==k){
                // Event IDs are re-used when a file is replayed or sought.
                // Re-arm on an advancing transport, never on a held frame.
                vec4 prev=last(11,3);
                float elapsed=fs(FS_TIME)-prev.x;
                bool fresh=old.x-e.age>.18 && (elapsed>.0001 || elapsed<-.08 || prev.w==0.);
                bool alive=abs(e.number-old.w)<.5 && old.x>0. && !fresh;
                if(y==5){
                    if(alive)return past;
                    vec4 at=last(6,3);
                    return vec4(e.pan,at.x-e.age,at.y-.83*e.age,e.size);
                }
                float age=alive ? min(60.,old.x+dt+clamp(e.age-old.x-dt,-.0007,.0007)) : max(0.,e.age);
                float strength=sat(.03+.91*e.strength+.56*e.size);
                return vec4(age,e.lane,alive?old.z:strength*power,e.number);
            }
        }
    }
    if(y==5)return past;
    old.x=min(old.x+dt,60.);
    if(old.x>3.)old.z=0.;
    return old;
}
void main(){
    dt=clamp(uClock.x,.001,.02083333);
    power=clamp(uClock.y,0.,1.6);
    vec4 answer=vec4(0.);
    if(all(greaterThanEqual(textureSize(FS_TEX,0),ivec2(FS_TEX_W,FS_TEX_H)))){
        conf=smoothstep(.28,.68,fs(FS_CONFIDENCE))*smoothstep(.012,.18,fs(FS_ENERGY));
        phase=fs_beat();
        answer=data(ivec2(gl_FragCoord.xy));
    }
    fragColor=TDOutputSwizzle(answer);
}
