#!/usr/bin/env python3
"""Writes the guide on the website, docs/docs/ and docs/<language>/docs/, from guide/<language>/*.md, and names its
pages in docs/sitemap.xml. Run it after changing the guide or a text of the app.
Needs `pip install markdown==3.11.5`.

The Markdown is that of Python-Markdown, and:
  [[key]]           the text of the app with this key (app_<language>.arb), as the name of a button or setting
  [[=key]]          the same, as part of the sentence
  [text](pair#id)   a page of the guide. The ids are those of the English headings, in every language
  ![text](name)     docs/docs/img/name-<language>.webp, or name.webp
  :name:            guide/icons/name.svg
Every language has the same pages with the same headings, or this fails."""
import html
import json
import pathlib
import re
import shutil

import markdown

SITE = "https://zerolink.yumistack.net/"
SOURCE = "https://github.com/9TheeXD/Zero-Link/edit/main/guide/"
LANGUAGES = {
    "en": {
        "own": "English", "docs": "Docs", "search": "Search the docs", "home": "Zero Link", "get": "Download", "skip": "Skip to content",
        "menu": "Menu", "here": "On this page", "next": "Next", "previous": "Previous", "edit": "Improve this page on GitHub",
        "look": "Appearance", "system": "System", "light": "Light", "dark": "Dark", "none": "Nothing found", "note": "Note", "tip": "Tip",
        "warning": "Careful", "copy": "Copy", "copied": "Copied", "close": "Close", "link": "Link to this part",
        "sections": ["Get started", "Connect", "Screens and control", "A phone and a PC", "Servers and files", "Help"],
    },
    "th": {
        "own": "ไทย", "docs": "คู่มือ", "search": "ค้นหาในคู่มือ", "home": "Zero Link", "get": "โหลด", "skip": "ข้ามไปเนื้อหา",
        "menu": "เมนู", "here": "ในหน้านี้", "next": "ถัดไป", "previous": "ก่อนหน้า", "edit": "ช่วยแก้หน้านี้บน GitHub",
        "look": "ธีม", "system": "ตามเครื่อง", "light": "สว่าง", "dark": "มืด", "none": "ไม่พบ", "note": "ควรรู้", "tip": "เคล็ดลับ",
        "warning": "ระวัง", "copy": "คัดลอก", "copied": "คัดลอกแล้ว", "close": "ปิด", "link": "ลิงก์มาหัวข้อนี้",
        "sections": ["เริ่มต้น", "เชื่อมต่อ", "จอและการควบคุม", "มือถือกับคอม", "เซิร์ฟเวอร์และไฟล์", "ช่วยเหลือ"],
    },
}
SECTIONS = [
    ["index", "install", "pair", "permissions", "app"],
    ["cable", "outside", "background"],
    ["view", "control", "controllers", "extra-displays", "android", "iphone", "windows-admin"],
    ["clipboard", "send-files", "camera", "notifications", "computer", "macro-deck", "scripts"],
    ["servers", "terminal", "keys-on-screen", "look", "saved-commands", "ssh-keys", "files", "forwarding"],
    ["shortcuts", "systems", "extras", "security", "troubleshooting"],
]
PAGES = [page for section in SECTIONS for page in section]

root = pathlib.Path(__file__).parent.parent
docs, guide = root / "docs", root / "guide"


def folder(language):
    return "docs/" if language == "en" else f"{language}/docs/"


def address(language, page):
    return folder(language) + ("" if page == "index" else page + "/")


def size(path):
    """Of a WebP file, so that the text does not jump when the picture arrives."""
    data = path.read_bytes()[:30]
    if data[12:16] == b"VP8X":
        return tuple(1 + int.from_bytes(data[at:at + 3], "little") for at in (24, 27))
    if data[12:16] == b"VP8 ":
        return tuple(int.from_bytes(data[at:at + 2], "little") & 0x3FFF for at in (26, 28))
    bits = int.from_bytes(data[21:25], "little")
    return (bits & 0x3FFF) + 1, (bits >> 14 & 0x3FFF) + 1


def plain(text):
    text = re.sub(r"</?(?:b|strong|em|a|code|span)\b[^>]*>", "", text)
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", text))).strip()


def headings(body):
    return re.findall(r'<h([23]) id="([^"]+)">(.*?)</h\1>', body, flags=re.S)


