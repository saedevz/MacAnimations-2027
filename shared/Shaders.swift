// All visuals are a pure function of time, so dropped frames can never corrupt the animation.
let shaderSource = #"""
#include <metal_stdlib>
using namespace metal;
constant float TAU = 6.2831853;
constant float HIT = 4.55;
constant float3 GOLD = float3(1.0,0.70,0.30);
constant float3 JADE = float3(0.16,1.0,0.58);
constant float3 VIOLET = float3(0.42,0.22,0.95);
struct U { float t; float asp; float px; float seed; float2 res; float2 pad; };
struct V { float4 pos [[position]]; float2 uv; };

vertex V fsq(uint i [[vertex_id]]) {
  float2 q = float2((i<<1)&2, i&2);
  V o; o.pos = float4(q*2-1,0,1); o.uv = float2(q.x,1-q.y); return o;
}
float h21(float2 p){ uint2 q=uint2(int2(floor(p+.5))); uint n=q.x*1597334677u^q.y*3812015801u; n=(n^(n>>15))*2246822519u; n^=n>>13; return float(n&0xffffffu)/16777216.; }
float h11(float p){ return fract(sin(p*127.1)*43758.5453); }
float vn(float2 p){ float2 i=floor(p),f=fract(p); f=f*f*(3-2*f);
  return mix(mix(h21(i),h21(i+float2(1,0)),f.x),mix(h21(i+float2(0,1)),h21(i+float2(1,1)),f.x),f.y); }
float fbm(float2 p){ float a=.5,s=0; for(int i=0;i<4;i++){ s+=a*vn(p); p=float2(p.x*1.6-p.y*1.2,p.x*1.2+p.y*1.6)+7.3; a*=.5; } return s; }
float ss(float a,float b,float x){ return smoothstep(a,b,x); }
float2 P(float2 uv, constant U&u){ return float2((uv.x*2-1)*u.asp, 1-uv.y*2); }
float2 rot(float2 p,float a){ float c=cos(a),s=sin(a); return float2(c*p.x-s*p.y,s*p.x+c*p.y); }
float seg(float2 p,float2 a,float2 b){ float2 e=b-a,w=p-a; return length(w-e*clamp(dot(w,e)/max(dot(e,e),1e-5),0.,1.)); }
float collapse(float t){ float x=clamp((t-3.85)/(HIT-3.85),0.,1.); return 1-x*x*x; }

// ---- volumetric fog and light, half resolution ----
fragment float4 bgF(V in [[stage_in]], constant U&u [[buffer(0)]]) {
  float2 p=P(in.uv,u); float t=u.t; float r=length(p);
  float before=1-step(HIT,t), since=max(t-HIT,0.);
  float2 q=rot(p, before*(0.9*exp(-r*1.4))*ss(1.,4.4,t)*2.0);
  float2 w=float2(fbm(q*1.5+float2(0,-t*.12)),fbm(q*1.5+float2(5.2,t*.09)));
  float f=fbm(q*1.8+w*1.9+float2(t*.05,-t*.10));
  float3 c=mix(float3(.004,.007,.016),float3(.010,.022,.034),in.uv.y);
  float en=ss(.2,2.2,t)*mix(1.,.25,before*(1-collapse(t)));
  float d=pow(f,3.2);
  c+=en*d*mix(JADE*float3(.4,.62,.75),VIOLET*.8,ss(.35,.75,w.x))*1.15;
  c+=en*GOLD*pow(w.y,5.)*.5;
  float2 mc=before>.5?float2(0):float2(0,.47);
  float mr=length(p-mc);
  float mOn=before*ss(1.5,2.6,t)*collapse(t)+(1-before)*ss(5.3,6.4,t)*.45;
  c+=mOn*(GOLD*.24*exp(-mr*3.4)+JADE*.13*exp(-mr*1.7));
  // moonbeams
  float2 a=(p-mc)/max(mr,1e-4);
  float ray=pow(vn(a*3.2+float2(t*.22,9.))*vn(a*7.+float2(3.,-t*.2)),1.6)*ss(.10,.55,mr);
  c+=mOn*ray*exp(-mr*1.3)*(GOLD*.35+JADE*.30);
  // detonation
  float fl=(1-before)*exp(-since*4.2);
  c+=fl*(float3(1.,.93,.75)*3.2*exp(-r*1.6)+JADE*1.2*exp(-r*.7));
  float2 a2=p/max(r,1e-4);
  c+=(1-before)*exp(-since*2.2)*pow(vn(a2*9.+float2(since,4.)),4.)*exp(-r*.8)*(GOLD+JADE)*1.8;
  // implosion core
  float core=before*ss(3.7,HIT,t); c+=core*float3(.7,1.,.85)*exp(-r*mix(9.,38.,core))*2.4;
  return float4(max(c,0.),1);
}

