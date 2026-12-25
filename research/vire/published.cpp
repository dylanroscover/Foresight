// Offline measurement of public Foresight 0.9.6. Publisher and engine headers come
// verbatim from the verified revision. Input is mono, at the benchmark sample rate.
// Return derived decisions only. No audio I/O, annotation access or future callbacks.
#include "foresight_publish.h"
#include <cmath>
#include <vector>
#include <algorithm>
using namespace foresight;
extern "C" __declspec(dllexport) int measure(const float* pcm, int count, double* calls, int* lines, int capacity, int* coverage) {
    if(!pcm || count < 1) return -1;
    Engine e(44100);
    Publisher pub;
    if(!e.supported()) return -2;
    if(pub.delay!=0. || pub.lead!=0. || !e.autoBar || e.sensitivity!=.5) return -3;
    const int leads[5]={4410,22050,44100,88200,176400};
    const double buffers[4]={.085,.055,.160,100.};
    // Assign a permanent ID to each sixteenth. No emitted warning can be revised.
    std::set<long long> used[4][5][4];
    int pos=0, total=0;
    while(pos<count){
        const int n=std::min(count-pos,735);
        e.push(pcm+pos,nullptr,n); pos+=n;
        pub.update(e,0.);
        const int width=(int)pub.tex[M_EXPECT];
        if(width<0 || width>16) return -4;
        if(!width) continue;
        if(!e.hasBeat()) return -5;
        const double t=e.time();
        const auto &last=e.lastBeat();
        const double next=e.nextBeatTime(), P=e.period();
        const int release=pos+735;
        int index=0;
        // Derive slot IDs only. Check every ID, time and instrument probability
        // against the unmodified published texture before using its output.
        for(int j=0;j<=8 && index<width;j++){
            for(int s=0;s<4 && index<width;s++){
                const double at=(j==0)?last.time+s*(next-last.time)/4.:next+(j-1)*P+s*P/4.;
                if(at<=t) continue;
                const long long id=(last.n+j)*4+s;
                const double delta=pub.tex[TEX_W*ROW_EXPECT+index];
                if(std::abs(delta-(at-t))>1.e-5) return -6;
                const double due=(t+delta)*44100.;
                for(int h=0;h<5;h++) {
                    const double room=(due-release-leads[h])/44100.;
                    if(room>=-1.e-9 && index==width-1) coverage[h]++;
                }
                for(int k=0;k<4;k++){
                    const float conf=pub.tex[TEX_W*(ROW_EXPECT+1)+k*EXPECT_STEPS+index];
                    if(conf!=e.expected(k,id)) return -7;
                    if(!(conf>0)) continue;
                    for(int h=0;h<5;h++) {
                        const double room=(due-release-leads[h])/44100.;
                        if(room< -1.e-9) continue;
                        for(int a=0;a<4;a++){
                            if(room>buffers[a] || !used[a][h][k].insert(id).second) continue;
                            if(total>=capacity) return -8;
                            lines[5*total]=a; lines[5*total+1]=h;lines[5*total+2]=k;
                            lines[5*total+3]=release;lines[5*total+4]=(int)id;
                            calls[2*total]=due;calls[2*total+1]=conf;
                            total++;
                        }
                    }
                }
                index++;
            }
        }
        if(index!=width) return -9;
    }
    return total;
}
