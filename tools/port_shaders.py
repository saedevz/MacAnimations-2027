#!/usr/bin/env python3
"""Turns the Mac apps' Metal shaders into WebGL 2, so the website runs the same animation code."""
import re, pathlib, json
root = pathlib.Path(__file__).resolve().parent.parent
def swift_string(p): return re.search(r'#"""\n(.*?)\n"""#', (root/p).read_text(), re.S).group(1)+"\n"
base, desk = swift_string('shared/Shaders.swift'), swift_string('desk/Wallpaper.swift')

def fragment(src, name):
    i = src.index('fragment float4 '+name+'('); j = src.index('{', i); d = 0
    for k in range(j, len(src)):
        d += (src[k] == '{') - (src[k] == '}')
        if d == 0: return 'float4 '+name+'F() '+src[j:k+1], src[:i]+src[k+1:]
frags = {}
for n in ['bgF','sceneF','brightF','finalF','partF']: frags[n], base = fragment(base, n)
for n in ['wBg','wScene','cF']: frags[n], desk = fragment(desk, n)
def cut(s, a, b):
    i = s.index(a); return s[i:s.index(b, i)]
part = cut(base, 'vertex PV partV', '\n}\n')+'\n}\n'; part = 'void partV() '+part[part.index('{'):]
wdot = cut(desk, 'vertex PV wDot', '\n}\n')+'\n}\n'; cdot = cut(desk, 'vertex PV cDot', '\n}\n')+'\n}\n'
lib = base[base.index('constant float TAU'):]
lib = re.sub(r'vertex V fsq.*?\n}\n', '', lib, flags=re.S); lib = lib[:lib.index('// ---- particles')]
lib = re.sub(r'struct [UV] \{.*?\};\n', '', lib); lib = re.sub(r'float h21.*\n', '', lib)
dlib = cut(desk, 'constant float3 EMBER', 'struct Dot'); 
def conv(s):
    s = re.sub(r'\n?\s*constexpr sampler s\([^;]*;', '\n', s); s = re.sub(r'(\w+)\.sample\(s,', r'RT(\1,', s)
    s = s.replace('float2(a.get_width(),a.get_height())', 'float2(textureSize(a,0))').replace('in.uv', 'v_uv').replace('in.pos.xy', 'gl_FragCoord.xy')
    s = re.sub(r'constant [UWC]&\w+', '@U', s); s = s.replace(',@U', '').replace('constant ', 'const ')
    s = re.sub(r'\bP\(uv,u\)', 'P(uv)', s); s = re.sub(r'\bP\(v_uv,u\)', 'P(v_uv)', s)
    s = s.replace('j*w)', 'float(j)*w)')
    s = re.sub(r'//.*', '', s); keep = []
    def hold(m): keep.append(m.group(0)); return '\x01%s\x02' % chr(0xE000+len(keep)-1)
    s = re.sub(r'for\(int[^)]*\)|\b[ik](==|>)\d+|\d*\.?\d+e-\d+|\d+u\b|h11\(i\*', hold, s)
    s = re.sub(r'(?<![\w.])(\d+)(?![\w.])', r'\1.', s)
    s = re.sub('\x01(.)\x02', lambda m: keep[ord(m.group(1))-0xE000], s)
    for a, b in [('float','vec'),('int','ivec'),('uint','uvec')]: s = re.sub(r'\b'+a+r'([234])\b', b+r'\1', s)
    return re.sub(r'\batan2\(', 'atan(', s)