float crescent(float2 p,float R){ return max(length(p)-R, R*.86-length(p-float2(R*.40,R*.14))); }

float3 moon(float2 p,float R,float draw,float fill,float px,float t){
  float d=crescent(p,R); if(d>.25) return float3(0);
  float a=atan2(p.y,p.x);                       // two sparks race from the right horn round to the left
  float along=1-abs(fract(a/TAU+.5)*2-1);       // 0 on the left, 1 on the right
  along=1-along; along=abs(a)/3.14159; along=1-along;
  float edge=1-along;                           // 0 at right, 1 at far left
  float m=ss(edge-.02,edge+.02,draw*1.06);
  float ln=exp(-abs(d)/(px*1.6))*1.5+exp(-abs(d)/(R*.045))*.35;
  float3 c=GOLD*ln*m;
  float head=exp(-abs(edge-draw*1.06)*26.)*exp(-abs(d)/(R*.05))*step(.001,draw)*(1-ss(.92,1.,draw));
  c+=float3(1.,.95,.8)*head*7.;
  float in_=ss(px,-px,d);
  if(in_>0 && fill>0){
    float2 n=p/R; float z=sqrt(max(0.,1-dot(n,n)));
    float cr=fbm(n*4.5+3.)*.6+fbm(n*11.)*.4;
    float lit=clamp(dot(float3(n,z),normalize(float3(-.65,.35,.55))),0.,1.);
    float3 body=mix(float3(.55,.25,.07),float3(1.,.86,.58),lit*(.55+.6*cr));
    float eng=abs(fract(length(n-float2(.40,.14))*15.)-.5);   // engraved arcs
    body*=mix(.62,1.,ss(.03,.16,eng));
    float front=ss(0.,.18,fill*1.35-(1-(n.y*.5+.5))-(cr-.5)*.3);
    body+=float3(.4,1.,.7)*front*(1-front)*5.;                // ignition edge
    c+=in_*body*max(front,0.)*(.35+1.1*lit);
  }
  return c;
}

float rune(float2 q,float id){       // invented glyphs on a 3x3 node grid
  float d=9;
  for(int i=0;i<4;i++){
    float k=id*7.+float(i)*3.1;
    float2 a=float2(floor(h11(k)*3.)-1,floor(h11(k+.7)*3.)-1)*float2(.24,.36);
    float2 b=float2(floor(h11(k+1.3)*3.)-1,floor(h11(k+2.1)*3.)-1)*float2(.24,.36);
    if(i==0){a=float2(0,-.36);b=float2(0,.36);}
    d=min(d,seg(q,a,b));
  } return d;
}
float arc(float2 p,float prog,float off){ float a=fract(atan2(p.y,p.x)/TAU+off); return ss(a-.004,a+.004,prog*1.01); }
float line(float d,float px){ return exp(-d*d/(px*px*1.8))+.22*exp(-d/(px*7.)); }

