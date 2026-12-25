// Loaded in <head> without defer, so that the chosen look is there before the first picture.
const root = document.documentElement;
const wear = (look) => { if (look === 'light' || look === 'dark') root.dataset.look = look; else delete root.dataset.look; };
const kept = { get look() { try { return localStorage.getItem('look') ?? 'system'; } catch { return 'system'; } }, set look(look) { try { localStorage.setItem('look', look); } catch { /* Only for this page then. */ } } };
wear(kept.look);

addEventListener('DOMContentLoaded', () => {
  const { guide, say: texts } = document.body.dataset, say = JSON.parse(texts);

  const looks = document.querySelectorAll('.looks button');
  const press = (look) => looks.forEach((b) => b.setAttribute('aria-pressed', b.value === look));
  looks.forEach((b) => b.addEventListener('click', () => { kept.look = b.value; wear(b.value); press(b.value); }));
  press(kept.look);

  // The list keeps the page that is open in sight.
  const list = document.querySelector('.list'), open = list.querySelector('[aria-current]');
  if (open.offsetTop > list.clientHeight * 0.7) list.scrollTop = open.offsetTop - list.clientHeight / 2;

  for (const code of document.querySelectorAll('pre code')) {
    const copy = document.createElement('button');
    copy.type = 'button'; copy.textContent = say.copy;
    copy.addEventListener('click', async () => {
      try { await navigator.clipboard.writeText(code.textContent.trimEnd()); } catch { getSelection().selectAllChildren(code); return; }
      copy.textContent = say.copied; setTimeout(() => { copy.textContent = say.copy; }, 2000);
    });
    code.after(copy);
  }

  // Marks the part that is being read.
  const parts = new Map([...document.querySelectorAll('aside a')].map((a) => [document.getElementById(decodeURIComponent(a.hash.slice(1))), a]));
  const mark = () => {
    const end = innerHeight + scrollY >= root.scrollHeight - 4, heads = [...parts.keys()];
    const now = end ? heads.at(-1) : heads.findLast((h) => h.getBoundingClientRect().top < 140) ?? heads[0];
    for (const [head, a] of parts) a.toggleAttribute('data-now', head === now);
  };
  if (parts.size) { addEventListener('scroll', mark, { passive: true }); mark(); }

  const dialog = document.querySelector('dialog'), input = dialog.querySelector('input'), found = dialog.querySelector('ul');
  let all, at = 0;
  const find = async () => {
    dialog.showModal(); input.select();
    try { all ??= await (await fetch(`${guide}search.json`)).json(); } catch { return; }
    look();
  };
  /** Text around the first of [words], with all of them marked. Built from text nodes, never from HTML. */
  const marked = (tag, text, words) => {
    const e = document.createElement(tag), wanted = words.map((w) => w.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
    e.append(...text.split(new RegExp(`(${wanted.join('|')})`, 'i')).map((t, i) => { if (i % 2 === 0) return t; const m = document.createElement('mark'); m.textContent = t; return m; }));
    return e;
  };
  const look = () => {
    const words = input.value.toLowerCase().split(/\s+/).filter(Boolean);
    at = 0; found.replaceChildren();
    if (!words.length || !all) return;
    const rows = all.map((row) => {
      const [, title, head, text] = row.map((t) => t.toLowerCase());
      let score = 0;
      for (const w of words) {
        const s = (title.includes(w) ? (head ? 4 : 12) : 0) + (head.includes(w) ? 9 : 0) + (text.includes(w) ? 1 : 0);
        if (!s) return [0];
        score += s;
      }
      return [score, row];
    }).filter(([s]) => s).sort((a, b) => b[0] - a[0]).slice(0, 12);
    for (const [, [path, title, head, text]] of rows) {
      const li = document.createElement('li'), a = document.createElement('a');
      const first = Math.max(0, Math.min(...words.map((w) => text.toLowerCase().indexOf(w)).filter((i) => i >= 0), text.length) - 40);
      a.href = guide + path;
      a.append(marked('b', head ? `${title} › ${head}` : title, words), marked('span', (first ? '…' : '') + text.slice(first, first + 130), words));
      li.append(a); found.append(li);
    }
    if (!rows.length) { const li = document.createElement('li'); li.className = 'none'; li.textContent = say.none; found.append(li); }
    choose(0);
  };
  const choose = (next) => {
    const links = found.querySelectorAll('a');
    if (!links.length) return;
    at = (next + links.length) % links.length;
    links.forEach((a, i) => a.toggleAttribute('data-now', i === at));
    if (next) links[at].scrollIntoView({ block: 'nearest' });
  };
  input.addEventListener('input', look);
  input.addEventListener('keydown', (e) => {
    if (e.isComposing) return;
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); choose(at + (e.key === 'ArrowDown' ? 1 : -1)); }
    if (e.key === 'Enter') { e.preventDefault(); found.querySelectorAll('a')[at]?.click(); }
  });
  found.addEventListener('click', (e) => { if (e.target.closest('a')) dialog.close(); });
  dialog.addEventListener('click', (e) => { if (e.target === dialog) dialog.close(); });
  document.querySelector('.find').addEventListener('click', find);
  if (/Mac|iPhone|iPad/.test(navigator.userAgent)) document.querySelector('.find kbd').textContent = '⌘ K';
  addEventListener('keydown', (e) => {
    const typing = /^(INPUT|TEXTAREA)$/.test(document.activeElement.tagName);
    if ((e.code === 'KeyK' && (e.ctrlKey || e.metaKey) && !e.shiftKey && !e.altKey) || (e.key === '/' && !typing)) { e.preventDefault(); if (!dialog.open) find(); }
  });
});
