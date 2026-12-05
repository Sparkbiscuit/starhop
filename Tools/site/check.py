#!/usr/bin/env python3
"""Checks the site the way the build brief asks (no network, standard library only).

    python3 -I Tools/site/check.py [path-to-a-copy-of-site]

For every page in site/: the markup is well formed (tags open and close in order, void elements aside), ids are
unique, every img has an alt, headings go in order from one h1, the head has a title, description, canonical, viewport
and theme colour, the footer links home, Support, Privacy and Terms, every relative link and asset exists (and every
#anchor), and no em or en dash appears in the text. It also lists every absolute URL in the output, which may only
be the App Store badge link, Apple's EULA and privacy links, the canonical and Open Graph URLs, and mailto: links.
"""
import os
import re
import sys
from html.parser import HTMLParser

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SITE = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(ROOT, "site")
PAGES = ["index.html", "support/index.html", "privacy/index.html", "terms/index.html", "s/index.html"]
VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"}
ALLOWED_ABSOLUTE = {
    "https://apps.apple.com/app/id6835251078",
    "https://apps.apple.com/app/apple-store/id6835251078?pt=129157358&ct=sharelink&mt=8",  # the shared page's badge
    "https://apps.apple.com/app/apple-store/id6835251078?pt=129157358&ct=web&mt=8",  # the site's own badges
    "https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=STUDENT",  # the student code
    "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/",
    "https://www.apple.com/legal/privacy/",
}
CANONICAL_PREFIX = "https://christoforakis.com/starhop/"

problems = []


def fail(page, message):
    problems.append(f"{page}: {message}")


class Page(HTMLParser):
    def __init__(self, name):
        super().__init__(convert_charrefs=True)
        self.name = name
        self.stack = []
        self.ids = []
        self.links = []
        self.assets = []
        self.metas = {}
        self.link_rels = []
        self.headings = []
        self.title = None
        self.in_title = False
        self.text = []
        self.footer_links = []
        self.in_footer = 0
        self.absolute = []
        self.scripts = []
        self.skip_text = 0

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        line = self.getpos()[0]
        if "id" in a:
            self.ids.append(a["id"])
        for key in ("href", "src", "srcset", "content", "poster"):
            if key in a and a[key]:
                for value in ([a[key]] if key != "srcset" else [part.strip().split(" ")[0] for part in a[key].split(",")]):
                    if re.match(r"https?://", value):
                        self.absolute.append((value, tag, key))
        if tag == "a" and a.get("href"):
            self.links.append(a["href"])
            if self.in_footer:
                self.footer_links.append(a["href"])
        if tag in ("img", "source", "script") or (tag == "link" and a.get("rel") in ("stylesheet", "icon", "apple-touch-icon")):
            for key in ("src", "href", "srcset"):
                if a.get(key):
                    for value in ([a[key]] if key != "srcset" else [part.strip().split(" ")[0] for part in a[key].split(",")]):
                        self.assets.append(value)
        if tag == "img":
            if "alt" not in a:
                fail(self.name, f"line {line}: img without alt ({a.get('src')})")
            if not (a.get("width") and a.get("height")):
                fail(self.name, f"line {line}: img without width and height ({a.get('src')})")
        if tag == "meta":
            key = a.get("name") or a.get("property")
            if key:
                self.metas[key] = a.get("content", "")
        if tag == "link":
            self.link_rels.append((a.get("rel"), a.get("href")))
        if tag == "title":
            self.in_title = True
        if tag == "script":
            self.scripts.append(a.get("src") or "inline")
            self.skip_text += 1
        if tag in ("h1", "h2", "h3", "h4", "h5", "h6"):
            self.headings.append((int(tag[1]), line))
        if tag == "footer":
            self.in_footer += 1
        if tag not in VOID:
            self.stack.append((tag, line))

    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        if tag not in VOID:
            self.stack.pop()

    def handle_endtag(self, tag):
        line = self.getpos()[0]
        if tag in VOID:
            return
        if tag == "footer":
            self.in_footer -= 1
        if tag == "script":
            self.skip_text -= 1
        if tag == "title":
            self.in_title = False
        if not self.stack:
            fail(self.name, f"line {line}: stray </{tag}>")
            return
        top, opened = self.stack[-1]
        if top != tag:
            fail(self.name, f"line {line}: </{tag}> closes <{top}> opened on line {opened}")
            # recover: pop to the match if there is one
            for i in range(len(self.stack) - 1, -1, -1):
                if self.stack[i][0] == tag:
                    del self.stack[i:]
                    break
            return
        self.stack.pop()

    def handle_data(self, data):
        if self.in_title:
            self.title = (self.title or "") + data
        if not self.skip_text:
            self.text.append(data)


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def resolve(page_path, ref):
    """The file a relative reference points at, for a page at site/<page_path>."""
    ref = ref.split("#")[0].split("?")[0]
    base = os.path.dirname(os.path.join(SITE, page_path))
    target = os.path.normpath(os.path.join(base, ref)) if ref else os.path.join(SITE, page_path)
    if os.path.isdir(target):
        target = os.path.join(target, "index.html")
    return target


