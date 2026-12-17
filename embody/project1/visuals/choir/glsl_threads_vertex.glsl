// MEDUSA   /   photons on a swimming scyphozoan
// Uniform box samples stay attached to the tissue as the bell contracts.
// uStage = clock in seconds (negative selects Choir), camera travel, image height / 720, 524288 / point count.
// uSchool.x = the school's point count / the choir's.
uniform sampler2D sMusic;
uniform sampler2D sGesture;

// Choir. Projected positions are composed for the square at the plane of
// the lead. Scale, exposure and the focus falloff vary with depth.
const int SEATS=30;     // seat() holds exactly this many rows
vec4 seat(int id){
    // x, y, radius, angle from vertical.
    const vec4 a[SEATS]=vec4[SEATS](
        vec4( .312, .20,.79,-.81), vec4(-.972, 1.04,.464,-.31),
        vec4(1.21,-1.00,.417, .33), vec4(1.032,1.41,.316,-1.12),
        vec4(-1.38,-.84,.296,-.37),vec4(1.56,.51,.255,-.24),
        vec4(-.055,-1.34,.264,-.83),vec4(-1.80,1.43,.195,.12),
        vec4(-.23,1.77,.153,-.33),vec4(.13,1.09,.177,-.92),
        vec4(-1.75,.059,.217,-.24),vec4(-.68,-.09,.160,-.58),
        vec4(1.78,-1.54,.188,-.50),vec4(.62,-1.78,.155,.23),
        vec4(-.78,-1.63,.151,-.72),vec4(1.80,1.67,.135,-.56),
        vec4(-1.75,-1.82,.168,-.14),vec4(1.43,.02,.147,.19),
        vec4(-.69,1.94,.110,-.46),vec4(.38,1.80,.086,-.78),
        vec4(-1.44,1.84,.096,-.32),vec4(-1.48,.77,.129,-.28),
        vec4(-1.87,.46,.102,-.63),vec4(-1.18,-.38,.106,-.11),
        vec4(1.32,.994,.123,-.50),vec4(1.91,-.58,.109,.12),
        vec4(.312,-.71,.138,-.94),vec4(.14,-1.81,.088,-.26),
        vec4(-1.37,-1.54,.112,-.91),vec4(-.53,.477,.090,-.10)
    );
    return a[clamp(id,0,SEATS-1)];
}