prelude = '''#version 300 es
precision highp float; precision highp int;
struct U { float t; float asp; float px; float amb; vec2 res; vec2 off; float zoom; };
struct W { vec2 res; vec2 par; vec2 cur; vec2 off; float asp, px, tw, drift, curOn, scene, fade, zoom; };
struct C { float t, level, px, amb, asp, zoom; vec2 off; };
uniform %s;
#define RT(t,c) texture(t,vec2((c).x,1.-(c).y))
#define fmod(a,b) mod(a,b)
float h21(vec2 p){ uvec2 q=uvec2(ivec2(floor(p+.5))); uint n=q.x*1597334677u^q.y*3812015801u; n=(n^(n>>15u))*2246822519u; n^=n>>13u; return float(n&0xffffffu)/16777216.; }
float powS(float a,float b){ return pow(abs(a),b); }
#define pow(a,b) powS(a,b)
'''
lib = conv(lib)
def rep(s, a, b, n=1):
    assert s.count(a) == n, (a, s.count(a)); return s.replace(a, b)
lib = rep(lib, 'return smoothstep(a,b,x);', 'float k=clamp((x-a)/(b-a),0.,1.); return k*k*(3.-2.*k);')
nou = lib                                        # wallpapers and charger have no U uniform
i = lib.index('vec2 P('); e = lib.index('\n', i); Pline = lib[i:e]
nou = nou.replace(Pline, '')
lib = lib.replace(Pline, 'vec2 P(vec2 uv){ float z=u.t<HIT?u.zoom:1.; return (vec2((uv.x*2.-1.)*u.asp,1.-uv.y*2.)-u.off)/z; }')
i = lib.index('vec3 sigil('); e = lib.index('\n', i); nou = nou.replace(lib[i:e], '')
lib = lib[:i]+'vec3 sigil(vec2 p,float t,float px){ float a=t+u.amb; return sigilG(p,a,t,collapse(t),a*.22,a*.16,px); }'+lib[e:]
F = {k: conv(v).replace('textureSize(a,0.)', 'textureSize(a,0)') for k, v in frags.items()}
F['bgF'] = re.sub(r'\bt\*\.', 'ta*.', rep(F['bgF'], 'float t=u.t;', 'float t=u.t,ta=u.t+u.amb;'))
F['sceneF'] = rep(F['sceneF'], 'float t=u.t;', 'float t=u.t,ta=u.t+u.amb;').replace('sin(t*2.', 'sin(ta*2.').replace('u.px', '(u.px/(u.t<HIT?u.zoom:1.))')
F['finalF'] = F['finalF'].replace('fract(t)', 'fract(t+u.amb)')
for k in ['wBg', 'wScene']: F[k] = rep(F[k], 'vec2 p=vec2((v_uv.x*2.-1.)*w.asp,1.-v_uv.y*2.);', 'vec2 p=vec2((v_uv.x*2.-1.)*w.asp,1.-v_uv.y*2.)/w.zoom-w.off;')
F['cF'] = rep(F['cF'], 'vec2 p=vec2(v_uv.x*2.-1.,1.-v_uv.y*2.)*1.06;', 'vec2 p=(vec2((v_uv.x*2.-1.)*u.asp,1.-v_uv.y*2.)-u.off)/u.zoom*1.06;')
F['cF'] = re.sub(r'\bout\b', 'outF', F['cF']).replace('t*.5+1.', '(t+u.amb*.3)*.5+1.').replace('t*.35,px', '(t+u.amb*.3)*.35,px').replace('RT(txt,', 'texture(txt,')
F['cF'] = rep(F['cF'], '2.45,2.95,t', '90.,91.,t')   # the page keeps it on screen
def program(u, l, body, name, samplers):
    s = ''.join('uniform sampler2D %s; ' % x for x in samplers)
    return prelude % u + s + 'in vec2 v_uv; out vec4 o_col;\n' + l + body + '\nvoid main(){ o_col=' + name + 'F(); }\n'
