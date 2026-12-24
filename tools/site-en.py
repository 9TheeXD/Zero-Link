#!/usr/bin/env python3
"""Writes docs/en/index.html from docs/index.html: takes the English out of data-en, data-en-alt and
data-en-content. Run it after changing the Thai page."""
import html
import pathlib
import re

docs = pathlib.Path(__file__).parent.parent / "docs"
page = (docs / "index.html").read_text()
site = "https://zerolink.yumistack.net/"

for name in ("content", "alt", "aria-label"):
    page = re.sub(rf'{name}="([^"]*)" data-en-{name}="([^"]*)"', rf'{name}="\2"', page)
page = re.sub(r'<(\w+)([^<>]*?) data-en="([^"]*)"([^<>]*)>[^<]*</', r"<\1\2\4>\3</", page)
said = re.search(r'name="description" content="([^"]*)"', page)[1]
page = re.sub(r'"description": "[^"]*"', lambda _: f'"description": "{html.unescape(said)}"', page)
page = page.replace('<html lang="th">', '<html lang="en">').replace("th_TH", "en_US")
for tag in ('rel="canonical" href="', 'property="og:url" content="'):
    page = page.replace(f"{tag}{site}", f"{tag}{site}en/")
page = re.sub(r'(href|src)="(?!https?:|#|en/|\./)', r'\1="../', page)
page = page.replace('privacy/"', 'privacy/#en"').replace("privacy/#signing", "privacy/#signing-en")
page = page.replace('hreflang="en" lang="en" href="en/">English', 'hreflang="th" lang="th" href="../">ไทย')

thai = set(re.findall("[ก-๙]+", page)) - {"ไทย"}
assert not thai, f"no English for {thai}"
assert "\\" not in page
assert not re.search("data-en[=-]", page)
(docs / "en").mkdir(exist_ok=True)
(docs / "en" / "index.html").write_text(page)