parsed = {}
for name in PAGES:
    path = os.path.join(SITE, name)
    if not os.path.exists(path):
        fail(name, "missing")
        continue
    source = read(path)
    page = Page(name)
    page.feed(source)
    page.close()
    parsed[name] = page
    if not source.lower().startswith("<!doctype html>"):
        fail(name, "no doctype")
    if page.stack:
        fail(name, f"unclosed: {[t for t, _ in page.stack]}")
    seen = set()
    for i in page.ids:
        if i in seen:
            fail(name, f"duplicate id {i}")
        seen.add(i)
    if not page.title or not page.title.strip():
        fail(name, "no title")
    for key in ("description", "viewport", "theme-color"):
        if not page.metas.get(key):
            fail(name, f"no meta {key}")
    canonical = [h for r, h in page.link_rels if r == "canonical"]
    expected = CANONICAL_PREFIX + name.replace("index.html", "")
    # The shared page is noindex: each link is its own set, so it names no canonical address.
    if page.metas.get("robots") == "noindex":
        if canonical:
            fail(name, f"a noindex page with a canonical {canonical}")
    elif canonical != [expected]:
        fail(name, f"canonical is {canonical}, expected {expected}")
    levels = [lvl for lvl, _ in page.headings]
    if levels.count(1) != 1:
        fail(name, f"{levels.count(1)} h1 elements")
    for before, after in zip(levels, levels[1:]):
        if after > before + 1:
            fail(name, f"heading jumps from h{before} to h{after}")
    if name == "index.html" and page.metas.get("apple-itunes-app") != "app-id=6835251078":
        fail(name, "no Smart App Banner")
    if name in ("support/index.html",) and page.metas.get("apple-itunes-app") != "app-id=6835251078":
        fail(name, "no Smart App Banner")
    # footer links: Home, Support, Privacy, Terms
    wanted = {"home": "index.html", "support": "support/index.html", "privacy": "privacy/index.html", "terms": "terms/index.html"}
    targets = {resolve(name, h) for h in page.footer_links if not h.startswith(("http", "mailto"))}
    for label, target in wanted.items():
        if os.path.join(SITE, target) not in targets:
            fail(name, f"footer has no link to {label}")
    # links and assets exist
    for ref in page.links + page.assets:
        if re.match(r"(https?:|mailto:|tel:|data:)", ref):
            continue
        target = resolve(name, ref)
        if not os.path.exists(target):
            fail(name, f"broken reference {ref}")
        elif "#" in ref and target.endswith(".html"):
            anchor = ref.split("#", 1)[1]
            other = parsed.get(os.path.relpath(target, SITE))
            if other is None:
                other = Page(target)
                other.feed(read(target))
            if anchor and anchor not in other.ids:
                fail(name, f"anchor #{anchor} not found in {os.path.relpath(target, SITE)}")
    # absolute URLs: only the allowed ones, plus this page's own canonical and Open Graph addresses
    for value, tag, key in page.absolute:
        if value in ALLOWED_ABSOLUTE or value.startswith(CANONICAL_PREFIX):
            continue
        fail(name, f"absolute URL <{tag} {key}> {value}")
    for src in page.scripts:
        if src == "inline" or re.match(r"https?:", src):
            fail(name, f"script {src}")
    text = "".join(page.text) + " " + " ".join(page.metas.values()) + " " + (page.title or "")
    for dash in ("—", "–"):
        if dash in text:
            at = text.index(dash)
            fail(name, f"a dash character in the text: ...{text[max(0, at - 30):at + 30]!r}")

# the CSS and JS: no outside requests. The shared page's rows link to Apple Music, a link the visitor follows.
LINKS_IN_SCRIPTS = {"https://music.apple.com/song/"}
for name in ("styles.css", "hop.js", "starmap.js", "s/share.js"):
    source = read(os.path.join(SITE, name))
    for match in re.finditer(r"https?://[^\s\"')]+", source):
        if match.group(0) not in LINKS_IN_SCRIPTS:
            fail(name, f"absolute URL {match.group(0)}")
    for dash in ("—", "–"):
        if dash in source:
            fail(name, "a dash character")

if problems:
    print("\n".join(problems))
    sys.exit(1)
print(f"{len(parsed)} pages checked: markup, ids, alt text, headings, head tags, canonical, footer links, local references, anchors, no outside URLs, no dashes.")