float3 sigilG(float2 p,float t,float g,float k,float aA,float aB,float px){
  float sc=max(k,.02); p/=sc; px/=sc;
  p=rot(p,(1-k)*3.5);
  float r=length(p); if(r>.99||r<.36) return float3(0);
  float3 c=float3(0);
  float g1=ss(1.55,2.5,g),g2=ss(1.8,2.9,g),g3=ss(2.05,3.2,g),g4=ss(2.3,3.5,g);
  float2 a=rot(p,aA), b=rot(p,-aB);
  c+=JADE*line(abs(r-.445),px)*arc(a,g1,.25)*1.1;
  c+=JADE*line(abs(r-.475),px*.8)*arc(b,g1,.75)*.7;
  if(r>.44&&r<.48){ float s=abs(fract(atan2(a.y,a.x)/TAU*96.)-.5)/96.*TAU*r;
    c+=JADE*line(s,px*.7)*arc(a,g1,.25)*.55; }
  // eight-pointed star
  float ang=atan2(b.y,b.x), w=TAU/8.; float fa=ang-w*floor(ang/w)-w*.5; float ds=9;
  for(int j=-1;j<=1;j++){ float x=r*cos(fa+j*w),y=r*sin(fa+j*w);
    if(abs(y)<.755*sin(TAU*3./16.)) ds=min(ds,abs(x-.755*cos(TAU*3./16.)));
    if(abs(y)<.755*sin(TAU*2./16.)) ds=min(ds,abs(x-.755*cos(TAU*2./16.))); }
  c+=mix(JADE,VIOLET*1.5,.35)*line(ds,px*.8)*arc(b,g2,.1)*.55*ss(.475,.49,r)*ss(.76,.75,r);
  // moon phases
  float m8=TAU/8.; float pa=atan2(a.y,a.x); float id=floor(pa/m8); float la=pa-(id+.5)*m8;
  float2 q=float2(r*cos(la)-.625,r*sin(la)); float dq=length(q)-.044;
  float on=ss(0.,.25,g3*2.-fmod(id+8.,8.)/8.);
  if(dq<.03){ c*=mix(1.,ss(-px,px*3.,dq),on);
    float ph=(fmod(id+8.,8.)-3.5)*.026; float sh=max(dq,.044-length(q-float2(0,ph)));
    c+=on*GOLD*(line(abs(dq),px)*1.3+ss(px,-px,sh)*.9); }
  c+=JADE*line(abs(r-.765),px)*arc(b,g2,.5)*1.2;
  c+=JADE*line(abs(r-.885),px*1.2)*arc(a,g3,.0)*1.2;
  c+=GOLD*line(abs(r-.905),px*.8)*arc(b,g4,.3)*.8;
  // rune band
  if(r>.77&&r<.88){ float N=44.; float ra=atan2(b.y,b.x)/TAU*N; float ci=floor(ra);
    float2 z=float2((fract(ra)-.5)*(TAU*.825/N)/.1,(r-.825)/.1);
    float cn=fmod(ci+N,N); float gl=ss(0.,.12,g4*1.15-h11(cn+9.));
    float fk=.65+.35*sin(t*5.+cn*2.4);
    c+=mix(JADE,float3(.8,1.,.85),gl*(1-ss(.2,.6,g4)))*line(rune(z,cn+1.)*.1,px)*gl*fk*1.25; }
  float pulse=1+.35*sin(t*7.)*ss(3.2,4.2,g)+(1-k)*2.5;
  return c*pulse;
}
float3 sigil(float2 p,float t,float px){ return sigilG(p,t,t,collapse(t),t*.22,t*.16,px); }

