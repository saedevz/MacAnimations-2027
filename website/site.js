import { Engine } from './engine.js';
const $ = id => document.getElementById(id), root = document.documentElement, calm = matchMedia('(prefers-reduced-motion: reduce)');
const cl = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), mix = (a, b, k) => a + (b - a) * k, ease = k => k * k * (3 - 2 * k), seg = (p, a, b) => cl((p - a) / (b - a));
const NAMES = ['Moon Circle', 'Crimson Eclipse', 'Aurora Peaks', 'Midnight Ocean', 'Spiral Galaxy', 'Golden Dunes'];

let E; try { E = new Engine($('sky')); } catch (e) { console.warn(e); document.body.classList.add('nogl'); $('playTop').hidden = true; }

// ---- install box works without the animation ----
const cmd = $('cmd'), base = cmd.textContent;
$('parts').addEventListener('change', e => { cmd.textContent = base + (e.target.value ? ' -s -- ' + e.target.value : ''); $('copied').textContent = ''; });
$('copy').onclick = async () => { try { await navigator.clipboard.writeText(cmd.textContent); $('copied').textContent = 'Copied. Paste it into Terminal and press Return.'; } catch { getSelection().selectAllChildren(cmd); $('copied').textContent = 'Press Command and C to copy the selected text.'; } };

const sounds = {}; function sound(n, vol = .6) { const a = sounds[n] || (sounds[n] = new Audio(`media/${n}.m4a`)); a.volume = vol; a.currentTime = 0; a.play().catch(() => {}); return a; }

// ---- greeting ----
let who = ''; const owner = () => who ? `${who}\u2019s Mac` : 'Your Mac'; let retype = -9, words = '';
function say(mode) { const l = mode === 'night' ? ['Goodnight,', who || 'Your Name'] : ['Welcome to', owner()]; if (mode === 'night' && !who) l.splice(0, 2, 'Goodnight,', 'world'); const k = l.join('|'); if (k !== words) { words = k; E.setText(...l); } }
$('name').addEventListener('input', e => { who = e.target.value.trim(); retype = now; });

// ---- wallpapers ----
NAMES.forEach((n, i) => { const b = document.createElement('button'); b.type = 'button'; b.textContent = n; b.setAttribute('role', 'radio'); b.setAttribute('aria-checked', i === 0); b.tabIndex = i ? -1 : 0; b.onclick = () => pick(i); $('scenes').append(b); });
const tabs = [...$('scenes').children]; function pick(i, focus) { if (E) E.wall.target = i; tabs.forEach((b, j) => { b.setAttribute('aria-checked', i === j); b.tabIndex = i === j ? 0 : -1; }); if (focus) tabs[i].focus(); }
$('scenes').addEventListener('keydown', e => { const d = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key]; if (d) { e.preventDefault(); pick((tabs.indexOf(document.activeElement) + d + 6) % 6, true); } });

// ---- charger ----
let plugged = null, level = 73, shownLevel = 0;
$('level').oninput = e => { level = +e.target.value; $('levelOut').textContent = level + '%'; };
$('plug').onclick = () => { plugged = plugged === null ? now : null; $('plug').textContent = plugged === null ? 'Plug in' : 'Unplug'; $('plug').setAttribute('aria-pressed', plugged !== null); if (plugged !== null) sound('charge'); };

// ---- cursor ----
let cursor = null; addEventListener('pointermove', e => { cursor = [(e.clientX / innerWidth * 2 - 1) * innerWidth / innerHeight, 1 - e.clientY / innerHeight * 2]; }); document.addEventListener('pointerleave', () => cursor = null);
addEventListener('pointerup', e => { if (e.pointerType === 'touch') cursor = null; });

// ---- full playback ----
let show = null, track = null;
function play() { if (!E) return; say('boot'); show = now; track = sound('boot'); document.body.classList.add('playing'); $('show').hidden = false; $('stop').focus({ preventScroll: true }); }
function stop() { if (show === null) return; show = null; track && track.pause(); document.body.classList.remove('playing'); $('show').hidden = true; back && back.focus({ preventScroll: true }); }
let back; $('who').onsubmit = e => { e.preventDefault(); back = e.submitter || $('name'); play(); }; $('playTop').onclick = e => { back = e.target; play(); }; $('stop').onclick = stop; addEventListener('keydown', e => { if (show !== null && e.key === 'Escape') stop(); });

