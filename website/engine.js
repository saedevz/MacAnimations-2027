import S from './shaders.js';
// Draws the same animation the Mac apps do. Everything in the boot scene is a pure function of time, so scrolling can run it.
const TAU = Math.PI * 2, HIT = 4.55;
const FSQ = `#version 300 es
out vec2 v_uv; void main(){ vec2 q=vec2((gl_VertexID<<1)&2,gl_VertexID&2); gl_Position=vec4(q*2.-1.,0,1); v_uv=vec2(q.x,1.-q.y); }`;
const HEAD = `#version 300 es
precision highp float; in vec2 v_uv; out vec4 o; uniform sampler2D a; uniform vec2 d; uniform float g;
`;
const BLUR = HEAD + `void main(){ vec2 q=vec2(v_uv.x,1.-v_uv.y); vec4 c=vec4(0); float n=0.; for(int i=-12;i<=12;i++){ float x=float(i)/12.*2.6; float w=exp(-.5*x*x); c+=texture(a,q+d*x)*w; n+=w; } o=c/n; }`;
const COPY = HEAD + `void main(){ o=vec4(texture(a,v_uv).rrr,1); }`;
const FADE = HEAD + `void main(){ o=vec4(0,0,0,g); }`;

export class Engine {
  constructor(canvas) {
    const gl = this.gl = canvas.getContext('webgl2', { alpha: false, antialias: false, powerPreference: 'high-performance' });
    if (!gl) throw new Error('WebGL 2 is not available');
    this.canvas = canvas; this.hdr = gl.getExtension('EXT_color_buffer_float') || gl.getExtension('EXT_color_buffer_half_float'); gl.getExtension('OES_texture_float_linear');
    this.p = {}; const mk = (n, v, f, at) => this.p[n] = this.program(n, v, f, at);
    mk('bg', FSQ, S.bg); mk('scene', FSQ, S.scene); mk('bright', FSQ, S.bright); mk('final', FSQ, S.final); mk('blur', FSQ, BLUR); mk('copy', FSQ, COPY); mk('fade', FSQ, FADE);
    mk('part', S.partV, S.partF, ['a_target', 'a_aux', 'a_rnd']); this.lazy = { wBg: [FSQ, S.wBg], wScene: [FSQ, S.wScene], dot: [S.dotV, S.partF, ['a_p', 'a_s', 'a_col']], charge: [FSQ, S.charge], cdot: [S.cdotV, S.partF] };
    this.empty = gl.createVertexArray(); this.text = document.createElement('canvas'); this.num = document.createElement('canvas'); this.num.width = this.num.height = 320; this.shown = '';
    this.tText = this.texture(); this.tNum = this.texture(); this.lines = ['Welcome to', 'Your Mac']; this.wall = { clock: 0, par: [0, 0], cur: [0, 0], on: 0, fade: 1, scene: 0, target: 0 };
    this.makeParticles(); this.makeMotes(); this.resize();
  }
  program(name, vs, fs, at = []) {
    const gl = this.gl, p = gl.createProgram();
    for (const [t, s] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) { const h = gl.createShader(t); gl.shaderSource(h, s); gl.compileShader(h);
      if (!gl.getShaderParameter(h, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(name + ': ' + gl.getShaderInfoLog(h)); gl.attachShader(p, h); }
    at.forEach((a, i) => gl.bindAttribLocation(p, i, a)); gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(name + ': ' + gl.getProgramInfoLog(p));
    const loc = {}; return { p, u: n => n in loc ? loc[n] : (loc[n] = gl.getUniformLocation(p, n)) };
  }
  get(n) { return this.p[n] || (this.p[n] = this.program(n, ...this.lazy[n])); }
  texture() { const gl = this.gl, t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t); for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.LINEAR); for (const k of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, k, gl.CLAMP_TO_EDGE); return t; }
  target(w, h, hdr = true) { const gl = this.gl, t = this.texture(); w = Math.max(1, w | 0); h = Math.max(1, h | 0);
    if (hdr && this.hdr) gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, w, h, 0, gl.RGBA, gl.HALF_FLOAT, null); else gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
    const f = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0); return { t, f, w, h }; }
  resize(quality = this.quality || 1) {
    const cw = this.canvas.clientWidth || innerWidth, ch = this.canvas.clientHeight || innerHeight, dpr = Math.min(devicePixelRatio || 1, 2);
    const k = Math.min(1, Math.sqrt(1.75e6 / (cw * ch * dpr * dpr))) * dpr * quality, w = Math.round(cw * k), h = Math.round(ch * k); this.quality = quality;
    if (w === this.w && h === this.h) return; this.w = this.canvas.width = w; this.h = this.canvas.height = h; this.asp = w / h; const gl = this.gl;
    for (const r of Object.values(this.rt || {})) { gl.deleteFramebuffer(r.f); gl.deleteTexture(r.t); }
    const T = this.target.bind(this); this.rt = { bg: T(w / 3, h / 3), wbg: T(w / 5, h / 5), sc: T(w, h), b0: T(w / 4, h / 4), x: T(w / 4, h / 4), b1: T(w / 4, h / 4), y: T(w / 8, h / 8), b2: T(w / 8, h / 8), txt: T(w, h, false), z: T(w, h, false), tb: T(w, h, false) };
    this.setText(...this.lines);
  }
  setText(a, b) {
    this.lines = [a, b]; const c = this.text, w = c.width = this.w, h = c.height = this.h, x = c.getContext('2d', { willReadFrequently: true }), gl = this.gl;
    x.fillStyle = '#000'; x.fillRect(0, 0, w, h); x.fillStyle = '#fff'; x.textAlign = 'center'; x.textBaseline = 'middle';
    const narrow = this.asp < 1, put = (s, wt, frac, maxH, cy, ls) => { const font = z => `${wt} ${z}px -apple-system, "SF Pro Display", BlinkMacSystemFont, "Mona Sans", system-ui, sans-serif`; x.font = font(100); if ('letterSpacing' in x) x.letterSpacing = 100 * ls + 'px';
      const z = Math.min(w * frac / Math.max(x.measureText(s).width, 1) * 100, h * maxH); x.font = font(z); if ('letterSpacing' in x) x.letterSpacing = z * ls + 'px'; x.fillText(s, w / 2, h * (1 - cy)); };
    put(a, 500, narrow ? .5 : .3, .062, .555, .02); put(b, 700, narrow ? .88 : .74, .16, .435, -.015);
    gl.bindTexture(gl.TEXTURE_2D, this.tText); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, c);
    this.pass(this.rt.txt, 'copy', [['a', this.tText]]); this.blur(this.rt.txt, this.rt.z, this.rt.tb, h * .003);
    const px = x.getImageData(0, 0, w, h).data, lit = []; const st = w * h > 9e5 ? 3 : 2; for (let i = 0; i < w * h; i += st) if (px[i * 4] > 140) lit.push(i);
    const d = this.pdata; let r = 7; const rnd = () => (r = (r * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < this.count; i++) { const k = lit.length ? lit[Math.floor(rnd() * lit.length)] : -1; d[i * 7] = k < 0 ? 0 : ((k % w) / w * 2 - 1) * this.asp; d[i * 7 + 1] = k < 0 ? -.1 : 1 - Math.floor(k / w) / h * 2; }
    gl.bindBuffer(gl.ARRAY_BUFFER, this.pbuf); gl.bufferData(gl.ARRAY_BUFFER, d, gl.DYNAMIC_DRAW);
  }
  makeParticles() {
    const gl = this.gl, small = Math.min(innerWidth, innerHeight) < 600, forged = small ? 7000 : 15000, embers = small ? 1300 : 2600; this.count = forged + embers + 34; const d = this.pdata = new Float32Array(this.count * 7);
    for (let i = 0; i < this.count; i++) { d[i * 7 + 2] = i < forged ? 0 : i < forged + embers ? 1 : 2; for (let j = 3; j < 7; j++) d[i * 7 + j] = Math.random(); }
    this.pbuf = gl.createBuffer(); this.pvao = gl.createVertexArray(); gl.bindVertexArray(this.pvao); gl.bindBuffer(gl.ARRAY_BUFFER, this.pbuf);
    [[0, 2, 0], [1, 1, 8], [2, 4, 12]].forEach(([l, n, o]) => { gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, n, gl.FLOAT, false, 28, o); });
  }
  makeMotes() {
    const gl = this.gl, R = Math.random; this.motes = Array.from({ length: 900 }, () => { const r = .33 + 1.55 * Math.pow(R(), .8), s = R(); return { r, th: R() * TAU, w: (.02 + .03 * R()) / (.3 + r), ph: R() * TAU, s: .0035 + .007 * s * s, al: .15 + .6 * R() * R(), gold: R() > .68, x: 0, y: 0, vx: 0, vy: 0 }; });
    this.mdata = new Float32Array(this.motes.length * 8); this.mbuf = gl.createBuffer(); this.mvao = gl.createVertexArray(); gl.bindVertexArray(this.mvao); gl.bindBuffer(gl.ARRAY_BUFFER, this.mbuf); gl.bufferData(gl.ARRAY_BUFFER, this.mdata, gl.DYNAMIC_DRAW);
    [[0, 2, 0], [1, 2, 8], [2, 4, 16]].forEach(([l, n, o]) => { gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, n, gl.FLOAT, false, 32, o); });
  }
  use(name, tex = [], set) { const gl = this.gl, p = this.get(name); gl.useProgram(p.p); tex.forEach(([n, t], i) => { gl.activeTexture(gl.TEXTURE0 + i); gl.bindTexture(gl.TEXTURE_2D, t); gl.uniform1i(p.u(n), i); }); gl.activeTexture(gl.TEXTURE0); set && set(p); return p; }
  into(t) { const gl = this.gl; gl.bindFramebuffer(gl.FRAMEBUFFER, t ? t.f : null); gl.viewport(0, 0, t ? t.w : this.w, t ? t.h : this.h); }
  pass(t, name, tex, set) { const gl = this.gl; this.into(t); this.use(name, tex, set); gl.bindVertexArray(this.empty); gl.drawArrays(gl.TRIANGLES, 0, 3); }
  blur(src, tmp, dst, sigma) { const gl = this.gl; this.pass(tmp, 'blur', [['a', src.t]], p => gl.uniform2f(p.u('d'), sigma / src.w, 0)); this.pass(dst, 'blur', [['a', tmp.t]], p => gl.uniform2f(p.u('d'), 0, sigma / src.h)); }
  points(vao, n) { const gl = this.gl; gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE); gl.bindVertexArray(vao); gl.drawArrays(gl.POINTS, 0, n); gl.disable(gl.BLEND); }
  finish(U, large) { const r = this.rt, h = r.b0.h; this.pass(r.b0, 'bright', [['a', r.sc.t]]); this.blur(r.b0, r.x, r.b1, h * .007); this.blur(r.b1, r.y, r.b2, h * large); /* from the soft copy, so wide gaps between samples never show */ this.pass(null, 'final', [['sc', r.sc.t], ['b1', r.b1.t], ['b2', r.b2.t]], U); }
  /** t: animation time. amb: time that keeps the magic circle turning while t stands still. */
  boot(t, amb, off = [0, 0], zoom = 1) {
    const gl = this.gl, r = this.rt, U = p => { for (const [k, v] of [['t', t], ['asp', this.asp], ['px', 2 / this.h], ['amb', amb], ['zoom', zoom]]) gl.uniform1f(p.u('u.' + k), v); gl.uniform2f(p.u('u.res'), this.w, this.h); gl.uniform2f(p.u('u.off'), t < HIT ? off[0] : 0, t < HIT ? off[1] : 0); };
    this.pass(r.bg, 'bg', [], U); this.pass(r.sc, 'scene', [['bg', r.bg.t], ['txt', r.txt.t], ['tb', r.tb.t]], U); this.use('part', [], U); this.points(this.pvao, this.count); this.finish(U, .045);
  }
  /** One of the six wallpapers. cursor: [x, y] in scene units, or null. */
  wallpaper(dt, cursor, off = [0, 0]) {
    const s = this.wall, gl = this.gl, f = Math.min(dt, .05); s.clock += f; const tw = s.clock % (TAU * 20), z = Math.min(1, this.asp / .86);
    if (s.scene !== s.target) { s.fade -= f * 4; if (s.fade <= 0) { s.scene = s.target; s.fade = 0; } } else s.fade = Math.min(1, s.fade + f * 2.5);
    if (cursor) cursor = [cursor[0] / z - off[0], cursor[1] / z - off[1]]; const ox = s.cur[0], oy = s.cur[1], a = Math.min(1, f * 12);
    if (cursor) { if (s.on < .01) s.cur = [...cursor]; else { s.cur[0] += (cursor[0] - ox) * a; s.cur[1] += (cursor[1] - oy) * a; } }
    s.on += ((cursor ? 1 : 0) - s.on) * Math.min(1, f * 4); for (const i of [0, 1]) s.par[i] += ((cursor ? s.cur[i] : 0) - s.par[i]) * Math.min(1, f * 1.5);
    const cx = cursor ? (s.cur[0] - ox) / Math.max(f, .001) : 0, cy = cursor ? (s.cur[1] - oy) / Math.max(f, .001) : 0, sp = Math.min(Math.hypot(cx, cy), 4), d = this.mdata;
    this.motes.forEach((m, i) => { m.th = (m.th + m.w * f) % TAU; const br = m.r + .02 * Math.sin(tw * .4 + m.ph), hx = Math.cos(m.th) * br + s.par[0] * .045 * m.r, hy = Math.sin(m.th) * br + s.par[1] * .045 * m.r, dx = hx + m.x - s.cur[0], dy = hy + m.y - s.cur[1], l = Math.max(Math.hypot(dx, dy), .001);
      if (s.on > .01 && l < .34) { const k = (1 - l / .34) * s.on, nx = dx / l, ny = dy / l, g = f * 2; m.vx += (nx * k * (1.6 + sp * 2) - ny * k * 1.3 + cx * k * .35) * g; m.vy += (ny * k * (1.6 + sp * 2) + nx * k * 1.3 + cy * k * .35) * g; }
      m.vx -= (m.x * 5 + m.vx * 2.2) * f; m.vy -= (m.y * 5 + m.vy * 2.2) * f; m.x += m.vx * f; m.y += m.vy * f;
      const q = Math.min(Math.hypot(m.vx, m.vy) * 1.4, 1.2), tk = .65 + .35 * Math.sin(tw * (.5 + .05 * (i % 30)) + m.ph), o = i * 8; d[o] = hx + m.x; d[o + 1] = hy + m.y; d[o + 2] = m.s * (1 + q * .5); d[o + 3] = m.al * tk * (1 + q * 1.5); d[o + 4] = m.gold ? 1 : .16; d[o + 5] = m.gold ? .7 : 1; d[o + 6] = m.gold ? .3 : .58; d[o + 7] = 1; });
    gl.bindBuffer(gl.ARRAY_BUFFER, this.mbuf); gl.bufferSubData(gl.ARRAY_BUFFER, 0, d);
    const r = this.rt, U = p => { for (const [k, v] of [['asp', this.asp], ['px', 2 / this.h / z], ['tw', tw], ['drift', s.clock * .022], ['curOn', s.on], ['scene', s.scene], ['fade', s.fade * s.fade * (3 - 2 * s.fade)], ['zoom', z]]) gl.uniform1f(p.u('w.' + k), v); gl.uniform2f(p.u('w.res'), this.w, this.h); gl.uniform2f(p.u('w.par'), ...s.par); gl.uniform2f(p.u('w.off'), ...off); gl.uniform2f(p.u('w.cur'), ...s.cur); };
    this.pass(r.wbg, 'wBg', [], U); this.pass(r.sc, 'wScene', [['bg', r.wbg.t]], U); this.use('dot', [], U); this.points(this.mvao, this.motes.length);
    this.finish(p => { for (const [k, v] of [['t', 3], ['asp', this.asp], ['px', 2 / this.h], ['amb', 0], ['zoom', 1]]) gl.uniform1f(p.u('u.' + k), v); }, .04);
  }
  charge(t, level, number, amb, off, zoom) {
    const gl = this.gl, s = String(number); if (s !== this.shown) { this.shown = s; const x = this.num.getContext('2d'), F = '-apple-system, "SF Pro Display", BlinkMacSystemFont, "Mona Sans", system-ui, sans-serif'; x.fillStyle = '#000'; x.fillRect(0, 0, 320, 320); x.fillStyle = '#fff'; x.textBaseline = 'alphabetic';
      x.font = '700 124px ' + F; const a = x.measureText(s).width; x.font = '600 58px ' + F; const b = x.measureText('%').width, l = 160 - (a + b) / 2; x.font = '700 124px ' + F; x.fillText(s, l, 232); x.font = '600 58px ' + F; x.fillStyle = '#bfbfbf'; x.fillText('%', l + a, 232);
      x.fillStyle = '#fff'; x.beginPath(); [[6, -38], [-16, 4], [-2, 4], [-6, 38], [16, -6], [2, -6]].forEach(([p, q], i) => x[i ? 'lineTo' : 'moveTo'](160 + p, 68 + q)); x.fill();
      gl.bindTexture(gl.TEXTURE_2D, this.tNum); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, this.num); }
    const U = p => { for (const [k, v] of [['t', t], ['level', level], ['px', 2 / this.h / zoom], ['amb', amb], ['asp', this.asp], ['zoom', zoom]]) gl.uniform1f(p.u('u.' + k), v); gl.uniform2f(p.u('u.off'), ...off); };
    this.pass(null, 'charge', [['txt', this.tNum]], U); this.use('cdot', [], U); this.points(this.empty, 260);
  }
  dim(a) { if (a <= .003) return; const gl = this.gl; gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA); this.pass(null, 'fade', [], p => gl.uniform1f(p.u('g'), Math.min(a, 1))); gl.disable(gl.BLEND); }
}