out = {
 'bg': program('U u', lib, F['bgF'], 'bgF', []), 'scene': program('U u', lib, F['sceneF'], 'sceneF', ['bg','txt','tb']),
 'bright': program('U u', '', F['brightF'].replace('ss(.25,1.1,l)', 'smoothstep(.25,1.1,l)'), 'brightF', ['a']),
 'final': program('U u', lib, F['finalF'], 'finalF', ['sc','b1','b2']),
 'wBg': program('W w', nou+conv(dlib), F['wBg'], 'wBg', []), 'wScene': program('W w', nou+conv(dlib), F['wScene'], 'wScene', ['bg']),
 'charge': program('C u', nou, F['cF'], 'cF', ['txt']) }
def particles(body, u, l, attrs, name):
    b = conv(body); return prelude % u + attrs + 'out vec4 v_col; out float v_kind;\n' + l + b
pv = part.replace('Pt q=b[i]; float4 r=q.rnd;', 'float4 r=a_rnd;').replace('q.aux.x', 'a_aux').replace('q.target', 'a_target').replace(' PV o; o.kind=kind;', ' v_kind=kind; float ta=u.t+u.amb;')
pv = pv.replace('o.pos=float4(p.x/u.asp,p.y,0,1);', 'if(since<0.) p=p*u.zoom+u.off; gl_Position=float4(p.x/u.asp,p.y,0,1);').replace('o.pos=', 'gl_Position=').replace('o.size=', 'gl_PointSize=').replace('o.col=', 'v_col=').replace(' return o;', '')
pv = pv.replace('(t*.55+e*2.8)', '(ta*.55+e*2.8)').replace('sin(t*2.+r.x*40.)', 'sin(ta*2.+r.x*40.)').replace('sin(t*9.', 'sin(ta*9.').replace('sin(t*.8', 'sin(ta*.8').replace('sin(t*(1.5', 'sin(ta*(1.5')
out['partV'] = particles(pv, 'U u', lib, 'in vec2 a_target; in float a_aux; in vec4 a_rnd;\n', 'partV').replace('void partV()', 'void main()')
wd = 'void main() '+wdot[wdot.index('{'):]; wd = wd.replace('Dot d=b[i]; PV o; o.kind=0;', 'v_kind=0.;').replace('d.p.x', '(a_p.x+w.off.x)*w.zoom').replace('d.p.y', '(a_p.y+w.off.y)*w.zoom').replace('d.size', 'a_s.x').replace('d.al', 'a_s.y').replace('d.col', 'a_col')
wd = wd.replace('o.pos=', 'gl_Position=').replace('o.size=', 'gl_PointSize=').replace('o.col=', 'v_col=').replace(' return o;', '')
out['dotV'] = particles(wd, 'W w', nou+conv('constant float3 EMBER=float3(1.,.26,.10);\n'), 'in vec2 a_p; in vec2 a_s; in vec4 a_col;\n', '')
cd = 'void main() '+cdot[cdot.index('{'):]; cd = cd.replace('PV o; o.kind=0;', 'v_kind=0.;').replace('i*', 'float(gl_VertexID)*').replace('/1.06;', '/1.06*u.zoom+u.off; p.x/=u.asp;')
cd = cd.replace('o.pos=', 'gl_Position=').replace('o.size=', 'gl_PointSize=u.zoom*').replace('o.col=', 'v_col=').replace(' return o;', '')
out['cdotV'] = particles(cd, 'C u', nou, '', '')
pf = F['partF'].replace('in.kind', 'v_kind').replace('in.col', 'v_col').replace('vec2 q=pc*2.-1.;', 'vec2 q=gl_PointCoord*2.-1.;')
out['partF'] = prelude % 'float unused' + 'in vec4 v_col; in float v_kind; out vec4 o_col;\n#define ss(a,b,x) (1.-smoothstep(b,a,x))\n' + pf + '\nvoid main(){ o_col=partFF(); }\n'
(root/'website/shaders.js').write_text('// Made by tools/port_shaders.py from the Mac apps\' Metal shaders. Do not edit by hand.\nexport default '+json.dumps(out, indent=0)+';\n')
print('ported', {k: len(v) for k, v in out.items()})
