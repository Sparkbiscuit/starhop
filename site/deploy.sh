#!/bin/zsh
# Publishes this folder to christoforakis.com/starhop/ (Cloudflare Pages deploys main in about 30 s).
# Usage: site/deploy.sh [commit message]
#
# Like web/tools/deploy.sh: it clones Sparkbiscuit/christoforakis-site shallow into a temp folder, copies site/
# into its starhop/ folder (rsync --delete, and only inside that folder), adds the Starhop URLs to its
# sitemap.xml if they're missing, writes the Starhop short links (site/links.txt) into its root _redirects file
# (only the Starhop block; site/links.py), commits and pushes main. It touches nothing else in that repo.
# Not run by the session that built it: the lead runs it once the art director has passed the shots.
#
# If iCloud sync doesn't ship in 1.0, run it as  STARHOP_SYNC=off site/deploy.sh  : every element marked
# data-if-sync (the sync lines in the landing page, support, privacy and terms) is removed from the published copy.
set -euo pipefail
SITE=${0:A:h}
MSG=${1:-"Starhop: update the site"}

# Before anything leaves this machine: every file the pages need is here, and nothing calls out.
for f in index.html styles.css hop.js og.png favicon.svg favicon.png apple-touch-icon.png \
         support/index.html privacy/index.html terms/index.html img/app-store-badge.svg; do
  [ -f "$SITE/$f" ] || { echo "missing $f"; exit 1; }
done
if grep -rnE "(src|href)=\"https?://(fonts|cdn|ajax|unpkg|cdnjs|www\.google)|@import|url\(\"?https?:|<script[^>]+src=\"https?:|<iframe" \
     "$SITE" --include='*.html' --include='*.css' --include='*.js'; then
  echo "an outside request is in the site"; exit 1
fi

WORK=$(mktemp -d)
gh repo clone Sparkbiscuit/christoforakis-site "$WORK/site" -- --depth 1 --quiet
mkdir -p "$WORK/site/starhop"
rsync -a --delete --exclude 'deploy.sh' --exclude 'encode-test.mjs' --exclude 'mix/test.mjs' --exclude 'links.txt' --exclude '*.py' --exclude '*.md' --exclude '.DS_Store' "$SITE/" "$WORK/site/starhop/"
cd "$WORK/site"

if [ "${STARHOP_SYNC:-on}" = "off" ]; then
  python3 -I -c '
import glob, re
pattern = re.compile(r"<(span|tr|h2|h3|p)\b[^>]*\bdata-if-sync\b[^>]*>.*?</\1>", re.S)
for path in glob.glob("starhop/**/*.html", recursive=True):
    text = open(path, encoding="utf-8").read()
    open(path, "w", encoding="utf-8").write(pattern.sub("", text))
'
  if grep -rn "data-if-sync" starhop; then echo "a sync-only element was left behind"; exit 1; fi
  echo "published without the iCloud sync lines"
fi

# The sitemap: the site's URLs, added only if they're missing, in the file's own style.
if [ -f sitemap.xml ]; then
  for route in /starhop/ /starhop/support/ /starhop/privacy/ /starhop/terms/ /starhop/mix/ /starhop/press/; do
    url="https://christoforakis.com$route"
    if ! grep -qF "<loc>$url</loc>" sitemap.xml; then
      python3 -I -c '
import sys
path, url = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8").read()
entry = "  <url><loc>" + url + "</loc></url>\n"
assert "</urlset>" in text, "sitemap.xml has no </urlset>"
head, tail = text.rsplit("</urlset>", 1)
open(path, "w", encoding="utf-8").write(head + entry + "</urlset>" + tail)
' sitemap.xml "$url"
    fi
  done
  git add sitemap.xml
else
  echo "no sitemap.xml in the repo; leaving the sitemap alone"
fi

# The short links: christoforakis.com/starhop/<code> to the App Store with that code's campaign token.
python3 -I "$SITE/links.py" --write _redirects
git add _redirects

git add starhop
git status --short
git commit -q -m "$MSG" || { echo "nothing to deploy"; exit 0; }
git push -q origin HEAD:main
echo "pushed $(git rev-parse --short HEAD) -> https://christoforakis.com/starhop/"