// The school: animals in world space where the composed view never looks,
// beside its frustum at 16:9, above and below it and behind its camera,
// clear of it by everything they reach while they swim and drift. Fewer
// further out. Each plays a spectrum band or a note, as the choir does.
const int SCHOOL=48;    // schoolAt() and schoolHow() hold exactly this many rows
vec4 schoolAt(int id){
    // x, y, z, radius.
    const vec4 a[SCHOOL]=vec4[SCHOOL](
        vec4(0.140,-7.948,-3.699,0.124),
        vec4(-3.569,-6.673,-3.803,0.110),
        vec4(5.908,-2.130,2.422,0.168),
        vec4(3.583,-8.338,-6.723,0.188),
        vec4(-0.594,-4.006,1.251,0.184),
        vec4(-3.124,-6.294,-1.738,0.155),
        vec4(4.716,-1.632,3.730,0.111),
        vec4(-1.907,-3.814,1.512,0.129),
        vec4(-4.186,-1.310,3.877,0.215),
        vec4(2.596,-6.254,2.623,0.290),
        vec4(-1.210,9.473,-7.448,0.181),
        vec4(-3.847,9.776,-7.228,0.126),
        vec4(-3.445,11.108,-4.583,0.086),
        vec4(0.049,6.187,-2.799,0.090),
        vec4(-6.182,4.084,1.747,0.159),
        vec4(0.727,8.021,-2.925,0.240),
        vec4(3.515,6.548,-1.824,0.138),
        vec4(-4.063,5.598,0.584,0.097),
        vec4(-6.188,3.280,2.653,0.102),
        vec4(-5.584,0.318,2.955,0.197),
        vec4(-15.199,-2.630,-7.003,0.195),
        vec4(-3.170,-3.092,3.859,0.201),
        vec4(-6.793,-0.315,0.328,0.092),
        vec4(-11.219,-2.962,-3.879,0.121),
        vec4(11.631,-0.883,-2.685,0.268),
        vec4(-11.462,0.301,-5.302,0.117),
        vec4(-6.673,2.749,1.131,0.103),
        vec4(-9.871,1.315,-2.563,0.171),
        vec4(-2.466,-3.001,2.915,0.096),
        vec4(-6.300,-2.645,2.468,0.179),
        vec4(12.495,2.360,-4.685,0.187),
        vec4(-6.819,-1.098,1.132,0.097),
        vec4(9.635,0.313,-2.324,0.103),
        vec4(5.056,-0.808,8.683,0.369),
        vec4(-0.738,-4.156,6.749,0.293),
        vec4(1.824,-2.028,9.256,0.401),
        vec4(-3.592,-0.507,8.506,0.365),
        vec4(1.631,3.899,8.216,0.279),
        vec4(0.370,-2.440,8.415,0.258),
        vec4(-2.924,3.121,9.284,0.126),
        vec4(-1.863,-1.877,11.081,0.234),
        vec4(-0.049,-3.418,7.725,0.221),
        vec4(1.887,-0.947,6.659,0.116),
        vec4(10.627,-5.035,6.642,0.353),
        vec4(-17.633,-5.652,0.279,0.273),
        vec4(14.504,-9.098,-3.121,0.254),
        vec4(6.131,-8.299,-3.806,0.335),
        vec4(1.042,-8.513,2.488,0.370)
    );
    return a[clamp(id,0,SCHOOL-1)];
}
vec4 schoolHow(int id){
    // angle from vertical, focus, the part it plays, where its seeds start.
    const vec4 a[SCHOOL]=vec4[SCHOOL](
        vec4(0.256,0.185,19.,0.00000),
        vec4(-0.356,0.188,17.,0.01000),
        vec4(0.196,0.240,26.,0.01880),
        vec4(0.155,0.099,13.,0.03349),
        vec4(-0.363,0.292,4.,0.05078),
        vec4(-0.094,0.229,15.,0.06753),
        vec4(-0.053,0.245,8.,0.08068),
        vec4(0.013,0.287,6.,0.08957),
        vec4(-0.462,0.249,10.,0.10003),
        vec4(0.334,0.219,9.,0.12129),
        vec4(-0.229,0.120,27.,0.15639),
        vec4(-0.414,0.090,22.,0.17273),
        vec4(0.167,0.090,20.,0.18291),
        vec4(-0.185,0.216,25.,0.19000),
        vec4(-0.447,0.192,28.,0.19734),
        vec4(0.192,0.199,18.,0.21095),
        vec4(0.344,0.210,16.,0.23637),
        vec4(-0.147,0.227,11.,0.24771),
        vec4(0.101,0.223,21.,0.25553),
        vec4(0.177,0.266,24.,0.26371),
        vec4(0.274,0.090,29.,0.28226),
        vec4(-0.176,0.240,12.,0.30053),
        vec4(0.155,0.232,23.,0.31967),
        vec4(0.208,0.125,14.,0.32715),
        vec4(0.033,0.141,5.,0.33687),
        vec4(-0.253,0.109,7.,0.36749),
        vec4(-0.057,0.235,16.,0.37687),
        vec4(0.002,0.148,13.,0.38513),
        vec4(0.186,0.263,4.,0.40019),
        vec4(-0.302,0.208,19.,0.40794),
        vec4(-0.339,0.090,14.,0.42402),
        vec4(-0.039,0.190,8.,0.44117),
        vec4(-0.069,0.174,28.,0.44899),
        vec4(-0.577,0.159,12.,0.45725),
        vec4(-0.598,0.189,25.,0.51136),
        vec4(-0.460,0.151,18.,0.54709),
        vec4(-0.409,0.162,22.,0.61020),
        vec4(0.094,0.189,20.,0.66324),
        vec4(-0.260,0.155,26.,0.69605),
        vec4(0.090,0.134,5.,0.72474),
        vec4(0.118,0.109,6.,0.73492),
        vec4(-0.530,0.199,9.,0.75930),
        vec4(0.325,0.206,23.,0.78152),
        vec4(0.337,0.111,17.,0.79082),
        vec4(-0.407,0.090,29.,0.84071),
        vec4(-0.070,0.090,15.,0.87231),
        vec4(-0.268,0.144,27.,0.90025),
        vec4(-0.105,0.177,24.,0.94562)
    );
    return a[clamp(id,0,SCHOOL-1)];
}