// ---- the one timeline ----
let now = 0, last = 0, born = null, slow = 0, seen = 0, amb = 0, smooth = null;
const sec = Object.fromEntries(['top', 'boot', 'wallpapers', 'charger', 'goodnight', 'install'].map(i => [i, $(i)]));
const HOLD = 3.62, TEXT = 7.55;
function frame(ms) {
  requestAnimationFrame(frame); now = ms / 1000; const dt = Math.min(now - last, .1); last = now; if (born === null) born = now; const vh = innerHeight;
  if (sec.install.getBoundingClientRect().top <= 0 && show === null) return; // covered by the install section: rest
  if (!calm.matches || show !== null) amb += dt; seen++; if (seen > 30) { slow = slow * .97 + (dt > .028 ? .03 : 0); if (slow > .55 && E.quality > .5) { E.resize(E.quality * .8); slow = 0; seen = 0; } }
  if (show !== null) { const t = now - show; E.boot(Math.min(t, 10.2), 0, [0, 0], zoomFor()); E.dim(ease(seg(t, 9.2, 10.2))); if (t > 10.3) stop(); return; }
  const y = smooth = smooth === null || calm.matches || Math.abs(scrollY - smooth) > vh * 2.5 ? scrollY : smooth + (scrollY - smooth) * (1 - Math.exp(-dt * 11));
  const at = s => { const r = sec[s]; return (y - r.offsetTop) / (r.offsetHeight - vh); }, edge = s => (y + vh / 2 - sec[s].offsetTop) / vh; // edge: screens past the section's start, measured mid-screen
  const wide = E.asp > 1.05, side = wide ? [E.asp * .53, 0] : [0, .42], z = wide ? Math.min(.88, E.asp * .49) : Math.min(.55, E.asp * .92);
  let cover = 1; for (const s of ['wallpapers', 'charger', 'goodnight']) cover = Math.min(cover, Math.abs(edge(s)) / .42); cover = ease(cl(cover));
  if (edge('wallpapers') < 0) {
    say('boot'); const p = cl(at('boot')), k = ease(seg(p, 0, .24)), intro = calm.matches ? 9 : now - born;
    let t = mix(Math.min(intro * 1.05, HOLD), HOLD, ease(seg(p, 0, .06))); if (p > 0) t = p < .34 ? mix(t, 4.549, Math.pow(seg(p, .03, .34), 1.4)) : 4.551 + (TEXT - 4.551) * Math.pow(seg(p, .34, .8), .9);
    if (p > .78 && now - retype < 2.3) t = Math.min(t, 5.35 + (now - retype) * 1.0); else if (p > .8 && !calm.matches) t = TEXT + .55 * (.5 - .5 * Math.cos((now % 9) / 9 * Math.PI * 2)); // the shine keeps passing
    E.boot(t, amb, [mix(side[0], 0, k), mix(side[1], 0, k)], mix(z, zoomFor(), k)); $('who').classList.toggle('on', p > .74); $('hint').style.opacity = 1 - seg(y / vh, .02, .2);
  } else if (edge('charger') < 0) E.wallpaper(calm.matches ? 0.0001 : dt, calm.matches ? null : cursor, wide ? [E.asp * .33, 0] : [0, 0]);
  else if (edge('goodnight') < 0) {
    const t = plugged === null ? 2.3 : calm.matches ? 2.3 : Math.min(now - plugged, 2.3), live = plugged !== null; shownLevel += ((live ? level : 0) - shownLevel) * (live ? 1 : Math.min(1, dt * 9));
    const n = live ? Math.round(ease(seg(t, .35, 1.45)) * level) : level; E.charge(live ? Math.max(t, .3) : 2.3, shownLevel / 100, n, amb, wide ? [E.asp * .5, 0] : [0, .42], wide ? Math.min(.84, E.asp * .47) : Math.min(.5, E.asp * .9));
  } else {
    say('night'); const p = cl(at('goodnight')), t = p < .3 ? mix(7.0, TEXT, ease(p / .3)) : p < .62 ? TEXT - (TEXT - 4.551) * Math.pow(seg(p, .3, .62), 1.6) : 4.549 * (1 - seg(p, .62, .97)); E.boot(t, amb, [0, 0], zoomFor()); $('nightCopy').style.opacity = 1 - seg(p, .3, .42);
  }
  E.dim(1 - cover);
}
const zoomFor = () => Math.min(1, E.asp / 1.0);
if (E) {
  let q; addEventListener('resize', () => { clearTimeout(q); q = setTimeout(() => { const h = innerHeight; if (innerWidth !== lastW || Math.abs(h - lastH) > 130) { lastW = innerWidth; lastH = h; E.resize(); } }, 140); }); let lastW = innerWidth, lastH = innerHeight;
  $('sky').addEventListener('webglcontextlost', e => { e.preventDefault(); location.reload(); });
  document.fonts.ready.then(() => { words = ''; requestAnimationFrame(frame); });
}
window.__engine = E;
