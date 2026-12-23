// Embedded so swift run and the standalone .app use exactly the same Metal source.
let sceneShaders = """
#include <metal_stdlib>
using namespace metal;
struct Vertex { float4 position [[position]]; float2 uv; };
vertex Vertex triangle(uint i [[vertex_id]]) {
    float2 q = float2(i == 1 ? 2 : 0, i == 2 ? 2 : 0);
    return {float4(q*float2(2,-2)+float2(-1,1),0,1),q};
}
struct State {
    float4 sky, mid, haze, ridge, bodies;
    float night, stars, lamps, gold;
    float snow, summer, spring, autumn;
    float aspect, time, fade, pixel;
    float christmas, newYear, anniversary, specialAccent;
    float4 geo, grade, mode;
};
constexpr sampler linearSampler(coord::normalized,address::clamp_to_edge,filter::linear);
constexpr sampler repeatSampler(coord::normalized,address::repeat,filter::linear);
float n(texture2d<float> noise,float2 p) {
    return noise.sample(repeatSampler,(p+0.5)/256.).r;
}
float fb(texture2d<float> noise,float2 p) {
    float total=0, a=.52;
    for(int i=0;i<5;i++){
        total+=a*n(noise,p);
        p=float2(p.x*1.82+p.y*.98,p.y*1.82-p.x*.98)+10.3;
        a*=.49;
    }
    return total;
}
float2 hash2(float2 p) {
    float3 p3=fract(p.xyx*float3(.1031,.1030,.0973));
    p3+=dot(p3,p3.yzx+33.33);
    return fract((p3.xx+p3.yz)*p3.zy);
}
// Per-minute cache. Each ridge has a broken skyline, eroded flanks and
// a snow boundary that follows the folds instead of a horizontal cutoff.
fragment float4 terrain(Vertex v [[stage_in]], constant State &s [[buffer(0)]],
                        texture2d<float> plate [[texture(0)]], texture2d<float> noise [[texture(1)]]) {
    float2 uv=v.uv;
    float x=uv.x,y=uv.y;
    float4 bank=plate.sample(linearSampler,uv);
    if(s.mode.x>.5) return float4(bank.rgb,1.);
    if(s.mode.y>.5) {
        float3 ink=mix(float3(.105,.19,.224),float3(.036,.07,.128),s.night);
        float4 coast=float4(0.);
        for(int i=0;i<4;i++){
            float k=float(i);
            float grain=fb(noise,float2(x*9.+42.*k,21.+k));
            float headland=exp(-pow(abs(x-.747)*11.,2.));
            float line=.562+.017*k-.05*grain+.018*sin(17.*x+k*3.)-.049*headland;
            if(i==3) line=.61-.048*headland+.019*(grain-.5)-.07*smoothstep(.86,1.,x);
            float crag=fb(noise,float2(x*39.+11.*k,32.));
            line+=(crag-.5)*(.017+.003*k);
            float mask=smoothstep(line-.001,line+.001,y);
            coast=mix(coast,float4(mix(s.haze.rgb,ink,.15+.23*k+.08*grain+.14*(crag-.5)),1.),mask);
        }
        float2 d=float2((x-s.geo.z)*s.aspect,y-s.geo.w);
        float shaft=1.-smoothstep(.004,.005,abs(d.x)/max(.8,1.+d.y*10.));
        float tower=shaft*smoothstep(.003,.006,d.y)*(1.-smoothstep(.079,.089,d.y));
        float lantern=1.-smoothstep(.005,.006,length(d*float2(.88,1.1)));
        float ledge=(1.-smoothstep(.007,.008,abs(d.x)))*(1.-smoothstep(.001,.002,abs(d.y-.005)));
        float3 white=mix(s.haze.rgb,ink,.22+.55*smoothstep(-.006,.004,d.x));
        coast=mix(coast,float4(white,1.),tower);
        return mix(coast,float4(ink,1.),max(ledge,lantern));
    }
    if(y>.680 || y<.24) return bank;
    float4 result=float4(0);
    for(int i=2;i>=0;i--){
        float f=float(i);
        float q=x+3.76*f;
        float base= i==0 ? .54 : (i==1 ? .599 : .661);
        float slope= i==0 ? .18*abs(x-.45) : .31*abs(x-.53);
        float crest=base-slope-(i==0 ? .085*exp(-pow(abs(x-.32)*6.,2.)) : 0.)+.053*sin(q*14.+.9)+.023*sin(32.*q);
        float scale=1.-f*.25;
        float rough=0,amp=.088*scale,freq=13.;
        for(int j=0;j<8;j++){
            rough+=(n(noise,float2(q*freq,12.1+j*3.))-.5)*amp;
            amp*=.54; freq*=2.13;
        }
        crest+=rough;
        if(y<crest) continue;
        float depth=y-crest;
        float2 g=float2(q*15.,y*9.);
        float warp=fb(noise,g*3.);
        float fold=fb(noise,float2(q*10.+y*3.,y*6.));
        float2 rock=float2(27.*q+y*8.+fold*2.35+warp*.62,y*6.+warp*.56);
        float veins=fb(noise,rock*float2(6.,3.));
        float a=fb(noise,rock);
        float b=fb(noise,rock+float2(.085,0));
        float normal=clamp((b-a)*8.+(n(noise,g)-.5)*1.6,-1.,1.);
        float lit=smoothstep(-.42,.62,normal*(s.bodies.x*2.-1.)*1.9+.08+.79*(warp-.5));
        float frost=1.-smoothstep(.381+s.snow*.163,.424+s.snow*.163,
                       y+.12*(a-.5)+.08*(warp-.5)+.054*(.5-lit)+.055*(veins-.5)+f*.026);
        float3 cool=mix(float3(.51,.60,.713),float3(.19,.27,.4),s.night);
        float3 warm=mix(mix(float3(.99,.96,.89),float3(1,.655,.41),s.gold),float3(.37,.46,.57),s.night);
        float3 stone=mix(s.ridge.rgb*.82,mix(s.ridge.rgb,warm,.42),lit);
        float3 col=mix(stone,mix(cool,warm,lit),frost);
        col*=.79+.16*warp+.22*veins+.048*n(noise,g*35.);
        float mist=clamp(.31-f*.109+depth*1.95+.12*(fb(noise,float2(q*9.,y*57.))-.5),.045,.86);
        result=float4(mix(col,s.haze.rgb,mist),1);
        break;
    }
    return bank+result*(1.-bank.a);
}

float3 heavens(float2 p,constant State &s,texture2d<float> noise) {
    float2 asp=float2(s.aspect,1);
    float t=s.time;
    float3 c=mix(s.sky.rgb,s.mid.rgb,smoothstep(-.09,.48,p.y));
    c=mix(c,s.haze.rgb,smoothstep(.25,.62,p.y));
    float sun=length((p-s.bodies.xy)*asp), moon=length((p-s.bodies.zw)*asp);
    float3 light=mix(float3(1,.94,.77),float3(1,.64,.31),s.gold);
    if(s.stars>.001){
        float milky=fb(noise,float2(p.x*6.,p.y*8.+p.x*9.));
        c+=float3(.047,.049,.079)*s.stars*pow(milky,2.)*exp(-abs(p.x+.69*p.y-.64)*5.);
        for(int i=0;i<2;i++){
            float scale=i==0 ? 24. : 52.;
            float2 grid=p*asp*scale;
            float2 h=hash2(floor(grid)+71.*i);
            float r=length(fract(grid)-.09-h*.82);
            float size=max(.00029+.00093*pow(h.x,7.),s.pixel*.49)*scale;
            float pulse=.81+.19*sin(t*(.45+h.x)+h.y*92.);
            c+=float3(.92,.945,1)*s.stars*pulse*step(.62,h.y)*
               (.67*(1.-smoothstep(.0,size*1.5,r))+.17*exp(-r/(size*2.8)));
        }
        float cycle=fmod(t,97.);
        float2 tail=(p-float2(.68-cycle*.23,.105+cycle*.165))*asp;
        float streak=abs(tail.y+tail.x*.717/s.aspect);
        c+=s.stars*exp(-streak*1250.)*exp(-abs(tail.x)*23.)*step(0.,tail.x)*smoothstep(0.,.2,cycle)*(1.-smoothstep(.4,.95,cycle));
    }
    c=mix(c,light,(1.-s.night)*(.52*exp(-sun*5.)+.46*exp(-sun*19.)));
    c+=float3(1,.73,.42)*s.gold*(1.-s.night)*.22*exp(-sun*3.);
    c=mix(c,float3(1.,.979,.882),(1.-smoothstep(.030,.032,sun))*(1.-s.night));
    c+=s.night*float3(.42,.56,.79)*(.23*exp(-moon*9.)+.35*exp(-moon*45.));
    c=mix(c,float3(.925,.945,1.)*(.94+.09*n(noise,p*120.)),s.night*(1.-smoothstep(.024,.025,moon)));
    if(s.christmas>.01){
        // Restrained, delicate warm-ivory starlight high above the shore.
        float starVis=max(s.stars,s.lamps*.78);
        float2 sp=(p-float2(.618,.215))*asp;
        float dist=length(sp);
        float pulse=.92+.08*sin(t*1.35);
        float hRay=exp(-abs(sp.y)*420.)*exp(-abs(sp.x)*34.);
        float vRay=exp(-abs(sp.x)*420.)*exp(-abs(sp.y)*24.);
        float diag1=exp(-abs(sp.x+sp.y)*520.)*exp(-dist*68.);
        float diag2=exp(-abs(sp.x-sp.y)*520.)*exp(-dist*68.);
        float core=exp(-dist*135.)*.78+exp(-dist*32.)*.16;
        float3 starTint=float3(1.,.94,.82);
        c+=starTint*s.christmas*pulse*(starVis*(core+.42*(hRay+vRay)+.16*(diag1+diag2))+(1.-starVis)*core*.15);
    }
    if(s.newYear>.01){
        // Delicate, low-saturation champagne-gold willow fireworks reflected in the lake.
        float nightMask=max(s.night,s.lamps*.85);
        if(nightMask>.05){
            const float2 centers[3]={float2(.31,.32),float2(.64,.27),float2(.77,.35)};
            const float offsets[3]={2.95,4.15,2.25};
            for(int b=0;b<3;b++){
                float fb=float(b);
                float period=6.4+fb*.55;
                float cycle=fmod(t+offsets[b],period);
                float burstIdx=floor((t+offsets[b])/period);
                float age=cycle/3.8;
                if(age<1.){
                    float expand=1.-pow(1.-age,2.4);
                    float fadeOut=smoothstep(0.,.07,age)*(1.-smoothstep(.45,1.,age));
                    float2 jitter=(hash2(float2(burstIdx+fb*17.,fb*9.3))-.5)*float2(.03,.02);
                    float2 center=centers[b]+jitter;
                    float2 rel=(p-center)*asp;
                    float maxR=.076+fb*.010;
                    float3 champagne=mix(float3(1.,.82,.50),float3(.98,.86,.64),fb*.35);
                    // Whisper-soft atmospheric glow at ignition.
                    c+=champagne*s.newYear*nightMask*fadeOut*.11*exp(-length(rel)*34.)*(1.-age*.7);
                    if(length(rel)<maxR*1.45){
                        for(int k=0;k<28;k++){
                            float fk=float(k);
                            float2 rnd=hash2(float2(fk*7.13+fb*31.,burstIdx*3.7+fb));
                            float ang=fk*.2243995+(rnd.x-.5)*.22;
                            float speed=.34+.68*pow(rnd.y,.65);
                            float2 dir=float2(cos(ang),sin(ang))*speed;
                            float2 tip=dir*(maxR*expand)+float2(0.,age*age*.052);
                            float tailAge=max(0.,age-.15);
                            float tailExpand=1.-pow(1.-tailAge,2.4);
                            float2 tail=dir*(maxR*tailExpand)+float2(0.,tailAge*tailAge*.052);
                            float2 seg=tip-tail;
                            float segLen2=max(1e-6,dot(seg,seg));
                            float proj=clamp(dot(rel-tail,seg)/segLen2,0.,1.);
                            float dLine=length(rel-(tail+seg*proj));
                            float dTip=length(rel-tip);
                            float twinkle=.72+.28*sin(t*(6.5+rnd.x*4.)+fk*2.9);
                            float streak=exp(-dLine*dLine*190000.)*smoothstep(0.,1.,proj)*.58;
                            float ember=exp(-dTip*dTip*95000.)*.78+exp(-dTip*190.)*.10;
                            float3 tint=mix(champagne,float3(1.,.91,.70),rnd.y*.35);
                            c+=tint*s.newYear*nightMask*fadeOut*twinkle*(streak+ember)*.60;
                        }
                    }
                }
            }
        }
    }
    for(int i=0;i<2;i++){
        float2 q=p*float2(3.7+i*2.,25.+i*14.);
        q.x-=t*(.008+i*.007);
        q.y+=float(i)*91.+.76*sin(4.*p.x+float(i));
        float cloud=fb(noise,q);
        float alpha=smoothstep(.47,.77,cloud)*(.07+.21*smoothstep(.025,.41,p.y));
        float3 edge=mix(float3(1,.974,.94),light,s.gold);
        float3 mist=mix(s.mid.rgb,edge,.58+.4*exp(-sun*4.));
        c=mix(c,mix(mist,s.mid.rgb,s.night*.87),alpha);
    }
    return c;
}

float3 landscape(float2 p, constant State &s, texture2d<float> art,texture2d<float> old,
                 texture2d<float> noise) {
    float4 layer=art.sample(linearSampler,p);
    if(s.fade<1.) layer=mix(old.sample(linearSampler,p),layer,s.fade);
    float3 c=layer.rgb;
    if(layer.a<1.) c+=(1.-layer.a)*heavens(p,s,noise);
    float2 d=(p-s.geo.zw)*float2(s.aspect,1.);
    if(s.mode.x>.5){
        float paintY=.5+(p.y-.5)*min(1.,(3000./2198.)/s.aspect);
        float skyMask=1.-smoothstep(s.geo.x-.15,s.geo.x+.03,s.mode.z>.5 ? paintY : p.y);
        float3 moonlit=c*float3(.14,.26,.46)+s.sky.rgb*.27;
        c=mix(c,moonlit,s.night);
        c+=float3(1.,.52,.25)*s.gold*.18*exp(-length(d)*4.);
        if(skyMask>0.) {
            float3 sky=heavens(p,s,noise);
            c=mix(c,sky,skyMask*(.10+.14*s.night));
            c+=max(sky-s.mid.rgb,0.)*skyMask*s.stars*.61;
        }
    } else if(s.mode.y>.5){
        float drift=fb(noise,p*float2(5.,43.)-float2(s.time*.036,0.));
        c=mix(c,s.haze.rgb,.56*drift*exp(-abs(p.y-.541)*15.));
        float a=s.time*.29;
        float projected=cos(a);
        float reach=d.x*projected;
        float axis=d.y-.07*reach;
        float beam=smoothstep(0.,.045,reach)*exp(-max(0.,reach)*4.8)
                   *exp(-abs(axis)/(.002+.08*max(0.,reach)))*projected*projected;
        c+=float3(1.,.84,.56)*(.22+.78*s.lamps)*(.27*beam+exp(-length(d)*225.)+.25*exp(-length(d)*38.));
    } else if(abs(d.y)<.075){
        for(int i=0;i<17;i++){
            float2 seed=hash2(float2(i,71.));
            float2 delta=d-(seed-.5)*float2(.24,.014);
            float r=length(delta);
            c+=float3(1.,.58,.21)*max(s.lamps,.4*s.christmas)*(.69+.24*sin(s.time+seed.y*24.))
               *(.83*exp(-r*786.)+.18*exp(-r*115.));
        }
    }
    if(s.anniversary>.01){
        // Warm amber sky lanterns drifting gently upward above the lakeside at dusk and night.
        float lanternVis=max(s.lamps,s.gold*.88);
        if(lanternVis>.06){
            for(int k=0;k<9;k++){
                float fk=float(k);
                float seed=fract(sin(fk*19.31+4.7)*43758.5453);
                float rise=fract(.14+fk*.107+s.time*(.011+.005*seed));
                float lx=.22+.56*fract(fk*.273+seed*.31)+.014*sin(s.time*(.42+.18*seed)+fk*2.4);
                float ly=.645-rise*.525;
                float depthScale=.72+.48*seed;
                float2 rel=(p-float2(lx,ly))*float2(s.aspect,1)/depthScale;
                // Elongated warm paper-lantern silhouette + soft amber aura.
                float body=length(rel*float2(1.45,1.));
                float sway=.88+.12*sin(s.time*(1.9+seed)+fk*3.1);
                float fadeEdge=smoothstep(0.,.10,rise)*(1.-smoothstep(.84,1.,rise));
                float core=exp(-body*body*54000.);
                float halo=exp(-body*46.)*.36+exp(-body*16.)*.11;
                float3 warmCore=float3(1.,.86,.55);
                float3 warmGlow=float3(1.,.54,.19);
                c+=(warmCore*core*.95+warmGlow*halo)*s.anniversary*lanternVis*fadeEdge*sway;
            }
        }
    }
    float fog=smoothstep(.48,.62,p.y)*(1.-smoothstep(.622,.673,p.y));
    c=mix(c,s.haze.rgb,fog*(.08+.26*s.autumn)*n(noise,float2(p.x*8.-s.time*.014,p.y*78.)));
    return c;
}

float3 motes(float3 col,float2 p,constant State &s) {
    float t=s.time;
    for(int i=0;i<3;i++){
        float depth=float(i);
        float scale=17.-depth*5.;
        float2 g=p*float2(s.aspect,1)*scale;
        float fall=.06+.13*depth;
        g.y-=t*fall*mix(.18,1.,max(s.snow,s.autumn));
        g.x-=t*.073+.14*sin(t*.29+depth);
        float2 h=hash2(floor(g)+11.6*i);
        float phase=t*(.45+h.y)+h.x*83.;
        float2 d=fract(g)-.5-(h-.5)*.51-.145*float2(sin(phase),.52*cos(phase*.67));
        float radius=max(s.pixel*.6,(.00071+.00064*depth)*(.6+h.y));
        float r=length(d)/(radius*scale);
        float snowAmount=max(s.snow,s.christmas*.92);
        float snowThreshold=mix(.21,.12,s.christmas);
        float snow=snowAmount*smoothstep(snowThreshold,snowThreshold+.15,h.x)*exp(-r*r*(1.7-depth*.48));
        float softSnow=snow+.22*snowAmount*step(.61,h.x)*exp(-r*r*.26);
        col=mix(col,float3(.94,.966,1),softSnow*(.56+.11*s.christmas-.094*depth));
        float2 leaf=d*float2(1.,2.)/(scale*radius*(1.5+s.autumn));
        leaf.y+=leaf.x*sin(phase);
        float flutter=exp(-dot(leaf,leaf))*(.55+.45*sin(phase*1.81));
        float3 petal=mix(float3(1,.9,.85),mix(float3(.57,.22,.14),float3(.92,.56,.19),h.y),s.autumn);
        col=mix(col,petal*(1.-.61*s.night),flutter*step(.82,h.x)*max(s.spring,s.autumn));
        float dayWarmMotes=max(s.summer,s.anniversary*.75);
        col+=float3(1,.81,.47)*dayWarmMotes*(1.-s.night)*.14*step(.84,h.x)*exp(-r*r);
    }
    float2 g=p*float2(s.aspect,1)*16.;
    g.y+=t*.095;
    float2 h=hash2(floor(g));
    float flicker=.5+.5*sin(t*(.8+h.x)+h.y*33.);
    float2 d=fract(g)-.5-(h-.5)*.53-.17*float2(sin(t*.45+h.y*11.),cos(t*.52+h.x*12.));
    float r=length(d);
    float fire=smoothstep(.69,.98,s.summer)*s.lamps*smoothstep(.76,.94,p.y)*step(.29,h.x);
    col+=float3(1,.77,.25)*(.20+.93*flicker)*fire*(.95*exp(-r*r*1700.)+.4*exp(-r*15.));
    return col;
}
fragment float4 compose(Vertex v [[stage_in]],constant State &s [[buffer(0)]],
    texture2d<float> art [[texture(0)]],texture2d<float> noise [[texture(1)]],
    texture2d<float> old [[texture(2)]]) {
    float2 p=v.uv;
    float3 c;
    float shore=1.-s.geo.y;
    if(s.mode.x>.5){
        float water=smoothstep(shore,shore+.10,p.y);
        if(s.mode.z>.5) {
            // Recover canvas coordinates after the aspect-fill crop. Exclude beach and boats.
            float ratio=s.aspect/(3000./2198.);
            float2 canvas=.5+(p-.5)*min(float2(1.),float2(ratio,1./ratio));
            float bank=.526+.225*canvas.x+.035*canvas.x*canvas.x;
            water=smoothstep(.602,.631,canvas.y)*(1.-smoothstep(bank-.02,bank,canvas.y));
            water*=smoothstep(.1,.25,canvas.x);
            water=max(water,smoothstep(.75,.81,canvas.x)*smoothstep(.613,.66,canvas.y)
                       *(1.-smoothstep(.80,.87,canvas.y-.16*(canvas.x-.75))));
        }
        float ripple=n(noise,float2(p.x*47.,p.y*990.-s.time*.38))-.5;
        c=landscape(p+water*ripple*float2(.002,.0009),s,art,old,noise);
        c+=water*smoothstep(.23,.5,ripple)*(.023+.13*exp(-abs(p.x-s.geo.z)*12.))*float3(.86,.88,1.);
    } else if(p.y<shore) c=landscape(p,s,art,old,noise);
    else {
        float depth=(p.y-shore)/s.geo.y;
        float2 q=float2(p.x*54.,p.y*1180.-s.time*.27);
        q.y+=s.mode.y*3.6*sin(p.x*14.+p.y*50.-s.time*.62);
        float wave=n(noise,q)+.46*n(noise,q*float2(2.9,.55)+float2(s.time*.42,0))-.73;
        float2 mirror=float2(p.x+wave*(.002+depth*.031),shore-.001-depth*s.geo.y+wave*(.002+.032*depth));
        float3 reflection=landscape(mirror,s,art,old,noise);
        float3 water=mix(s.haze.rgb,s.sky.rgb,.27+depth*.73);
        c=mix(reflection,water,.23+depth*.36)*(.96-depth*.17)+wave*.048;
        float glint=smoothstep(.12,.61,wave);
        float sun=abs(p.x-s.bodies.x)*s.aspect, moon=abs(p.x-s.bodies.z)*s.aspect;
        float beam=mix(exp(-sun*16.)*(.21+s.gold*.67),exp(-moon*22.)*.53,s.night);
        c+=mix(float3(1,.81,.49),float3(.67,.81,1),s.night)*beam*(glint+.14);
        float dx=abs((p.x-s.geo.z)*s.aspect-.004+.042*wave);
        c+=float3(1,.49,.12)*s.lamps*exp(-dx*61.-depth*3.)*(.23+glint);
        float4 fg=art.sample(linearSampler,p);
        if(s.fade<1.) fg=mix(old.sample(linearSampler,p),fg,s.fade);
        if(s.mode.y<.5) c=c*(1.-fg.a)+fg.rgb;
    }
    c*=s.grade.rgb;
    if(s.mode.y>.5 || s.mode.x>.5){
        float2 rain=float2(p.x*129.+p.y*13.,p.y*27.-s.time*2.9);
        float2 seed=hash2(floor(rain));
        float2 drop=(fract(rain)-.5)*float2(29.,4.);
        c+=.105*max(s.spring,s.autumn)*step(.84,seed.y)*exp(-dot(drop,drop));
    }
    c=motes(c,p,s);
    float grain=hash2(v.position.xy).x-.5;
    c+=grain*.031;
    return float4(c,1);
}
"""