fragment float4 sceneF(V in [[stage_in]], constant U&u [[buffer(0)]],
    texture2d<float> bg [[texture(0)]], texture2d<float> txt [[texture(1)]], texture2d<float> tb [[texture(2)]]) {
  constexpr sampler s(filter::linear,address::clamp_to_edge);
  float t=u.t; float2 uv=in.uv; float2 p=P(uv,u); float since=t-HIT;
  float shock=0;
  if(since>0&&since<1.4){ float R=since*2.3; float d=length(p)-R; shock=exp(-d*d*90.)*exp(-since*2.4);
    float2 dir=normalize(p+1e-5); p-=dir*shock*.10; uv-=float2(dir.x/u.asp,-dir.y)*shock*.05; }
  float3 c=bg.sample(s,uv).rgb;
  // stars
  float2 sp=p*26.; float2 id=floor(sp); float h=h21(id+3.);
  if(h>.86){ float2 o=float2(h21(id+11.),h21(id+17.))*.7+.15; float d=length(fract(sp)-o)/26.;
    c+=ss(.3,1.8,t)*collapse(min(t,since>0?0.:t))*float3(.8,.95,1.)*exp(-d*d/(u.px*u.px*1.5))*(.35+.65*sin(t*2.+h*80.)*sin(t*2.+h*80.))*(h-.84)*4.; }
  if(since<0){
    float k=collapse(t);
    c+=moon(p/max(k,.02),.335,ss(.55,1.75,t),ss(1.5,2.5,t),u.px/max(k,.02),t)*ss(0.,.1,k);
    if(t>1.5) c+=sigil(p,t,u.px);
  } else {
    c+=shock*(JADE*1.3+GOLD*.8);
    float o=ss(5.5,6.5,t);
    if(o>0) c+=moon(p-float2(0,.47),.125,ss(5.4,6.2,t),ss(5.9,6.8,t),u.px,t)*.9;
    if(t>5.4){
      float cov=txt.sample(s,uv).r; float bl=tb.sample(s,uv).r;
      float rev=ss(-.14,.10,(t-5.65)*2.1-.35-(p.x/u.asp*.5+.5)+(vn(p*42.)-.5)*.16);
      c*=1-.55*rev*ss(.0,.5,bl);
      if(cov>.002){
        float2 e=2./u.res;
        float gx=tb.sample(s,uv+float2(e.x,0)).r-tb.sample(s,uv-float2(e.x,0)).r;
        float gy=tb.sample(s,uv-float2(0,e.y)).r-tb.sample(s,uv+float2(0,e.y)).r;
        float3 N=normalize(float3(-gx,-gy,.26));
        float3 Rf=reflect(float3(p.x*.25,p.y*.25,-1),N);
        // polished-metal environment: bright sky, dark horizon, warm floor
        float y=Rf.y+.30*sin(p.x*2.1+t*.9)*.35;
        float3 sky=mix(float3(.80,.88,.95),float3(1.12,1.10,1.04),ss(0.,.7,y));
        float3 flo=mix(float3(.95,.70,.36),float3(.60,.36,.14),ss(0.,-.8,y));
        float3 m=mix(flo,sky,ss(-.10,.10,y));
        m*=.80+.35*ss(.0,.35,abs(y));
        m+=pow(max(dot(N,normalize(float3(-.4,.7,.6))),0.),24.)*float3(1.,.95,.85)*.8;
        float q=p.x+p.y*.45;
        float s1=mix(-2.1,2.1,clamp((t-6.55)/1.15,0.,1.)), s2=mix(-2.1,2.1,clamp((t-8.0)/1.05,0.,1.));
        m+=float3(1.,.97,.88)*(exp(-pow((q-s1)/.085,2.))*2.6+exp(-pow((q-s1+.22)/.03,2.))*1.0+exp(-pow((q-s2)/.11,2.))*2.6);
        float ed=rev*(1-rev)*4.;
        c=mix(c,m*.92,cov*rev)+cov*ed*(JADE+GOLD)*1.6;
      }
    }
  }
  return float4(max(c,0.),1);
}

