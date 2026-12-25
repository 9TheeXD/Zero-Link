// Three screens made of dots. A slashed zero follows the pointer on the screen it is over and, at the
// same moment, on the others. Nothing is drawn while nothing moves.
const canvas = document.getElementById('stage'), hero = canvas.closest('.hero'), ctx = canvas.getContext('2d');
const still = matchMedia('(prefers-reduced-motion: reduce)');
const ink = (name) => getComputedStyle(document.documentElement).getPropertyValue(name);
const inks = ['--color-dot', '--color-accent', '--color-signal'].map(ink);
const TAU = Math.PI * 2, INTRO = 1.5, SHOW = 6;
const at = { x: 0.5, y: 0.5, vx: 0, vy: 0 }, goal = { x: 0.5, y: 0.5 };
let screens = [], dots = [], width = 0, height = 0, clock = 0, last = 0, frame = 0, touched = false;

const clamp = (v, low, high) => Math.min(high, Math.max(low, v));
const smooth = (v) => { v = clamp(v, 0, 1); return v * v * (3 - 2 * v); };
const out = (v) => 1 - (1 - clamp(v, 0, 1)) ** 4;

/** How far (x, y) is outside a box with round corners around 0. */
const box = (x, y, w, h, r) => {
  const a = Math.abs(x) - w + r, b = Math.abs(y) - h + r;
  return Math.hypot(Math.max(a, 0), Math.max(b, 0)) + Math.min(Math.max(a, b), 0) - r;
};

function layout() {
  const rect = canvas.getBoundingClientRect(), scale = Math.min(devicePixelRatio || 1, 2);
  if (!rect.width || (rect.width === width && rect.height === height)) return;
  width = rect.width; height = rect.height;
  canvas.width = Math.round(width * scale); canvas.height = Math.round(height * scale);
  ctx.setTransform(scale, 0, 0, scale, 0, 0);
  const gutter = width < 640 ? 16 : width < 960 ? 24 : 64, room = Math.min(width, 1440) - gutter * 2, left = (width - room) / 2;
  const ratios = width < 640 ? [1.35, 0.5] : [1.6, 1.33, 0.48], sum = ratios.reduce((a, b) => a + b);
  const least = width < 640 ? 16 : 40, tall = Math.min(height - 32, (room - least * (ratios.length - 1)) / sum);
  const gap = (room - tall * sum) / (ratios.length - 1), step = width < 640 ? 8 : clamp(tall / 30, 9, 13);
  let x = left;
  screens = ratios.map((ratio) => { const s = { x, y: (height - tall) / 2, w: tall * ratio, h: tall }; x += s.w + gap; return s; });
  dots = [];
  for (const [n, s] of screens.entries()) {
    const across = Math.round(s.w / step), down = Math.round(s.h / step);
    for (let i = 0; i < across; i++) for (let j = 0; j < down; j++) {
      const u = (i + 0.5) / across, v = (j + 0.5) / down;
      if (box((u - 0.5) * s.w, (v - 0.5) * s.h, s.w / 2, s.h / 2, step * 2.2) > 0) continue;
      // Every screen starts as dots of the first one.
      const from = screens[0];
      dots.push({ s, u, v, x: s.x + u * s.w, y: s.y + v * s.h, fx: from.x + u * from.w, fy: from.y + v * from.h,
        wait: n ? 0.15 * n + u * 0.35 + Math.random() * 0.12 : 0, arc: n ? (Math.random() - 0.5) * tall * 0.5 : 0, size: 0, ink: 0 });
    }
  }
  dots.step = step;
}

function draw(delta) {
  const step = dots.step, small = step * 0.15, big = step * 0.43, ease = 1 - Math.exp(-delta * 14);
  const paths = inks.map(() => new Path2D());
  let moving = false;
  ctx.clearRect(0, 0, width, height);
  for (const d of dots) {
    const unit = Math.min(d.s.w, d.s.h) * 0.36, cut = step * 0.75 / unit;
    const x = (d.u - at.x) * d.s.w / unit, y = (d.v - at.y) * d.s.h / unit;
    const ring = Math.abs(box(x, y, 0.56, 0.86, 0.56)) - 0.13;
    // The slash runs from the lower left to the upper right.
    const along = clamp((x * 0.5 - y * 0.86) / 0.99, -0.8, 0.8), slash = Math.hypot(x - along * 0.505, y + along * 0.869) - 0.12;
    const near = Math.min(slash < 0.16 ? slash : Math.min(slash, ring), ring < 0 && slash < 0.16 ? slash : ring);
    const want = small + (big - small) * smooth(0.5 - near / cut);
    if (want > small * 1.6) d.ink = slash <= ring || slash < 0.02 ? 2 : 1;
    d.size = delta ? d.size + (want - d.size) * ease : want;
    if (Math.abs(want - d.size) > 0.03) moving = true;
    const go = still.matches ? 1 : out((clock - d.wait) / (INTRO - 0.5)), reach = Math.exp(-(x * x + y * y) / 1.6) * step;
    const px = d.fx + (d.x - d.fx) * go + clamp(at.vx * 0.9, -1.4, 1.4) * reach;
    const py = d.fy + (d.y - d.fy) * go + d.arc * Math.sin(go * Math.PI) + clamp(at.vy * 0.9, -1.4, 1.4) * reach;
    const path = paths[d.size > small * 1.5 ? d.ink : 0];
    path.moveTo(px + d.size, py); path.arc(px, py, d.size, 0, TAU);
  }
  paths.forEach((path, i) => { ctx.fillStyle = inks[i]; ctx.fill(path); });
  return moving;
}

