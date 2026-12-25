#!/usr/bin/env python3
"""Writes docs/<language>/index.html from the English docs/index.html: takes the other languages out of
data-<language>, data-<language>-alt, -content and -aria-label. Run it after changing the page.

For one more language: add it to LANGUAGES, give everything in the page its data-<language>, and name
it in the page's navigation and alternates, in docs/sitemap.xml and in the texts of docs/main.js."""
import html
import pathlib
import re

LANGUAGES = {"th": "th_TH"}
# What is the same in every language.
NAMES = {"Zero Link", "GitHub", "SSH", "SFTP", "Windows", "Linux", "Android", "iOS", "Arch", "Ubuntu, Debian",
         "Port forwarding", "Jump host", "~/.ssh/config", "ไทย"}

docs = pathlib.Path(__file__).parent.parent / "docs"
source = (docs / "index.html").read_text()
site = "https://zerolink.yumistack.net/"

# A look has the name of its theme, and what is in <pre> is a command.
body = re.sub(r"<button[^>]*value=.*?</button>|<pre>.*?</pre>|<p class=\"names\">.*?</p>", "", source[source.index("<body>"):], flags=re.S)
for language in LANGUAGES:
    missing = {text for tag, text in re.findall(r"<(\w[^<>]*)>([^<]*\w[^<]*)<", body) if f"data-{language}=" not in tag} - NAMES
    missing |= {text for text, rest in re.findall(r'(?:alt|aria-label)="([^"]+)"([^>]*)>', body) if f"data-{language}-" not in rest} - NAMES
    assert not missing, f"no {language} for {missing}"

for language, locale in LANGUAGES.items():
    page = source
    for name in ("content", "alt", "aria-label"):
        page = re.sub(rf'{name}="([^"]*)"([^<>]*?) data-{language}-{name}="([^"]*)"', rf'{name}="\3"\2', page)
    page = re.sub(rf'<(\w+)([^<>]*?) data-{language}="([^"]*)"([^<>]*)>[^<]*</', r"<\1\2\4>\3</", page)
    page = re.sub(r' data-(?:%s)(?:-[a-z-]+)?="[^"]*"' % "|".join(LANGUAGES), "", page)
    said = re.search(r'name="description" content="([^"]*)"', page)[1]
    page = re.sub(r'"description": "[^"]*"', lambda _: f'"description": "{html.unescape(said)}"', page)
    page = page.replace('<html lang="en">', f'<html lang="{language}">').replace("en_US", locale)
    for tag in ('rel="canonical" href="', 'property="og:url" content="'):
        page = page.replace(f"{tag}{site}", f"{tag}{site}{language}/")
    page = re.sub(r'(href|src)="(?!https?:|#|\./)', r'\1="../', page).replace('href="../docs/"', 'href="docs/"')
    page = page.replace('privacy/"', f'privacy/#{language}"')
    page = page.replace(f'hreflang="{language}" lang="{language}" href="../{language}/">ไทย', 'hreflang="en" lang="en" href="../">English')
    if language == "th":
        page = page.replace("anuphan-latin.woff2", "anuphan-thai.woff2")
    (docs / language).mkdir(exist_ok=True)
    (docs / language / "index.html").write_text(page)
