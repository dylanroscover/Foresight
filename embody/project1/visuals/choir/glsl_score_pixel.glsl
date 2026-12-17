// Noctiluca | a small score texture shared by all four scenes.
// Input is the raw out_data TOP. All event work happens here, once per
// time bin, so the cost is independent of output resolution or point count.
#define FS_TEX sTD2DInputs[0]
#include <../../foresight/foresight_glsl>
uniform float uPlay;  // musical response
out vec4 fragColor;

float sat(float x){ return clamp(x,0.,1.); }

// Soft attack, exponential tail. The history follows display time in seconds.
float env(float dt, float decay){
    return smoothstep(-.012,.028,dt)*exp(-max(0.,dt-.022)*decay);
}

vec4 bands(float t){
    return vec4(fs_history(FS_H_LEVEL_LOW,t),fs_history(FS_H_LEVEL_MID,t),
                fs_history(FS_H_LEVEL_HIGH,t),fs_history(FS_H_ENERGY,t));
}
vec4 sound(int k, int row){
    float u=float(k)/255.;
    float age=u*3.2;
    float amp=uPlay;
    if(row==0){
        // Lows, mids, highs and broad dynamics with a 150 ms release.
        vec4 a=vec4(0.);
        float w=1., ww=0.;
        for(int i=0;i<12;i++){
            a+=bands(age+.023*float(i))*w;
            ww+=w;
            w*=.78;
        }
        return clamp(a*(amp/ww),0.,1.);
    }
    if(row==1){
        // Spectral ribs. Preserve the soft shoulders between bands.
        int i=min(int(u*63.),62);
        float f=u*63.-float(i);
        vec3 s=vec3(0.);
        for(int j=0;j<8;j++){
            float t=.028*float(j);
            float a=mix(fs_row(FS_ROW_SPECTROGRAM+i,t),fs_row(FS_ROW_SPECTROGRAM+i+1,t),f);
            s+=a*vec3(exp(-t*21.),exp(-t*6.),.125);
        }
        return clamp(amp*vec4(s*vec3(.45,.21,1.),fs_spectrum(u)),0.,1.);
    }
    if(row==2){
        // The last 3.2 seconds of low / mid / high transients, plus signed pan.
        vec4 a=vec4(0.);
        float strongest=0.;
        int n=min(fs_event_count(),48);
        for(int i=0;i<48;i++){
            if(i>=n) break;
            FsEvent e=fs_event(i);
            float dt=e.age-age;
            if(dt>.96) break;
            float hit=(.22+.78*e.strength)*env(dt, mix(5.8,11.,.5*e.lane));
            int lane=clamp(int(e.lane+.5),0,2);
            a[lane]=max(a[lane],hit);
            if(hit>strongest){strongest=hit; a.w=e.pan*hit;}
        }
        return clamp(amp*a,-1.,1.);
    }
    if(k!=1){
        // Gather toward a prediction. Only a real landing generates a wave.
        float prep=fs(FS_WARNING)>.5?1.-smoothstep(0.,2.4,fs(FS_WARNING_NEXT)):0.;
        vec2 mark=vec2(12.,0.);
        for(int i=0;i<8;i++){
            if(i>=fs_mark_count()) break;
            vec3 m=fs_mark(i);
            if(m.y!=2.){ mark=vec2(max(0.,m.x),m.y==0.?.55+.45*sat(m.z):1.); break; }
        }
        // Filter light itself, never a timestamp. A new mark must not sweep
        // an interpolated age backward through the whole animal.
        float energy=sat(amp*mark.y);
        if(k>=2){
            float separation=mark.x-1.35*float(k-2)/253.;
            return vec4(energy*exp(-separation*separation*40.));
        }
        float build=0.;
        for(int i=0;i<16;i++)build+=fs_history(FS_H_TENSION,float(i)*.035)/16.;
        return vec4(sat(amp*build),sat(amp*prep),energy*exp(-mark.x*1.24),energy*exp(-mark.x*2.32));
    }
    if(k==1){
        float beat=fs_period()>.0?env(fs_beat()*fs_period(),7.)*smoothstep(.30,.65,fs(FS_CONFIDENCE)):0.;
        float pan=0., width=0.;
        for(int i=0;i<12;i++){
            pan+=fs_history(FS_H_PAN,.02*float(i))/12.;
            width+=fs_history(FS_H_WIDTH,.02*float(i))/12.;
        }
        return vec4(sat(beat*amp),clamp(amp*pan,-1.,1.),sat(width*amp),sat(fs(FS_SOUND)*amp));
    }
    return vec4(0.);
}

void main(){
    // An unpatched In TOP may have a different shape at project start.
    vec4 v=vec4(0.);
    if(all(greaterThanEqual(textureSize(FS_TEX,0),ivec2(FS_TEX_W,FS_TEX_H))))
        v=sound(int(gl_FragCoord.x),int(gl_FragCoord.y));
    fragColor=TDOutputSwizzle(v);
}