// ---- particles ----
struct Pt { float2 target; float2 aux; float4 rnd; };
struct PV { float4 pos [[position]]; float size [[point_size]]; float4 col; float kind; };
vertex PV partV(uint i [[vertex_id]], const device Pt*b [[buffer(0)]], constant U&u [[buffer(1)]]) {
  Pt q=b[i]; float4 r=q.rnd; float t=u.t; float kind=q.aux.x; PV o; o.kind=kind;
  float2 p=float2(9); float al=0, sz=1; float3 col=mix(JADE,GOLD,step(.72,r.w));
  float since=t-HIT;
  if(kind>1.5){                                   // star glints, fired as the shine passes
    p=q.target; float w=p.x+p.y*.45;
    float t1=6.55+1.15*(w+2.1)/4.2, t2=8.0+1.05*(w+2.1)/4.2;
    float g=exp(-pow((t-t1-.04)/.13,2.))+exp(-pow((t-t2-.04)/.15,2.));
    al=g*(.5+.7*r.y); sz=(.05+.10*r.x)*g; col=float3(1.,.95,.82);
  } else if(since<0){                             // spiral into the moon
    float born=.15+r.x*2.4; float a=clamp((t-born)/2.3,0.,1.); float e=1-pow(1-a,3.);
    float R=mix(1.5+r.y*1.3,.36+pow(r.z,1.6)*.85,e);
    float th=r.w*37.7+r.y*TAU+(t*.55+e*2.8)/(.35+R*.8);
    float k=collapse(t+r.x*.12); R*=k; th+=(1-k)*4.;
    p=float2(cos(th),sin(th))*R; p.y+=.02*sin(t*2.+r.x*40.);
    al=ss(0.,.25,a)*(.25+.75*r.z)*(.7+.3*sin(t*9.+r.x*90.)); al*=1+(1-k)*1.2;
    al*=ss(-.01,.05,R);
    sz=.0035+.006*r.y*r.y;
  } else {
    float th=r.x*TAU; float2 dir=float2(cos(th),sin(th));
    float2 blast=dir*(.25+1.7*r.y)*(1-exp(-since*4.5));
    blast+=float2(sin(since*2.+r.z*30.),cos(since*1.7+r.w*30.))*.07*since;
    if(kind<.5){                                  // forge the lettering
      float dl=(q.target.x/u.asp*.5+.5)*.55+r.z*.25;
      float a=clamp((since-.35-dl)/.85,0.,1.); float e=a*a*(3-2*a);
      float2 off=blast-q.target; off=rot(off,e*(r.w>.5?1.3:-1.3));
      p=q.target+off*(1-e);
      col=mix(col,float3(1.,.86,.55),e);
      al=(.55+.45*r.z)*(1-ss(6.1,6.75,t+r.w*.3))*mix(1.,.55,e); sz=mix(.0085,.0036,e)*(.6+.6*r.y);
    } else {                                      // embers that linger
      p=blast+float2(sin(t*.8+r.z*20.)*.05,since*(.02+.05*r.w));
      float tw=sin(t*(1.5+3.*r.w)+r.x*60.); al=(.18+.6*tw*tw)*ss(0.,.1,since); sz=.004+.009*r.z*r.z;
    }
    al+=exp(-since*6.)*.8;
  }
  o.pos=float4(p.x/u.asp,p.y,0,1); o.size=clamp(sz*u.res.y*.5*2.2,1.,240.);
  if(al<=.002) o.pos=float4(5,5,0,1);
  o.col=float4(col*1.25,al); return o;
}
fragment float4 partF(PV in [[stage_in]], float2 pc [[point_coord]]) {
  float2 q=pc*2-1; float d=length(q);
  if(in.kind>1.5){ float s=.010/(abs(q.x)+.012)*.010/(abs(q.y)+.012)*3.+exp(-abs(q.y)*42.)*exp(-abs(q.x)*4.)+exp(-abs(q.x)*42.)*exp(-abs(q.y)*4.)+exp(-d*d*30.);
    return float4(in.col.rgb*in.col.a*s*ss(1.,.5,d)*1.4,0); }
  float g=exp(-d*d*5.5)*ss(1.,.7,d); return float4((in.col.rgb+g*g*.5)*in.col.a*g,0);
}

fragment float4 brightF(V in [[stage_in]], texture2d<float> a [[texture(0)]]) {
  constexpr sampler s(filter::linear,address::clamp_to_edge); float2 e=1./float2(a.get_width(),a.get_height());
  float3 c=float3(0); for(int y=0;y<2;y++)for(int x=0;x<2;x++) c+=min(a.sample(s,in.uv+(float2(x,y)*2-1)*e).rgb,float3(8));
  c*=.25; float l=max(c.r,max(c.g,c.b)); return float4(c*ss(.25,1.1,l),1);
}
fragment float4 finalF(V in [[stage_in]], constant U&u [[buffer(0)]], texture2d<float> sc [[texture(0)]],
    texture2d<float> b1 [[texture(1)]], texture2d<float> b2 [[texture(2)]]) {
  constexpr sampler s(filter::linear,address::clamp_to_edge);
  float t=u.t, since=t-HIT; float2 uv=in.uv, q=uv-.5;
  float imp=since>0?exp(-since*5.):0;
  uv+=float2(sin(t*91.),cos(t*77.))*imp*.006;
  float ca=.0007+imp*.012+.004*ss(4.1,HIT,t)*(since<0?1.:0.); float2 o=q*ca;
  float3 c=float3(sc.sample(s,uv+o).r,sc.sample(s,uv).g,sc.sample(s,uv-o).b);
  c+=b1.sample(s,uv).rgb*.55+b2.sample(s,uv).rgb*.75;
  c*=1-.75*ss(.35,1.0,length(q*float2(1.15,1.1)));
  c*=ss(0.,.6,t);
  c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14);
  c+=(h21(floor(in.pos.xy)+floor(fract(t)*997.)*13.)-.5)*(1.6/255.+.012*clamp(1-c.g,0.,1.)*ss(0.,.6,t));
  return float4(clamp(c,0.,1.),1);
}
"""#