class Guide:
    def __init__(self, language, english=None):
        self.language, self.say = language, LANGUAGES[language]
        self.app = json.loads((root / f"apps/zero_link/lib/l10n/app_{language}.arb").read_text())
        files = {path.stem for path in (guide / language).glob("*.md")}
        assert files == set(PAGES), f"{language}: {files ^ set(PAGES)}"
        self.pages = {page: self.read(page) for page in PAGES}
        self.ids = {page: {part[1] for part in headings(body)} for page, (_, _, body) in self.pages.items()}
        for page, (_, _, body) in self.pages.items() if english else ():
            theirs = headings(english.pages[page][2])
            ours = headings(body)
            assert [level for level, *_ in ours] == [level for level, *_ in theirs], f"{language}/{page}.md has other headings than the English one"
            for (_, was, _), (_, now, _) in zip(ours, theirs):
                body = body.replace(f'id="{was}"', f'id="={now}"', 1)
            self.pages[page] = (*self.pages[page][:2], body.replace('id="=', 'id="'))
        if english:
            self.ids = english.ids
        self.pages = {page: (title, self.link(page, lead), self.link(page, body)) for page, (title, lead, body) in self.pages.items()}

    def read(self, page):
        """Its title, its first paragraph, and the rest."""
        text = (guide / self.language / f"{page}.md").read_text()

        def named(match):
            said = re.sub(r"\{\w+\}", "…", self.app[match[2]])
            assert "{" not in said and "\n" not in said, match[2]
            return said if match[1] else f"<b>{html.escape(said, quote=False)}</b>"

        text = re.sub(r"\[\[(=?)(\w+)\]\]", named, text)
        text = re.sub(r"^!!! (note|tip|warning)$", lambda m: f'!!! {m[1]} "{self.say[m[1]]}"', text, flags=re.M)
        body = markdown.markdown(text, extensions=["tables", "fenced_code", "admonition", "sane_lists", "toc"])
        body = re.sub(r":(\w+):(?= )", lambda m: (guide / f"icons/{m[1]}.svg").read_text().replace("<svg ", '<svg aria-hidden="true" '), body)
        title, lead, rest = re.fullmatch(r"<h1[^>]*>(.*?)</h1>\s*<p>(.*?)</p>(.*)", body, flags=re.S).groups()
        return title, lead, rest.strip()

    def link(self, page, body):
        up = "../" * address(self.language, page).count("/")

        def to(match):
            goal, _, part = match[1].partition("#")
            if re.match(r"https?:", match[1]):
                return match[0]
            goal = goal or page
            assert goal in PAGES and (not part or part in self.ids[goal]), f"{self.language}/{page}.md: no {match[1]}"
            return f'href="{up}{address(self.language, goal)}{"#" + part if part else ""}"'

        def picture(match):
            alt, name = match[1], match[2]
            file = next(f for f in (docs / f"docs/img/{name}-{self.language}.webp", docs / f"docs/img/{name}.webp", docs / f"img/{name}.webp") if f.exists())
            width, height = size(file)
            tall = ' class="tall"' if height > width else ""
            return f'<img{tall} src="{up}{file.relative_to(docs)}" alt="{alt}" width="{width}" height="{height}" loading="lazy">'

        body = re.sub(r'href="([^"]*)"', to, body)
        body = re.sub(r'<img alt="([^"]*)" src="([^"]*)" />', picture, body)
        body = re.sub(r'(<h[23] id="([^"]+)">)(.*?)(</h[23]>)', rf'\1\3<a class="anchor" href="#\2" aria-label="{self.say["link"]}">#</a>\4', body, flags=re.S)
        return body.replace("<table>", '<div class="table"><table>').replace("</table>", "</table></div>")

    def index(self):
        """What the search looks through."""
        found = []
        for page, (title, lead, body) in self.pages.items():
            body = re.sub(r'<a class="anchor".*?</a>|<svg.*?</svg>', "", body, flags=re.S)
            first, *parts = re.split(r"(?=<h[23] id=)", body)
            at = "" if page == "index" else page + "/"
            found.append([at, plain(title), "", plain(lead + " " + first)])
            for part in parts:
                _, name, said = headings(part)[0]
                found.append([f"{at}#{name}", plain(title), plain(said), plain(part[part.index("</h"):].split(">", 1)[1])])
        return found

    def write(self, page):
        language, say = self.language, self.say
        title, lead, body = self.pages[page]
        up = "../" * address(language, page).count("/")
        home = up if language == "en" else f"{up}{language}/"
        name = plain(title)
        whole = f"{name} | Zero Link {say['docs']}"

        def entry(other):
            here = ' aria-current="page"' if other == page else ""
            return f'<li><a href="{up}{address(language, other)}"{here}>{self.pages[other][0]}</a></li>'

        menu = "\n".join(f"<h2>{said}</h2>\n<ul>{''.join(map(entry, pages))}</ul>" for said, pages in zip(say["sections"], SECTIONS))
        section = next(said for said, pages in zip(say["sections"], SECTIONS) if page in pages)
        parts = "".join(f'<li class="h{level}"><a href="#{part}">{re.sub("<a .*?</a>", "", said, flags=re.S)}</a></li>' for level, part, said in headings(body))
        at = PAGES.index(page)
        turn = "".join(
            f'<a rel="{rel}" href="{up}{address(language, other)}"><span>{say[word]}</span>{self.pages[other][0]}</a>'
            for rel, word, other in (("prev", "previous", PAGES[at - 1] if at else None), ("next", "next", PAGES[at + 1] if at + 1 < len(PAGES) else None)) if other)
        others = "".join(f'<a class="language" hreflang="{other}" lang="{other}" href="{up}{address(other, page)}">{LANGUAGES[other]["own"]}</a>' for other in LANGUAGES if other != language)
        alternates = "\n".join(f'<link rel="alternate" hreflang="{code}" href="{SITE}{address(other, page)}">' for code, other in [*((l, l) for l in LANGUAGES), ("x-default", "en")])
        looks = "".join(f'<button type="button" value="{value}">{say[value]}</button>' for value in ("system", "light", "dark"))
        texts = html.escape(json.dumps({key: say[key] for key in ("none", "copy", "copied")}, ensure_ascii=False))
        font = "thai" if language == "th" else "latin"
        said = html.escape(plain(lead))
        out = docs / address(language, page)
        out.mkdir(parents=True, exist_ok=True)
        (out / "index.html").write_text(f"""<!DOCTYPE html>
<html lang="{language}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(whole)}</title>
<meta name="description" content="{said}">
<link rel="canonical" href="{SITE}{address(language, page)}">
{alternates}
<meta property="og:type" content="article">
<meta property="og:site_name" content="Zero Link">
<meta property="og:url" content="{SITE}{address(language, page)}">
<meta property="og:title" content="{html.escape(whole)}">
<meta property="og:description" content="{said}">
<meta property="og:image" content="{SITE}img/cover.png">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="{up}icon.svg">
<link rel="apple-touch-icon" href="{up}img/icon-180.png">
<link rel="preload" href="{up}fonts/anuphan-{font}.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="{up}docs/docs.css">
<script src="{up}docs/docs.js"></script>
</head>
<body data-guide="{up}{folder(language)}" data-say="{texts}">
<a class="skip" href="#main">{say["skip"]}</a>
<header>
<button class="menu" type="button" popovertarget="menu">{say["menu"]}</button>
<a class="wordmark" href="{home}"><img src="{up}icon.svg" alt="" width="28" height="28">Zero Link</a>
<a class="docs" href="{up}{folder(language)}">{say["docs"]}</a>
<button class="find" type="button" aria-haspopup="dialog"><span>{say["search"]}</span><kbd>Ctrl K</kbd></button>
<div class="ways"><a class="code" href="https://github.com/9TheeXD/Zero-Link">GitHub</a>{others}<a class="get" href="{home}#download">{say["get"]}</a></div>
</header>
<div class="page">
<nav id="menu" popover aria-label="{say["docs"]}">
<div class="list">
{menu}
</div>
<div class="looks" role="group" aria-label="{say["look"]}">{looks}</div>
</nav>
<main id="main">
<p class="section">{section}</p>
<h1>{title}</h1>
<p class="lead">{lead}</p>
{body}
<p class="edit"><a href="{SOURCE}{language}/{page}.md">{say["edit"]}</a></p>
<nav class="turn" aria-label="{say["next"]}">{turn}</nav>
</main>
<aside>{f'<nav aria-label="{say["here"]}"><h2>{say["here"]}</h2><ul>{parts}</ul></nav>' if parts else ""}</aside>
</div>
<dialog aria-label="{say["search"]}">
<form method="dialog"><input type="search" placeholder="{say["search"]}" aria-label="{say["search"]}" autocomplete="off" spellcheck="false"><button>{say["close"]}</button></form>
<ul></ul>
</dialog>
</body>
</html>
""")


english = Guide("en")
for language in LANGUAGES:
    made = english if language == "en" else Guide(language, english)
    # Pages that are gone.
    for old in (docs / folder(language)).glob("*/index.html"):
        shutil.rmtree(old.parent)
    for page in PAGES:
        made.write(page)
    (docs / folder(language) / "search.json").write_text(json.dumps(made.index(), ensure_ascii=False, separators=(",", ":")))

sitemap = docs / "sitemap.xml"
rows = "".join(
    f"  <url><loc>{SITE}{address(language, page)}</loc>"
    + "".join(f'<xhtml:link rel="alternate" hreflang="{other}" href="{SITE}{address(other, page)}"/>' for other in LANGUAGES) + "</url>\n"
    for language in LANGUAGES for page in PAGES)
sitemap.write_text(re.sub(r"(?:  <!-- guide -->\n.*)?</urlset>", lambda _: f"  <!-- guide -->\n{rows}</urlset>", sitemap.read_text(), flags=re.S))
