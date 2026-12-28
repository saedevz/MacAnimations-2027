import AppKit
import MetalKit
import MetalPerformanceShaders

let deskShaders = #"""
struct W { float2 res; float2 par; float2 cur; float asp, px, tw, drift, curOn, scene, fade, pad; };

constant float3 EMBER=float3(1.,.26,.10);
float ridge(float x,float s,float f){ return (vn(float2(x*f+s,s))-.5)+(vn(float2(x*f*2.3+s,s+4.))-.5)*.45+(vn(float2(x*f*5.1+s,s+8.))-.5)*.2; }
float dune(float x,float i){ return .16*sin(x*(1.1+.25*i)+i*2.3)+.05*sin(x*2.7+i*4.1)-.22-.2*i; }
float2 gal(float2 p){ p=rot(p,-.42); p.y*=2.2; return p; }
float3 bgEclipse(float2 p,float d){
  float2 q=float2(fbm(p*1.4+float2(0,-d)),fbm(p*1.4+float2(3.1,d))); float f=fbm(p*1.7+q*2.+d*.5);
  float3 c=float3(.012,.004,.007)+pow(f,3.)*mix(EMBER*.7,float3(.5,.05,.28),q.x)*.75;
  float r=length(p); float2 a=p/max(r,1e-4); float e=max(r-.36,0.);
  float ray=vn(a*2.6+float2(d*3.,1.))*vn(a*7.+float2(4.,-d*4.))+.35*vn(a*17.+d*5.);
  c+=EMBER*exp(-e*3.2)*(.12+1.5*ray*ray)+float3(1.,.6,.3)*exp(-e*13.)*(.5+1.3*ray); return c; }
float3 bgAurora(float2 p,float d,float tw){
  float3 c=mix(float3(.010,.030,.045),float3(.006,.008,.028),ss(-.4,.9,p.y));
  for(int i=0;i<3;i++){ float k=float(i); float wv=fbm(float2(p.x*.8+k*4.,d*1.5+k));
    float y=-.12+.27*k+.42*(wv-.5)+.10*sin(p.x*1.4+tw*.1+k*2.); float h=p.y-y;
    float st=.35+.9*vn(float2(p.x*9.+wv*14.+k*7.,d*7.))*(.5+vn(float2(p.x*23.+wv*20.,d*11.)));
    float b=ss(-.05,.02,h)*exp(-max(h,0.)*(2.9-.3*k))*st*(.35+.9*vn(float2(p.x*1.1-d*3.,k*5.)));
    c+=b*mix(float3(.10,1.,.50),float3(.50,.20,1.),ss(.05,.75,h))*(.85-.2*k); }
  return c; }
float3 bgOcean(float2 p,float d){
  float2 m=p-float2(0,.40); float r=length(m); float3 c=mix(float3(.030,.075,.13),float3(.006,.013,.045),ss(-.15,.95,p.y));
  float cl=fbm(float2(p.x*1.1+d*1.6,p.y*3.2)); float3 lt=float3(.62,.80,1.);
  c+=lt*(.22*exp(-r*2.6)+.35*exp(-r*8.)); c+=pow(cl,2.6)*lt*(.10+.55*exp(-r*2.)); return c; }
float3 bgGalaxy(float2 p,float d,float tw){
  float2 q=gal(p); float r=length(q)+1e-3,a=atan2(q.y,q.x); float n=fbm(q*2.4+3.);
  float arm=pow(.5+.5*cos(2.*a+5.2*log(r)+n*1.8+tw*.1),2.2); float3 c=float3(.006,.006,.016);
  float dust=fbm(q*4.5+9.); c+=arm*exp(-r*1.45)*(.35+dust)*mix(float3(1.,.62,.42),float3(.34,.42,1.),ss(.15,.9,r))*1.25;
  c+=pow(fbm(q*6.+20.),5.)*arm*exp(-r)*float3(1.,.2,.55)*5.; c*=1-.55*ss(.5,.75,dust)*ss(.1,.35,r);
  c+=float3(1.,.82,.58)*(exp(-r*7.)*1.5+exp(-r*2.6)*.32); c+=pow(fbm(p*1.3+d*.4),4.)*float3(.20,.12,.5)*.8; return c; }
