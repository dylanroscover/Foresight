// NOCTILUCA    /    pitch, actual hit history and metrical motion.
// R0 spectrum. R1 & R2 the last 2.4 seconds of gestures, light and mass.
// R3 beat phase, bar turn, phrase, return springs and momentum in seconds.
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


// Choir uses eight cells per voice after the transport on row three.
// Local light, local stroke, sustained strength and propulsive phase.
// Energy travels through a cascade of dampers from the rim to the tip.
vec4 choir(int k,vec4 past){
    int part=(k-16)/8;
    int delay=(k-16)%8;
    if(delay>0) return to(past,last(k-1,3),.062+.022*float(delay));
    float signal=0.,sustain=0.;
    if(part<4){
        // Kick, snare, bass and hat. The spectrum can start a stroke before
        // the instrument label arrives. A named hit accents that same stroke.
        int instrument=part<2?part:(part==2?3:2);
        float onset=0.;
        for(int j=0;j<min(fs_event_count(),32);j++){
            FsEvent event=fs_event(j);
            if(event.age>.54) break;
            float named=fs_px(j,FS_ROW_EVENTS+10+instrument);
            float tail=exp(-max(0.,event.age-.070)*(part==2?13.:17.));
            onset=max(onset,tail*named*(.73+.67*event.strength));
        }
        vec4 hit=last(0,1);
        float level=(part==0?fs(FS_LEVEL_LOW):part==1?fs(FS_LEVEL_MID):part==2?.44*fs(FS_LEVEL_LOW)+.32*fs(FS_LEVEL_LOWMID)+.24*fs_band(6):fs(FS_LEVEL_HIGH));
        float attack=part==0?hit.x:part==1?hit.y:part==2?sat(2.4*(level*power-past.z)):hit.z;
        signal=max(onset*power*(part==2?.73:1.),attack*(part==0?1.28:part==2?1.:.63));
        sustain=level*power;
    }else if(part<18){
        // The 64 logarithmic spectrum bins go to fourteen contiguous sections.
        int lo=(part-4)*64/14, hi=(part-3)*64/14;
        float peak=0.;
        for(int i=lo;i<hi;i++){
            float a=fs_band(i);
            peak=max(peak,a);
            sustain+=a;
        }
        sustain=power*mix(sustain/float(hi-lo),peak,.31);
        signal=2.6*max(0.,sustain-past.z)+.29*sustain;
    }else{
        // In the last rank each body follows one of the twelve note classes.
        sustain=fs_note(part-18)*smoothstep(.013,.39,fs(FS_ENERGY))*power;
        signal=max(0.,sustain-past.z)*2.28+.29*sustain;
    }
    float fire=sat(signal);
    float light=mix(fire,past.x,exp(-dt/(fire>past.x?.021:.062)));
    float thrust=sat(smoothstep(.16,.96,light)*.91+past.z*(part==2?.40:.15));
    float muscle=mix(thrust,past.y,exp(-dt/(thrust>past.y?.042:.098)));
    float bed=mix(sat(sustain),past.z,exp(-dt/.18));
    float phase=past.w+dt*(.28+.082*float(part%6)+1.36*muscle+bed*.57);
    return vec4(light,muscle,bed,phase);
}

vec4 measure(int k,vec4 past){
    if(k>=16)return choir(k,past);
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
    return vec4(0.);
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