int player=-1;
vec4 voiceAt(float seconds){
    float d=clamp((sqrt(.073*.073+.044*max(0.,seconds))-.073)/.022,0.,6.999);
    return textureLod(sGesture,vec2((16.5+8.*float(player)+d)/256.,.875),0.);
}

vec4 impulse(float seconds,int row){
    vec4 trio=textureLod(sGesture,vec2((.5+255.*clamp(seconds/2.4,0.,1.))/256.,(float(row)+.5)/4.),0.);
    if(player<0)return trio;
    vec4 own=voiceAt(seconds);
    return trio*.22+vec4(own.x*.76+own.y*.27,own.z*.65+own.x*.74,own.x,own.z)*.89;
}
vec4 music(int key){return texelFetch(sGesture,ivec2(key,3),0);}

uniform vec4 uStage;
uniform vec4 uSchool;
out vec3 flux;
const float TAU=6.28318530718;
mat2 turn(float a){ float c=cos(a), s=sin(a); return mat2(c,s,-s,c); }
float rnd(float x){ vec3 p=fract(vec3(x)*vec3(.1031,.11369,.13787)); p+=dot(p,p.yzx+19.19); return fract((p.x+p.y)*p.z); }
float sat(float a){ return clamp(a,0.,1.); }
float sq(float a){return a*a;}
float glint(float a,float n){return pow(.5+.5*cos(a),n);}
vec4 readAt(int row,float u){
    return textureLod(sMusic,vec2(.5+255.*sat(u),float(row)+.5)/vec2(256.,12.),0.);
}