function tick(now) {
  const delta = Math.min((now - last) / 1000, 0.04); last = now; clock += delta;
  if (!touched && clock > INTRO * 0.6) {
    // Moves by itself once, so that the idea shows without a hand, then rests.
    const t = clamp((clock - INTRO * 0.6) / SHOW, 0, 1), hush = Math.sin(t * Math.PI);
    goal.x = 0.5 + Math.sin(t * TAU * 1.5) * 0.3 * hush; goal.y = 0.5 + Math.sin(t * TAU * 2) * 0.16 * hush;
  }
  for (const [p, v] of [['x', 'vx'], ['y', 'vy']]) { // A spring that never overshoots.
    at[v] += ((goal[p] - at[p]) * 110 - at[v] * 21) * delta; at[p] += at[v] * delta;
  }
  const busy = draw(delta) || clock < INTRO + 0.6 || (!touched && clock < INTRO * 0.6 + SHOW) || Math.hypot(at.vx, at.vy) > 0.002;
  frame = busy && seen ? requestAnimationFrame(tick) : 0;
}
function wake() { if (!frame && seen && !still.matches) { last = performance.now(); frame = requestAnimationFrame(tick); } }

let seen = true;
new IntersectionObserver(([e]) => { seen = e.isIntersecting; wake(); }).observe(canvas);
new ResizeObserver(() => { layout(); if (!frame) draw(0); }).observe(canvas);
still.addEventListener('change', () => { Object.assign(at, { x: 0.5, y: 0.5, vx: 0, vy: 0 }); draw(0); wake(); });
const point = (e) => {
  const r = canvas.getBoundingClientRect(), x = e.clientX - r.left, y = e.clientY - r.top;
  const s = screens.find((s) => x >= s.x && x <= s.x + s.w && y >= s.y && y <= s.y + s.h);
  goal.x = clamp(s ? (x - s.x) / s.w : x / width, 0.1, 0.9); goal.y = clamp(s ? (y - s.y) / s.h : y / height, 0.1, 0.9);
  touched = true; wake();
};
hero.addEventListener('pointermove', point, { passive: true });
hero.addEventListener('pointerdown', point, { passive: true });
hero.addEventListener('pointerleave', () => { goal.x = goal.y = 0.5; wake(); });

const terminal = document.getElementById('terminal'), look = terminal.querySelector('.look');
terminal.querySelector('.looks').addEventListener('click', async ({ target }) => {
  if (!target.value || terminal.dataset.look === target.value) return;
  terminal.dataset.look = target.value;
  for (const b of terminal.querySelectorAll('.looks button')) b.setAttribute('aria-pressed', b === target);
  const next = look.querySelector('img').cloneNode();
  next.loading = 'eager'; next.src = look.querySelector('img').src.replace(/term-.*/, `term-${target.value}.webp`);
  await next.decode().catch(() => {});
  if (terminal.dataset.look !== target.value) return;
  look.append(next);
  setTimeout(() => { while (look.firstElementChild !== next && next.isConnected) look.firstElementChild.remove(); }, 650);
});

const version = document.getElementById('version'), say = (e, says) => { e.textContent = says[document.documentElement.lang] ?? says.en; };

// A link to one of the systems opens its steps.
function show() {
  const row = document.getElementById(location.hash.slice(1));
  for (let r = row?.closest('details'); r; r = r.parentElement.closest('details')) r.open = true;
  (row?.closest('.systems > details') ?? row)?.scrollIntoView(); // What is inside has no place until it slid out.
}
addEventListener('hashchange', show);
if (location.hash) show();

const agent = navigator.userAgent, get = document.getElementById('get');
const mine = /Android/.test(agent) ? 'Android' : /Windows/.test(agent) ? 'Windows' : /iPhone|iPad/.test(agent) ? 'iOS' : null;
if (mine) {
  get.href = `#${mine.toLowerCase()}`; say(get, { en: `Get it for ${mine}`, th: `ลงใน ${mine}` });
  get.addEventListener('click', () => { if (location.hash === get.hash) show(); });
}

for (const code of document.querySelectorAll('.download pre code')) {
  const copy = document.createElement('button'), rest = { en: 'Copy', th: 'คัดลอก' };
  copy.type = 'button'; say(copy, rest);
  copy.addEventListener('click', async () => {
    try { await navigator.clipboard.writeText(code.textContent); } catch { getSelection().selectAllChildren(code); return; }
    say(copy, { en: 'Copied', th: 'คัดลอกแล้ว' }); setTimeout(say, 2000, copy, rest);
  });
  code.after(copy);
}

// The files of the newest release. Without one, the links go to GitHub's list.
fetch('https://api.github.com/repos/9TheeXD/Zero-Link/releases?per_page=1').then(async (reply) => {
  if (!reply.ok) return;
  const [release] = await reply.json(); // `latest` leaves betas out
  if (!release) { say(version, { en: 'The first release is on its way. Until then these links open GitHub.', th: 'รุ่นแรกกำลังเตรียม ตอนนี้ลิงก์จะพาไป GitHub ก่อน' }); return; }
  say(version, { en: `Free, in beta, ${release.tag_name}.\nChoose your system to see how.`, th: `ฟรี รุ่นทดลอง (Beta) ${release.tag_name}\nกดที่ระบบของคุณเพื่อดูวิธีลง` });
  const named = (end) => release.assets.find((f) => f.name.endsWith(end));
  for (const a of document.querySelectorAll('[data-end]')) a.href = named(a.dataset.end)?.browser_download_url ?? a.href;
  for (const code of document.querySelectorAll('[data-file]')) {
    const file = named(code.dataset.file);
    if (file) code.textContent = code.textContent.replace(/ZeroLink-.*/, file.name);
  }
}).catch(() => {});