float3 bgDunes(float2 p,float d){
  float g=ss(-.35,1.,p.y); float3 c=mix(float3(.95,.36,.13),float3(.30,.08,.24),ss(0.,.45,g)); c=mix(c,float3(.035,.022,.10),ss(.35,1.,g)); c*=.62;
  float cl=fbm(float2(p.x*.8+d*1.4,p.y*5.)); c+=pow(cl,3.)*float3(1.,.45,.28)*.85*ss(1.,.1,p.y);
  float r=length(p-float2(0,.08)); c+=float3(1.,.55,.22)*(.45*exp(-r*2.6)); return c; }

fragment float4 wBg(V in [[stage_in]], constant W&w [[buffer(0)]]) {
  float2 p=float2((in.uv.x*2-1)*w.asp,1-in.uv.y*2); float d=w.drift; int k=int(w.scene+.5);
  if(k>0){ float2 q=p-w.par*.02; float3 o=k==1?bgEclipse(q,d):k==2?bgAurora(q,d,w.tw):k==3?bgOcean(q,d):k==4?bgGalaxy(q,d,w.tw):bgDunes(q,d);
    float l=length(p-w.cur); o+=w.curOn*(k==1||k==5?EMBER:k==4?VIOLET:JADE)*.06*exp(-l*l*22.); return float4(max(o,0.),1); }
  float2 q=float2(fbm(p*1.3+float2(0,-d)),fbm(p*1.3+float2(5.2,d*.8)));
  float f=fbm(p*1.6+q*1.9+float2(d*.5,-d*.7));
  float3 c=mix(float3(.006,.010,.022),float3(.010,.026,.038),in.uv.y);
  c+=pow(f,3.)*mix(JADE*float3(.4,.62,.75),VIOLET*.9,ss(.35,.75,q.x))*.85+GOLD*pow(q.y,5.)*.3;
  float2 m=p-w.par*.03; float r=length(m);
  c+=GOLD*.13*exp(-r*3.4)+JADE*.07*exp(-r*1.7);
  float2 a=m/max(r,1e-4); float ray=pow(vn(a*3.2+float2(d*1.6,9.))*vn(a*7.+float2(3.,-d*1.4)),1.6)*ss(.1,.55,r);
  c+=ray*exp(-r*1.3)*(GOLD*.25+JADE*.25);
  float cr=length(p-w.cur); c+=w.curOn*JADE*.10*exp(-cr*cr*22.);
  return float4(c,1);
}
fragment float4 wScene(V in [[stage_in]], constant W&w [[buffer(0)]], texture2d<float> bg [[texture(0)]]) {
  constexpr sampler s(filter::linear,address::clamp_to_edge);
  float2 p=float2((in.uv.x*2-1)*w.asp,1-in.uv.y*2); float3 c=bg.sample(s,in.uv).rgb;
  int k=int(w.scene+.5); float t=w.tw,d=w.drift; float2 b=p-w.par*.02; float sky=1;
  if(k==2) sky=ss(-.42,-.2,p.y); if(k==3) sky=ss(-.14,.1,p.y)*ss(.16,.24,length(b-float2(0,.40))); if(k==5) sky=ss(.45,.95,p.y); if(k==1) sky=ss(.36,.5,length(b));
  if(k==4){ float2 g=p*70.; float2 gi=floor(g); float gh=h21(gi+41.); float lum=dot(c,float3(.35)); if(gh>1.-.30*min(lum*2.2,1.)){ float2 o=float2(h21(gi+5.),h21(gi+7.))*.7+.15; float l=length(fract(g)-o)/70.;
    c+=mix(float3(1.,.8,.6),float3(.7,.8,1.),h21(gi+9.))*exp(-l*l/(w.px*w.px*.8))*.55; } }
  float2 sp=(p-w.par*.008)*26.; float2 id=floor(sp); float h=h21(id+3.);
  if(h>.84){ float2 o=float2(h21(id+11.),h21(id+17.))*.7+.15; float d=length(fract(sp)-o)/26.; float tk=sin(w.tw*(.5+.05*floor(h21(id+23.)*20.))+h*80.);
    c+=float3(.8,.95,1.)*exp(-d*d/(w.px*w.px*1.5))*(.3+.7*tk*tk)*(h-.82)*3.5*sky; }
  if(k==1){ float r=length(b); c*=ss(.36-w.px,.36+w.px,r); c+=float3(1.,.62,.34)*(exp(-abs(r-.361)/(w.px*1.6))*1.3+exp(-abs(r-.361)*60.)*.3);
    float2 f=b-.361*float2(cos(t*.05+.9),sin(t*.05+.9)); float l=length(f); c+=float3(1.,.88,.7)*(exp(-l*42.)*4.+.0011/(abs(f.y)+.004)*exp(-abs(f.x)*7.)*.5+exp(-l*9.)*.4); }
  if(k==2 && p.y<.12){ float2 g=p-w.par*.03; for(int i=0;i<3;i++){ float q=float(i); float h=g.y-(-.42-.17*q+ridge(g.x-w.par.x*.02*q,3.+q*9.,1.1+q*.35)*(.50-.06*q));
      float m=ss(w.px,-w.px,h); float3 bc=mix(float3(.016,.052,.062),float3(.002,.006,.010),q*.5); bc+=float3(.10,.55,.36)*exp(h*(16.+8.*q))*(.20-.06*q); c=mix(c,bc,m); } }
  if(k==3){ float hz=-.16; float3 lt=float3(.80,.90,1.); float2 m=b-float2(0,.40); float r=length(m); float in_=ss(.19+w.px,.19-w.px,r);
    if(in_>0){ float cr=fbm(m*11.+4.)*.6+fbm(m*27.)*.4; c=mix(c,lt*(.72+.55*cr)*(1.-.35*ss(.08,.19,r)),in_); }
    if(p.y<hz){ float dp=hz-p.y; float z=1./(dp+.035); float s1=vn(float2(p.x*z*1.7+d*7.,z*7.+d*34.)),s2=vn(float2(p.x*z*4.3-d*11.,z*17.+d*52.)),s3=vn(float2(p.x*z*9.,z*31.-d*60.)); float wv=s1*.5+s2*.32+s3*.18;
      c=mix(float3(.022,.060,.10),float3(.003,.010,.024),ss(0.,.7,dp))*(.55+.9*wv); float wd=.10+dp*.62; float col=exp(-pow((p.x-b.x*0.+w.par.x*.01)/wd,2.));
      c+=lt*col*ss(.52,.80,wv)*(1.5-.8*ss(0.,.8,dp)); c+=float3(.12,.42,.52)*pow(wv,4.)*.35; }
    c+=lt*exp(-abs(p.y-hz)*70.)*.10*exp(-p.x*p.x*1.2); }
  if(k==5){ float2 s=b-float2(0,.08); float r=length(s); c=mix(c,mix(float3(1.7,.62,.20),float3(1.9,1.25,.62),ss(-.32,.3,s.y)),ss(.30+w.px,.30-w.px,r));
    if(p.y<.12) for(int i=0;i<4;i++){ float q=float(i); float x=p.x-w.par.x*(.01+.015*q); float y=dune(x,q),sl=(dune(x+.01,q)-y)/.01; float h=p.y-y; float m=ss(w.px,-w.px,h);
      float rip=.5+.5*sin((h*(1.+q*.2)+.03*sin(x*5.+q))*150./(1.+q*.6)+vn(float2(x*6.,q*5.))*5.); float light=.5-.9*sl*sign(x+.001)*-1.*ss(0.,.3,abs(x));
      float3 dc=mix(float3(.62,.24,.12),float3(.06,.022,.06),q/3.)*(.45+.75*clamp(light,0.,1.))*(1.-.10*rip); dc+=float3(1.,.55,.22)*exp(h*34.)*(.42-.09*q); dc*=1.-.45*ss(0.,-.4,h); c=mix(c,dc,m); } }
  if(k>0) return float4(max(c,0.)*w.fade,1);
  float2 m=p-w.par*.03;
  c+=moon(m/.84,.335,1.,1.3,w.px/.84,w.tw)*.80;
  c+=sigilG((p-w.par*.018)/.84,w.tw*.2,3.5,1.,w.tw*.10,w.tw*.05,w.px/.84)*(.42+.06*sin(w.tw*.5));
  return float4(max(c,0.)*w.fade,1);
}
struct Dot { float2 p; float size; float al; float4 col; };
vertex PV wDot(uint i [[vertex_id]], const device Dot*b [[buffer(0)]], constant W&w [[buffer(1)]]) {
  Dot d=b[i]; PV o; o.kind=0; o.pos=float4(d.p.x/w.asp,d.p.y,0,1); o.size=clamp(d.size*w.res.y*1.1,1.,80.); int k=int(w.scene+.5); bool g=d.col.r>.5; float3 c=d.col.rgb; float a=1;
  if(k==1){ c=g?float3(1.,.62,.28):EMBER; a=.9; } if(k==2){ c=g?float3(.6,.45,1.):float3(.3,1.,.7); a=.5; } if(k==3){ c=g?float3(1.,.9,.7):float3(.45,.8,1.); a=.45; }
  if(k==4){ c=g?float3(1.,.75,.55):float3(.5,.6,1.); a=.7; } if(k==5){ c=g?float3(1.,.85,.5):float3(1.,.5,.2); a=.75; }
  o.col=float4(c*1.25,d.al*a*w.fade); return o;
}
// ---- charger ----
struct C { float t, level, px, pad; };
fragment float4 cF(V in [[stage_in]], constant C&u [[buffer(0)]], texture2d<float> txt [[texture(0)]]) {
  constexpr sampler s(filter::linear,address::clamp_to_edge);
  float2 p=float2(in.uv.x*2-1,1-in.uv.y*2)*1.06; float r=length(p), t=u.t; float px=u.px*1.06;
  float out=1-ss(2.45,2.95,t), in_=ss(0.,.35,t);
  float ang=fract(.25-atan2(p.y,p.x)/TAU);            // clockwise from the top
  float prog=ss(.35,1.45,t)*u.level;
  float lit=ss(prog+.004,prog-.004,ang)*step(.001,prog); if(prog>.999) lit=1;
  float hit=t>1.45?exp(-(t-1.45)*4.):0.;
  float3 c=sigilG(p/(.90+.10*in_),t,1.5+ss(0.,.9,t)*2.,1.,t*.5+1.,t*.35,px)*mix(.16,1.05,lit)*(1+hit*1.6);
  float ring=ss(.017+px,.017-px,abs(r-.395));
  c+=ring*mix(float3(.03,.09,.07),mix(JADE,GOLD,.15)*1.3,lit);
  c+=JADE*exp(-abs(r-.395)*26.)*lit*.45;
  float da=abs(ang-prog); da=min(da,1-da);
  c+=float3(.9,1.,.85)*exp(-da*da*TAU*TAU*r*r*500.)*exp(-pow((r-.395)*24.,2.))*3.*ss(.35,.45,t)*(1-ss(1.45,1.8,t));
  float R=(t-1.45)*1.5+.4; if(t>1.45) c+=(JADE+GOLD*.4)*exp(-pow((r-R)*22.,2.))*hit*1.1;
  c+=JADE*hit*.28*exp(-r*2.5);
  float2 q=p/float2(.30,.30)*.5+.5; float tx=(q.x>0&&q.x<1&&q.y>0&&q.y<1)?txt.sample(s,float2(q.x,1-q.y)).r:0.;
  c+=float3(1.,.98,.92)*tx*1.5*ss(.25,.6,t);
  c*=ss(1.06,.90,r);
  c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14); c=clamp(c,0.,1.);
  float disc=.80*ss(1.04,.80,r); float a=max(disc,max(c.r,max(c.g,c.b)));
  return float4((c+float3(.008,.020,.022)*disc),a)*in_*out;
}
vertex PV cDot(uint i [[vertex_id]], constant C&u [[buffer(1)]]) {
  float a=h11(i*1.7+.3),b=h11(i*2.3+1.1),c=h11(i*3.1+2.7); float t=u.t; PV o; o.kind=0;
  float k=clamp((t-.1-a*.9)/.75,0.,1.); float r=mix(1.0,.40,k*k), th=b*TAU+k*1.6; float al=ss(0.,.2,k)*(1-ss(.85,1.,k));
  if(t>1.45){ float s=t-1.45; r=.40+.6*(1-exp(-s*(1.5+2.*c))); th=b*TAU+s*.4; al=exp(-s*3.)*.9; }
  float2 p=float2(cos(th),sin(th))*r/1.06; o.pos=al<.004?float4(5,5,0,1):float4(p,0,1);
  o.size=(.012+.016*c)/u.px*2.*.55; o.col=float4(mix(JADE,GOLD,step(.7,c))*1.2,al*ss(1.,.85,r)*(1-ss(2.3,2.7,t))); return o;
}
"""#

struct WU { var res: SIMD2<Float>, par: SIMD2<Float>, cur: SIMD2<Float>; var asp, px, tw, drift, curOn, scene, fade: Float; var pad: Float = 0 }
let sceneNames = ["Moon Circle", "Crimson Eclipse", "Aurora Peaks", "Midnight Ocean", "Spiral Galaxy", "Golden Dunes"]
/// The chosen wallpaper, shared between the Wallpapers app and MoonDesk.
enum Choice { static let store = UserDefaults(suiteName: "local.moondesk.settings")!, changed = Notification.Name("local.moondesk.sceneChanged")
    static var scene: Int { get { store.synchronize(); return min(max(store.integer(forKey: "scene"), 0), sceneNames.count - 1) } set { store.set(newValue, forKey: "scene"); store.synchronize() } } }
struct Dot { var p: SIMD2<Float>, size: Float, al: Float, col: SIMD4<Float> }
struct Mote { var R, th, w, ph, size, al: Float; var off = SIMD2<Float>.zero, vel = SIMD2<Float>.zero; var col: SIMD4<Float> }

func pipeline(_ dev: MTLDevice, _ lib: MTLLibrary, _ v: String, _ f: String, _ fmt: MTLPixelFormat, add: Bool = false) throws -> MTLRenderPipelineState {
    let d = MTLRenderPipelineDescriptor(); d.vertexFunction = lib.makeFunction(name: v); d.fragmentFunction = lib.makeFunction(name: f)
    let c = d.colorAttachments[0]!; c.pixelFormat = fmt
    if add { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .zero; c.destinationAlphaBlendFactor = .one }
    return try dev.makeRenderPipelineState(descriptor: d)
}

final class WallRenderer {
    let queue: MTLCommandQueue, w: Int, h: Int, asp: Float
    private let bgP, scP, dotP, brP, fiP: MTLRenderPipelineState, bg, sc, b0, b1, b2: MTLTexture, s1, s2: MPSImageGaussianBlur
    private var motes: [Mote] = [], bufs: [MTLBuffer] = [], bi = 0, par = SIMD2<Float>.zero, cur = SIMD2<Float>.zero, on: Float = 0, clock = 0.0, fade: Float = 0; private(set) var scene: Int; var target: Int
    init(_ q: MTLCommandQueue, _ lib: MTLLibrary, width: Int, height: Int, scene: Int = 0) throws {
        self.scene = scene; target = scene; queue = q; w = width; h = height; asp = Float(width) / Float(height); let dev = q.device
        bgP = try pipeline(dev, lib, "fsq", "wBg", .rgba16Float); scP = try pipeline(dev, lib, "fsq", "wScene", .rgba16Float)
        dotP = try pipeline(dev, lib, "wDot", "partF", .rgba16Float, add: true); brP = try pipeline(dev, lib, "fsq", "brightF", .rgba16Float)
        fiP = try pipeline(dev, lib, "fsq", "finalF", .bgra8Unorm)
        func tex(_ k: Int) throws -> MTLTexture { let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: max(width / k, 1), height: max(height / k, 1), mipmapped: false)
            d.usage = [.renderTarget, .shaderRead, .shaderWrite]; d.storageMode = .private
            guard let t = dev.makeTexture(descriptor: d) else { throw RenderError(description: "texture") }; return t }
        bg = try tex(6); sc = try tex(1); b0 = try tex(4); b1 = try tex(4); b2 = try tex(4)
        s1 = MPSImageGaussianBlur(device: dev, sigma: Float(height) / 4 * 0.007); s2 = MPSImageGaussianBlur(device: dev, sigma: Float(height) / 4 * 0.04)
        s1.edgeMode = .clamp; s2.edgeMode = .clamp
        var rng = SeededRNG(s: 99); func r() -> Float { Float.random(in: 0..<1, using: &rng) }
        for _ in 0..<1300 { let R = 0.33 + 1.55 * pow(r(), 0.8), g = r(), s = r()
            motes.append(Mote(R: R, th: r() * 6.2832, w: (0.02 + 0.03 * r()) / (0.3 + R), ph: r() * 6.2832, size: 0.0035 + 0.007 * s * s, al: 0.15 + 0.6 * r() * r(),
                              col: g > 0.68 ? SIMD4(1, 0.7, 0.3, 1) : SIMD4(0.16, 1, 0.58, 1))) }
        for _ in 0..<3 { guard let b = dev.makeBuffer(length: MemoryLayout<Dot>.stride * motes.count, options: .storageModeShared) else { throw RenderError(description: "buffer") }; bufs.append(b) }
    }
    /// cursor: scene units (y up, -1...1), nil when on another display
    func encode(_ cb: MTLCommandBuffer, to out: MTLTexture, dt: Double, cursor: SIMD2<Float>?) {
        clock += dt; let f = Float(min(dt, 0.05)), wrap = 2 * Double.pi * 20, tw = Float(clock.truncatingRemainder(dividingBy: wrap)) // every periodic term repeats exactly here
        if scene != target { fade -= f * 3; if fade <= 0 { scene = target; fade = 0 } } else { fade = min(1, fade + f * 2) } // dip to black between wallpapers
        let old = cur; if let c = cursor { if on < 0.01 { cur = c } else { cur += (c - cur) * min(1, f * 12) } }
        on += ((cursor == nil ? 0 : 1) - on) * min(1, f * 4); par += ((cursor == nil ? .zero : cur) - par) * min(1, f * 1.5)
        let cv = cursor == nil ? .zero : (cur - old) / max(f, 0.001), sp = min(simd_length(cv), 4)
        bi = (bi + 1) % 3; let p = bufs[bi].contents().bindMemory(to: Dot.self, capacity: motes.count)
        for i in motes.indices {
            var m = motes[i]; m.th += m.w * f; if m.th > 6.2832 { m.th -= 6.2832 }
            let breathe = m.R + 0.02 * sin(tw * 0.4 + m.ph), home = SIMD2(cos(m.th), sin(m.th)) * breathe + par * 0.045 * m.R
            let d = home + m.off - cur, l = max(simd_length(d), 0.001)
            if on > 0.01 && l < 0.34 { let k = (1 - l / 0.34) * on, n = d / l; m.vel += (n * k * (1.6 + sp * 2) + SIMD2(-n.y, n.x) * k * 1.3 + cv * k * 0.35) * f * 2 }
            m.vel -= (m.off * 5 + m.vel * 2.2) * f; m.off += m.vel * f; motes[i] = m
            let s = min(simd_length(m.vel) * 1.4, 1.2), tk = 0.65 + 0.35 * sin(tw * (0.5 + 0.05 * Float(i % 30)) + m.ph)
            p[i] = Dot(p: home + m.off, size: m.size * (1 + s * 0.5), al: m.al * tk * (1 + s * 1.5), col: m.col)
        }
        var u = WU(res: SIMD2(Float(w), Float(h)), par: par, cur: cur, asp: asp, px: 2 / Float(h), tw: tw, drift: Float((clock * 0.022).truncatingRemainder(dividingBy: 4096)), curOn: on, scene: Float(scene), fade: fade * fade * (3 - 2 * fade))
        var fu = Uniforms(t: 3, asp: asp, px: 2 / Float(h), res: SIMD2(Float(w), Float(h)))
        func pass(_ t: MTLTexture, _ body: (MTLRenderCommandEncoder) -> Void) { let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = t; d.colorAttachments[0].loadAction = .dontCare; d.colorAttachments[0].storeAction = .store
            guard let e = cb.makeRenderCommandEncoder(descriptor: d) else { return }; e.setFragmentBytes(&u, length: MemoryLayout<WU>.stride, index: 0); body(e); e.endEncoding() }
        func tri(_ e: MTLRenderCommandEncoder, _ p: MTLRenderPipelineState, _ t: [MTLTexture]) { e.setRenderPipelineState(p); for (i, x) in t.enumerated() { e.setFragmentTexture(x, index: i) }; e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }
        pass(bg) { tri($0, bgP, []) }
        pass(sc) { tri($0, scP, [bg]); $0.setRenderPipelineState(dotP); $0.setVertexBuffer(bufs[bi], offset: 0, index: 0); $0.setVertexBytes(&u, length: MemoryLayout<WU>.stride, index: 1)
            $0.drawPrimitives(type: .point, vertexStart: 0, vertexCount: motes.count) }
        pass(b0) { tri($0, brP, [sc]) }
        s1.encode(commandBuffer: cb, sourceTexture: b0, destinationTexture: b1); s2.encode(commandBuffer: cb, sourceTexture: b0, destinationTexture: b2)
        pass(out) { $0.setFragmentBytes(&fu, length: MemoryLayout<Uniforms>.stride, index: 0); tri($0, fiP, [sc, b1, b2]) }
    }
}

final class WallView: NSObject, MTKViewDelegate {
    let window: NSWindow, view: MTKView, r: WallRenderer, screen: NSScreen; let sem = DispatchSemaphore(value: 2)
    var last = 0.0, frames = 0, gpu = 0.0
    init(_ s: NSScreen, _ q: MTLCommandQueue, _ lib: MTLLibrary) throws {
        screen = s; let ph = min(s.frame.height * s.backingScaleFactor, 1200), pw = ph * s.frame.width / s.frame.height
        r = try WallRenderer(q, lib, width: Int(pw), height: Int(ph), scene: Choice.scene)
        window = NSWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false); window.setFrame(s.frame, display: false)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow))); window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.ignoresMouseEvents = true; window.isReleasedWhenClosed = false; window.hasShadow = false; window.backgroundColor = .black; window.animationBehavior = .none; window.title = "MoonDesk"
        view = MTKView(frame: NSRect(origin: .zero, size: s.frame.size), device: q.device)
        super.init()
        view.colorPixelFormat = .bgra8Unorm; view.preferredFramesPerSecond = 30; view.autoResizeDrawable = false; view.drawableSize = CGSize(width: r.w, height: r.h); view.delegate = self
        window.contentView = view; window.orderFrontRegardless()
        NotificationCenter.default.addObserver(self, selector: #selector(occ), name: NSWindow.didChangeOcclusionStateNotification, object: window)
    }
    @objc func occ() { view.isPaused = !window.occlusionState.contains(.visible) && frames > 2 } // nobody can see it: rest
    func close() { view.isPaused = true; view.delegate = nil; NotificationCenter.default.removeObserver(self); window.orderOut(nil) }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        guard sem.wait(timeout: .now()) == .success else { return }
        guard let d = view.currentDrawable, let cb = r.queue.makeCommandBuffer() else { sem.signal(); return }
        let now = CACurrentMediaTime(), dt = last == 0 ? 0.033 : min(now - last, 0.1); last = now
        let m = NSEvent.mouseLocation, f = screen.frame
        let c: SIMD2<Float>? = f.insetBy(dx: -1, dy: -1).contains(m) ? SIMD2(Float((m.x - f.midX) / f.height * 2), Float((m.y - f.midY) / f.height * 2)) : nil
        r.encode(cb, to: d.texture, dt: dt, cursor: c); let s = sem
        cb.addCompletedHandler { [weak self] b in s.signal(); let g = b.gpuEndTime - b.gpuStartTime; DispatchQueue.main.async { self?.gpu += g } }
        cb.present(d); cb.commit(); frames += 1
        if frames == 3 { occ() }
    }
}