void main(){
    vec3 xi=clamp(TDPos()+.5,.00001,.99999);
    // The school's seeds sit two units further along z. Only the choir shows them.
    int school=-1;
    float schoolSeed=0.;
    if(TDPos().z>1.){
        if(uStage.x>-.5 || uSchool.x<=0.){ gl_PointSize=1.; flux=vec3(0.); gl_Position=vec4(0.,0.,2.,1.); return; }
        schoolSeed=clamp(TDPos().z-1.5,.00001,.99999);
        school=0;
        for(int i=1;i<SCHOOL;i++) if(schoolSeed>=schoolHow(i).w) school=i;
    }

    bool choir=uStage.x<-.5;
    float share=1.;
    if(choir){
        // Split the uniform seed interval in proportion to projected area.
        // Its conditional distribution remains uniform for every body.
        float z=xi.z;
        float start;
        if(z<.39){player=0;start=0.;share=.39;}
        else if(z<.53){player=1;start=.39;share=.14;}
        else if(z<.645){player=2;start=.53;share=.115;}
        else if(z<.711){player=3;start=.645;share=.066;}
        else if(z<.831){share=.04;player=4+min(2,int((z-.711)/share));start=.711+float(player-4)*share;}
        else if(z<.93){share=.009;player=7+min(10,int((z-.831)/share));start=.831+float(player-7)*share;}
        else{share=.07/12.;player=18+min(11,int((z-.93)/share));start=.93+float(player-18)*share;}
        xi.z=clamp((z-start)/share,.0001,.9999);
    }
    vec4 home=vec4(0.),how=vec4(0.);
    if(school>=0){
        // Its own slice of the school's seeds, its part, and light per point
        // that follows the school's point count as uStage.w does the choir's.
        home=schoolAt(school); how=schoolHow(school);
        share=(school<SCHOOL-1?schoolHow(school+1).w:1.)-how.w;
        xi.z=clamp((schoolSeed-how.w)/max(share,1e-6),.0001,.9999);
        share=max(share*uSchool.x,1e-7);
        player=clamp(int(how.z+.5),4,29);
    }
    vec4 place=choir?seat(max(player,0)):vec4(0.,0.,1.,0.);
    if(school>=0) place=vec4(home.xy,home.w,how.x);
    vec4 local=vec4(0.),glide=vec4(0.);
    float member=float(player);
    if(school>=0) member=30.+float(school);
    float character=rnd(member*1.317+201.26);
    float profile=rnd(member*8.603+10.13);
    float wavelength=character*TAU;
    if(choir){
        local=voiceAt(0.);
        glide=voiceAt(.18);
    }

    float cam=uStage.y;
    vec4 bar=music(2), phrase=music(3), hitNow=music(4), beat=music(1);
    vec4 stepNow=music(5), curr=music(6), spring=music(9), tilt=music(8);
    // Currents progress in response to integrated bass and treble work.
    float t=.58*curr.x+.32*curr.z;
    float stab=clamp(.66*stepNow.x+.34*hitNow.x,0.,1.);
    float recoil=stepNow.x-spring.x;
    float waveFront=stepNow.y;
    vec4 level=readAt(8,0.), hit=readAt(2,0.), cue=texelFetch(sMusic,ivec2(0,11),0);
    vec4 rhythm=texelFetch(sMusic,ivec2(1,11),0);
    float surge=tilt.x, kick=stepNow.r;
    float cycle=1.47*curr.x+.36*curr.y;
    float swim=.5+.5*bar.z;
    // Preload the rim on the upbeat, then pull it up with the kick.
    // On alternating beats the animal puts more work into the stroke.
    float stretch=.5-.5*beat.z;
    float effort=.5+.5*bar.z;
    float stroke=sat(.044+.74*stab+.19*stepNow.w+.085*stretch+.11*surge);
    if(choir){
        t=local.w*.84+.38*curr.z+wavelength;
        cycle=local.w*1.65+wavelength;
        float breath=.5-.5*cos(t*2.63+wavelength);
        stroke=sat(.026+.84*local.y+.105*local.x+.207*surge+.132*breath+.072*stretch);
        hitNow.x=local.x;
        hit.g=local.y*.89;
        level=mix(level,vec4(local.zzx,local.z),.75);
    }
    float radius=.88-.222*stroke+.069*surge-.07*tilt.y;
    float yaw=.23*curr.y+.205*bar.w+.22*phrase.z;
    float u=xi.x, v=xi.y, layer=xi.z, sparkle=0.;
    float a=TAU*v, q=0., h=0., r=0., tail=0.;
    vec3 p=vec3(0.), col=vec3(0.);
    vec3 ice=vec3(.12,.79,1.), cobalt=vec3(.05,.22,.93);
    vec3 pearl=vec3(.86,.98,1.), gold=vec3(1.,.34,.067), pink=vec3(1.,.114,.057);
    if(choir){
        vec3 tide=vec3(.032,.64,.93);
        vec3 ember=vec3(1.,.234,.032);
        if(player==1){
            ice=vec3(1.,.493,.196); cobalt=vec3(.69,.072,.015);
            gold=vec3(1.,.78,.42); pearl=vec3(1.,.85,.68);
        }else if(player==2){
            ice=vec3(.119,.92,.713);cobalt=vec3(.039,.43,.62);
            gold=vec3(.87,.66,.23);
        }else if(player==3){
            ice=vec3(.61,.55,.99);cobalt=vec3(.28,.18,.82);
            gold=vec3(1.,.37,.17);
        }else if(player>3){
            ice=mix(tide,vec3(.17,.88,.62),profile);
            ice=mix(ice,ember,.84*step(.68,character));
            gold=mix(ember,vec3(.26,.84,1.),step(.44,profile));
            pearl=mix(ice,pearl,.73);
        }
    }
    float seed=rnd(xi.x*753.+xi.z*61.);
    float bead=rnd(xi.y*622.+xi.z*715.);

    if(layer<.395){
        // Ribs come in eights. Veins bifurcate toward the scalloped lip.
        float skin=layer/.395;
        float s=pow(u,.72);
        if(skin>.87) s=.935+.07*u;
        if(skin<.32){
            float n=skin<.08?128.:448.;
            a=TAU*(floor(v*n)+.18*(seed-.5))/n;
        }
        vec4 traction=impulse(.19*s,2);
        float twist=.18*sin(4.*s-.79*t)+.081*sin(9.*s+t)+.156*traction.g;
        float b=a+twist;
        float flute=cos(16.*a+1.6*s);
        float tips=pow(s,4.);
        float fold=sat(stroke*(.85+.15*tips)+.16*traction.r-.062*traction.y);
        q=s*mix(1.575,2.33,fold);
        float dr=sin(8.*a+s*3.+.93*t)*.027+flute*.009;
        dr+=tips*(.025*sin(32.*a-2.*s+t*1.1)+.015*sin(80.*a+t*2.));
        if(skin>.69 && skin<.87)dr-=.085+.013*flute;
        r=radius*sin(q)*(1.+dr);
        h=.714*cos(q)*(.86+.28*stroke)+.061+.049*stroke;
        h+=tips*(.042*flute+.046*sin(8.*a+t)+.019*sin(48.*a-2.*t));
        h+=.04*sin(3.*a+.57*t)*s;
        h+=tips*.091*traction.g*cos(8.*a+3.*s);
        r+=s*(.043*traction.g*sin(6.*a-2.*s)+.034*traction.x);
        float vein=glint(16.*a+1.6*s,24.);
        float lace=glint(64.*a+2.*sin(22.*s+16.*a+.6*t),18.);
        float channel=readAt(1,.5+.49*sin(a)).g;
        float wash=glint(8.*s-3.3*t+.6*sin(8.*a),4.);
        vec4 echo=impulse(.196*s,1);
        float light=.18+.5*channel+1.8*wash*echo.b+echo.r;
        float edge=glint((s-.973)*23.,16.);
        float wave=readAt(3,(2.+253.*(.56/1.35)*s)/255.).x;
        col=mix(cobalt,ice,.28+.56*glint(8.*a+2.*s,2.));
        col=mix(col,pearl, .46*vein+.35*wash);
        col*=.031*(.55+1.7*light)*(.26+1.8*vein+.75*lace+.8*flute*flute);
        col+=ice*edge*.092*(.45+light);
        float nodes=glint(16.*a+1.6*s,15.)*glint(82.*s+4.*sin(8.*a),5.);
        float circuit=glint(7.*s-3.6*t+sin(8.*a+.5),6.);
        col+=mix(ice,pearl,.57)*nodes*(.18+circuit*.94+echo.b*.9);
        col+=gold*glint(32.*a,19.)*edge*(.65+echo.g);
        col+=ice*echo.r*glint(12.*s-2.*a-5.*t,5.)*.046;
        col+=mix(gold,pearl,.55*wave)*wave*.18;
        float ray=glint(8.*a+.93*s,32.);
        // A packet appears at the top of the bell and reaches the skirt
        // in 196 ms. Each vein carries its own onset, not global flashing.
        col+=mix(ice,pearl,echo.g*.94)*(echo.r*echo.r)*(.052+.25*vein+.21*ray);
        col+=gold*echo.g*echo.g*(.024+.15*ray+.12*lace);
        col+=pearl*echo.b*edge*(.08+.22*nodes);
        if(skin>.69 && skin<.87)
            col=mix(pink,gold,.6+.4*flute)*(.008+.13*vein+.012*lace)*(.7+level.y+echo.g*2.);
        if(skin<.08) col+=ice*.054*glint(48.*s-2.*t,1.);
        p=vec3(r*cos(b),h,r*sin(b));
        sparkle=.16*vein+.6*edge;
    }else if(layer<.535){
        // Four folded gonads and a ring of light below the transparent dome.
        float j=floor(v*4.);
        float arc=TAU*fract(v*4.);
        a=j*TAU/4.+.4*sin(2.*u+cycle*.5);
        float tube=.045*(.25+.75*sq(sin(arc*6.+u*8.)));
        h=.25+.086*cos(arc)+tube*sin(TAU*u);
        vec2 c=vec2(.25+.18*cos(arc),.146*sin(arc))*(1.-.19*stroke);
        c+=tube*cos(TAU*u)*vec2(cos(arc),sin(arc));
        c=turn(a)*c;
        p=vec3(c.x,h+.064*stroke,c.y);
        col=mix(pink,gold,.42+.4*cos(arc*2.+t))* (.010+.043*sq(sin(arc*5.+cycle)));
        col*=.48+level.y*.54+hit.g*1.92+surge+2.14*hitNow.x;
        sparkle=.48;
    }else if(layer<.79){
        // Eight frilled sails, each pleated into finer and finer lobes.
        float j=floor(v*8.);
        float w=fract(v*8.)*2.-1.;
        float k=rnd(j+91.);
        if(layer>.747) w=sign(w)*(.998-.014*bead);
        a=TAU*j/8.+.2;
        tail=u*(1.65+1.22*k);
        vec4 current=impulse(.065+.296*tail+.039*k,2);
        float phase=5.37*tail-curr.y*2.55+j*.77;
        vec4 echo=impulse(.29*tail+.038,1);
        float fold=sin(phase*1.52+w*1.9)+.48*sin(phase*3.21-w*2.+j);
        float hem=pow(abs(w),3.);
        float crinkle=sin(phase*7.+fold*2.5)+.44*sin(phase*14.+w*5.);
        float ruffle=.105*fold+.035*crinkle*hem;
        float flow=sin(phase*.58+j*1.5);
        float width=(.07+.13*sin(3.14159*u))*(1.-u*u*.86);
        r=.12+.25*sin(3.14159*u)+.105*flow+.085*w+ruffle;
        r+=.202*current.r+.136*current.g*sin(phase*.68)+.071*current.w;
        r*=.7+.3*smoothstep(.0,.53,tail);
        a+=1.16*tail+.43*flow+.72*sin(t*.6+k)+.31*current.g;
        vec2 xy=turn(a)*vec2(r,width*w*(1.+.32*fold));
        p=vec3(xy.x,.17-tail+.053*fold*w+.022*crinkle*hem+.103*current.g,xy.y);
        float heat=.5+.5*sin(j*2.4+tail*1.6-.68*t);
        vec3 silk=mix(mix(cobalt,ice,.25+.55*hem),mix(pink,gold,.6),smoothstep(.39,.79,heat));
        float along=glint(11.*tail-t*4.+2.*w,3.);
        col=mix(silk,pearl,.26*along)*(.015+.012*hem+.014*along);
        col*=.44+.66*level.y+echo.g*2.95+echo.b*1.39;
        col+=gold*echo.r*echo.r*(.035+.18*hem)*along;
        if(layer>.747) col+=mix(ice,gold,heat)*(.075+.28*along)*(.54+echo.r+2.*echo.b);
        col*=smoothstep(0.,.19,1.-u);
        sparkle=hem*.42;
    }else{
        float tendrils=choir ? (player<3?112.:player<7?64.:32.) : 136.;
        float j=floor(v*tendrils);
        float k=rnd(j+17.);
        float len=1.25+3.5*k;
        a=TAU*j/tendrils;
        tail=u*len;
        // The rim and the roots share the same meridian. The tip
        // receives its impulse much later and therefore trails the head.
        float delay=.19+.34*tail;
        vec4 action=impulse(delay,2);
        vec4 echo=impulse(delay,1);
        float lag=t*1.38-2.97*tail;
        float wave=sin(lag+4.*a);
        float curl=sin(1.23*lag+.9*sin(lag*.72)+a*3.);
        float bias=smoothstep(.0,.91,tail);
        float root=sat(stroke+.16*action.x-.062*action.y);
        float lip=mix(1.575,2.33,root);
        float nearRadius=radius*sin(lip);
        float rearRadius=.52+.14*wave+.21*curl+.18*k+.215*action.r+.072*action.w;
        r=mix(nearRadius,rearRadius,bias);
        float swing=.2*sin(a*7.+t-.8*tail);
        float scallop=.076*sin(a*8.+t)+.057*cos(16.*a+1.6);
        a+=.18*sin(4.-.79*t)+.081*sin(9.+t)+.156*action.g;
        a+=bias*(.39*tail+.34*wave+.48*swing+.17*action.g);
        float hRoot=.061+.049*stroke+.714*cos(lip)*(.86+.28*stroke)+scallop;
        h=-tail+mix(hRoot,-.13+.097*action.r,bias);
        vec2 xy=vec2(cos(a),sin(a))*r;
        p=vec3(xy.x,h,xy.y);
        float pin=glint(tail*44.-4.*t+a,17.);
        float strength=.14+.86*sq(rnd(j+8.));
        col=mix(ice,gold,step(.68,rnd(j+12.)));
        col*=strength*(.064+.53*pin)*(.64+.72*level.z+echo.b*3.4+echo.r*2.6);
        col+=mix(ice,pearl,pin)*strength*(.18+pin)*echo.g*echo.g;
        col*=smoothstep(0.,.21,1.-u);
        sparkle=pin;
    }


    if(choir){
        float focus=player==0?1.:player<4?.77:player<7?.57:player<18?.34:.112;
        if(school>=0) focus=how.y;
        vec4 own=voiceAt(.055+.31*tail);
        // Local shape differences survive the unison stroke.
        p.y*=mix(.78,1.21,profile);
        p.xz*=mix(.92,1.09,character);
        p.xz=turn(.317*local.w+wavelength-.18*tail+.13*bar.w)*p.xz;
        float guide=profile*2.-1.;
        float oscillation=sin(local.w*.92+1.1*wavelength);
        float roll=.20+guide*.422+.144*oscillation+.108*phrase.y;
        float lag=smoothstep(.0,1.98,tail);
        p.yz=turn(roll*(1.-.67*lag))*p.yz;
        float coast=.235*glide.y+.085*local.y+.090*tilt.x+.035*bar.x;
        p.y+=mix(coast-.13,.086*own.y,lag);
        p.y*=1.+.23*(local.y-glide.y)*(1.-lag);
        p.x+=lag*(.36*sin(local.w*1.37-1.32*tail+wavelength)+.25*sin(curr.y*.63+.94*tail)+.3*own.y+.085*rhythm.y);
        p.z+=lag*(.41*sin(local.w-1.12*tail+wavelength)+.28*own.y);
        float angle=place.w+(.218*oscillation+.134*bar.z+.21*guide*glide.y+.218*phrase.z+.22*cos(curr.w*.77+wavelength)*cam)*(1.-.68*lag);
        p.xy=turn(angle)*p.xy;
        float z=-3.46*(1.-focus)+.21*sin(.66*local.w+wavelength);
        float zScale=(4.8-z)/4.8;
        // The school is placed in world space, not composed for the square.
        if(school>=0){ z=home.z+.21*sin(.66*local.w+wavelength); zScale=1.; }
        vec2 drift=vec2(.144*cos(.74*local.w+1.64*wavelength),.13*sin(.85*local.w+wavelength));
        drift+=vec2(.19*phrase.w+.107*bar.z,.136*phrase.x+.075*bar.w);
        drift+=vec2(.078,.113)*sin(.75*curr.y+.5*place.y);
        vec2 anchor=place.xy+cam*(.53+.58*focus)*drift;
        // The group draws in before a marked arrival, then expands together.
        // The same current threads the entire group, stronger in the back.
        float current=.24*curr.w+.116*curr.z+.68*place.y;
        anchor.x+=cam*(.076+.144*(1.-focus))*sin(current);
        anchor.y+=cam*(.067+.084*(1.-focus))*sin(.41*local.w+.94*place.x+wavelength);
        anchor=turn(cam*(.059*sin(curr.w*.81)+.043*phrase.w))*anchor;
        anchor*=1.+.061*surge-.081*tilt.y;
        float sz=place.z*(1.+.098*local.z+.080*surge+.063*glide.y);
        p*=sz;
        p+=(vec3(seed,bead,rnd(seed*838.))-.5)*sz*(.0014+step(.958,bead)*.061);
        p.xy+=anchor;
        p=p*zScale+vec3(0.,0.,z);

        float star=step(.984,seed)*(.2+sparkle)*(.54+sq(sin(3.8*t+bead*17.)));
        float defocus=(1.-focus)*.87+abs(p.z-z)*.6;
        float radiusPx=mix(1.62,2.63,sqrt(sz))+star*1.54+3.68*defocus*defocus;
        gl_PointSize=clamp(radiusPx*uStage.z,1.8,14.);
        float voiceLight=.733+.30*own.z+.572*own.x+.331*local.x;
        col*=mix(vec3(.56,.71,.96),vec3(1.),focus);
        col*=voiceLight*(.68+.46*seed)*(1.+star*9.1);
        col*=mix(.104,.56,pow(focus,1.92));
        if(player>=7)col*=1.41+2.06*own.x+.96*local.y;
        else if(player>=4)col*=1.22+.35*own.x;
        col*=mix(vec3(.18,.77,.99),vec3(1.),.08+.92*focus);
        col*=.7+.3*smoothstep(-.53,.55,p.z-z);
        // The old frame was 16:9. Here light is normalized per square pixel
        // and per animal so point-count changes preserve its surface density.
        flux=col*(uStage.w*sq(uStage.z/gl_PointSize)*5.0*.344*sz*sz/share);
        gl_Position=TDWorldToProj(TDDeform(p));
        return;
    }

    // A compact stroke, then a longer glide. The camera tracks the
    // centre of mass while the stream bends away downstream.
    float trail=smoothstep(.0,1.72,tail);
    float thrust=stepNow.x*.45+spring.x*.55;
    float coast=impulse(.32*tail,2).x;
    p.xz=turn(yaw-.154*tail)*p.xz;
    p.y+=mix(.226*(thrust-.39)+.031*bar.x,.068*coast,trail);
    float roll=.16+.24*phrase.x+.21*bar.w+.064*waveFront;
    p.yz=turn(roll*(1.-.65*trail))*p.yz;
    float sweep=.223*bar.x+.129*phrase.y+.178*bar.z;
    p.x+=trail*(.31*sin(curr.y*1.19-1.59*tail)+.26*sin(curr.x*.45+.86*tail)+.29*coast+.13*rhythm.y);
    p.z+=trail*(.49*sin(curr.z*.87-1.18*tail)+.17*coast);
    p.xy=turn(-1.112+sweep*(1.-.82*trail)*cam+.074*cam*cos(.57*curr.w))*p.xy;
    p+=vec3(.546+.22*cam*phrase.w+.141*bar.z+.115*surge,
            .024+.097*bar.w+.059*cam*phrase.y,
            -.095+.24*cam*phrase.z+.134*surge-.25*tilt.y+.118*spring.w);
    float blur=abs(p.z-.28);
    float star=step(.984,seed)*(.2+sparkle)*(.5+sq(sin(5.*curr.z+bead*17.)));
    col*=.72+.35*seed;
    col*=.47+.65*smoothstep(-.68,.62,p.z);
    col*=1.+star*13.;
    float haze=step(.95,bead);
    p+=(vec3(seed,bead,rnd(seed*838.))-.5)*(.0015+haze*.07);
    float radiusPx=3.14+1.6*star+blur*blur*3.5;
    gl_PointSize=clamp(radiusPx*uStage.z,1.8,14.);
    flux=col*(uStage.w*sq(uStage.z/gl_PointSize)*5.0);
    gl_Position=TDWorldToProj(TDDeform(p));
}
